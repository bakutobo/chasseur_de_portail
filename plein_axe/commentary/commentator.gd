extends RefCounted
## Commentateur écrit du match : un événement entre, une phrase (ou rien) sort.
## Il lit l'état sans jamais le modifier et a son propre tirage au sort :
## brancher ou couper les commentaires ne change donc pas le match.

const Lines := preload("res://commentary/lines.gd")

## Priorités : 1 jeu courant, 2 fait de jeu, 3 occasion, 4 décision lourde, 5 toujours dit.
const ALWAYS := 5
const QUIET_BEFORE_CHATTER := 3.0   ## silence exigé avant une phrase de jeu courant
const QUIET_BEFORE_FILLER := 6.5    ## silence exigé avant une remarque d'ambiance
const FILLER_COOLDOWN := 50.0       ## avant de redonner le score, la météo, etc.
const LONG_SHOT := 23.0
const LONG_PASS := 30.0

## Mémoire commune à tous les matchs d'une session, pour ne pas revoir vite la même phrase.
static var _used: Dictionary = {}   # clé -> rang de la dernière utilisation
static var _serial: int = 0

var config: MatchConfig
var _rng := RandomNumberGenerator.new()
var _now := 0.0
var _free_at := 0.0
var _priority := 0
var _period_said := -1
var _goal_since_kickoff := false
var _final_said := false
var _goals: Dictionary = {}         # id de fiche joueur -> buts dans ce match
var _last_shot: Dictionary = {}
var _sent_off: Dictionary = {}      # id de joueur -> expulsion déjà annoncée
var _filler_at: Dictionary = {}     # catégorie -> instant


static func reset_history() -> void:
	_used.clear()
	_serial = 0


func setup(match_config: MatchConfig) -> void:
	config = match_config
	if config.seed == 0:
		_rng.randomize()
	else:
		_rng.seed = config.seed
	_now = 0.0
	_free_at = 0.0
	_priority = 0
	_period_said = -1
	_goal_since_kickoff = false
	_final_said = false
	_goals.clear()
	_last_shot.clear()
	_sent_off.clear()
	_filler_at.clear()


## Rend {} ou { text, priority, duration, key }.
func on_event(ev: Dictionary, state: MatchState) -> Dictionary:
	_now = float(ev.get("tick", 0)) * MatchState.DT
	var type: int = ev.type
	var team: int = ev.get("team", -1)
	var player: int = ev.get("player", -1)
	var data: Dictionary = ev.get("data", {})
	var vars := _vars(state, team, player)
	match type:
		MT.Ev.KICKOFF, MT.Ev.PERIOD_START:
			return _kickoff(state, vars)
		MT.Ev.GOAL:
			return _goal(state, team, player, data, vars)
		MT.Ev.GOAL_DISALLOWED:
			return _say("goal_disallowed", 5, vars)
		MT.Ev.SHOT:
			return _shot(player, data, vars)
		MT.Ev.SAVE:
			vars["gardien"] = _name(state, player)
			if data.get("held", false) and not data.get("hard", false):
				return _say("save_held", 2, vars)
			return _say("save", 3, vars)
		MT.Ev.POST:
			# L'équipe de l'événement est celle du dernier toucheur.
			return _say("post", 3, vars)
		MT.Ev.NEAR_MISS:
			return _say("near_miss", 3, vars)
		MT.Ev.SHOT_BLOCKED:
			return _say("shot_blocked", 2, vars)
		MT.Ev.KEEPER_CLAIM:
			vars["gardien"] = _name(state, player)
			return _say("keeper_claim", 1, vars)
		MT.Ev.FOUL:
			return _say("foul_hard" if float(data.get("severity", 0.0)) >= 0.6 else "foul", 2, vars)
		MT.Ev.ADVANTAGE:
			# L'avantage profite à l'équipe qui a subi la faute.
			return _say("advantage", 2, _vars(state, _ball_team(state, team), -1))
		MT.Ev.FREE_KICK:
			return _say("free_kick", 2, vars)
		MT.Ev.PENALTY_AWARDED:
			return _say("penalty", 4, vars)
		MT.Ev.YELLOW:
			if data.get("second", false):
				return _send_off("second_yellow", player, vars)
			return _say("yellow", 4, vars)
		MT.Ev.RED:
			return _send_off("second_yellow" if data.get("second", false) else "red", player, vars)
		MT.Ev.OFFSIDE:
			return _say("offside", 2, vars)
		MT.Ev.CORNER:
			return _say("corner", 2, vars)
		MT.Ev.THROW_IN:
			return _chatter("throw_in", 0.15, vars)
		MT.Ev.GOAL_KICK:
			return _chatter("goal_kick", 0.3, vars)
		MT.Ev.PASS:
			return _pass(state, data, vars)
		MT.Ev.PASS_INTERCEPTED:
			return _chatter("interception", 0.5, vars)
		MT.Ev.TACKLE_WON:
			return _chatter("tackle_won", 0.45, vars)
		MT.Ev.SKILL_USED:
			return _chatter("skill", 0.7, vars) if data.get("success", false) else {}
		MT.Ev.SUBSTITUTION:
			if data.get("in") is PlayerData and data.get("out") is PlayerData:
				vars["entrant"] = _last_name(data["in"])
				vars["sortant"] = _last_name(data["out"])
				return _say("substitution", 2, vars)
		MT.Ev.INJURY:
			return _say("injury", 3, vars)
		MT.Ev.ADDED_TIME:
			var m := int(data.get("minutes", 0))
			if m > 0:
				vars["minutes"] = "%d minute%s" % [m, "s" if m > 1 else ""]
				return _say("added_time", 3, vars)
		MT.Ev.HALF_TIME:
			return _half_time(state)
		MT.Ev.FULL_TIME:
			return _full_time(state)
		MT.Ev.SHOOTOUT_KICK:
			return _say("shootout_scored" if data.get("scored", false) else "shootout_missed", 4, vars)
		MT.Ev.MATCH_OVER:
			return _final(state)
	return {}


# ---------------------------------------------------------------- événements composés

func _kickoff(state: MatchState, vars: Dictionary) -> Dictionary:
	var period: int = state.period
	if period == _period_said:
		if not _goal_since_kickoff:
			return {}
		_goal_since_kickoff = false
		return _say("restart", 1, vars, false)
	_period_said = period
	_goal_since_kickoff = false
	match period:
		MT.Period.FIRST:
			var category := "opening"
			if config.home.rival_id >= 0 and config.home.rival_id == config.away.id:
				category = "opening_derby"
			elif config.weather == MT.Weather.RAIN:
				category = "opening_rain"
			elif config.weather == MT.Weather.SNOW:
				category = "opening_snow"
			elif config.time_of_day == MT.TimeOfDay.NIGHT and _rng.randf() < 0.5:
				category = "opening_night"
			return _say(category, 4, vars)
		MT.Period.SECOND:
			return _say("second_half", 4, vars)
		MT.Period.EXTRA_FIRST:
			return _say("extra_time", 4, vars)
		MT.Period.SHOOTOUT:
			return _say("shootout_start", 4, vars)
	return {}


func _goal(state: MatchState, team: int, player: int, data: Dictionary, vars: Dictionary) -> Dictionary:
	if state.period == MT.Period.SHOOTOUT or team < 0:
		return {}
	_goal_since_kickoff = true
	var scorer: int = data.get("scorer", player)
	vars.merge(_vars(state, team, scorer), true)
	var mine: int = state.teams[team].score
	var other: int = state.teams[1 - team].score
	var own: bool = data.get("own_goal", false)
	var count := 0
	if not own and scorer >= 0:
		var pid: int = state.players[scorer].data.id
		count = int(_goals.get(pid, 0)) + 1
		_goals[pid] = count

	var category := "goal"
	var late := (state.period == MT.Period.SECOND and state.clock >= 85.0 * 60.0) \
		or (state.period == MT.Period.EXTRA_SECOND and state.clock >= 115.0 * 60.0)
	if own:
		category = "goal_own"
	elif count >= 3:
		category = "goal_hattrick"
	elif count == 2:
		category = "goal_brace"
	elif late and mine - other >= 0 and mine - other <= 1:
		category = "goal_late"
	elif data.get("penalty", false):
		category = "goal_penalty"
	else:
		var situation := "goal_extend"
		if mine + other == 1:
			situation = "goal_opener"
		elif mine == other:
			situation = "goal_equalizer"
		elif mine < other:
			situation = "goal_pull_back"
		elif mine - other == 1:
			situation = "goal_go_ahead"
		var style := ""
		if _last_shot.get("player", -2) == scorer:
			if _last_shot.get("header", false):
				style = "goal_header"
			elif float(_last_shot.get("dist", 0.0)) >= LONG_SHOT:
				style = "goal_long_range"
		var roll := _rng.randf()
		if style != "" and roll < 0.5:
			category = style
		elif roll < 0.85:
			category = situation
	var line := _say(category, ALWAYS, vars)
	if line.is_empty():   # buteur inconnu
		line = _say("goal", ALWAYS, vars)

	var assist: int = data.get("assist", -1)
	if not own and assist >= 0 and not line.is_empty() and _rng.randf() < 0.55:
		var extra := _build("goal_assist", {"passeur": _name(state, assist)})
		if not extra.is_empty() and line.text.length() + extra.text.length() < 115:
			line.text += " " + extra.text
			line.key += "+" + extra.key
			line.duration = _duration(line.text)
			_free_at = _now + line.duration
	return line


func _shot(player: int, data: Dictionary, vars: Dictionary) -> Dictionary:
	_last_shot = {"player": player, "header": data.get("header", false), "dist": data.get("dist", 0.0)}
	var category := "shot"
	if data.get("penalty", false):
		return _say("shot_penalty", 4, vars)
	if data.get("header", false):
		category = "shot_header"
	elif float(data.get("dist", 0.0)) >= LONG_SHOT:
		category = "shot_long"
	return _say(category, 2, vars)


func _pass(state: MatchState, data: Dictionary, vars: Dictionary) -> Dictionary:
	var kind: int = data.get("kind", MT.Act.PASS)
	var line := {}
	if kind == MT.Act.CROSS:
		if _rng.randf() < 0.6:
			line = _say("cross", 2, vars)
	elif kind == MT.Act.THROUGH or kind == MT.Act.LOB_THROUGH:
		line = _chatter("through_ball", 0.5, vars)
	elif float(data.get("dist", 0.0)) >= LONG_PASS:
		line = _chatter("long_pass", 0.35, vars)
	return line if not line.is_empty() else _filler(state, vars)


## Remarque d'ambiance, seulement après un vrai silence.
func _filler(state: MatchState, vars: Dictionary) -> Dictionary:
	if _now < _free_at + QUIET_BEFORE_FILLER:
		return {}
	var options: Array[String] = []
	var home: int = state.teams[0].score
	var away: int = state.teams[1].score
	if state.clock >= 80.0 * 60.0 and absi(home - away) <= 1:
		options.append("late_tension")
	if state.clock >= 10.0 * 60.0:
		options.append("score_goalless" if home + away == 0 else ("score_draw" if home == away else "score_lead"))
	var held0 := float(state.teams[0].stats.get("possession", 0.0))
	var held1 := float(state.teams[1].stats.get("possession", 0.0))
	var leader := 0 if held0 >= held1 else 1
	if held0 + held1 >= 40.0 and maxf(held0, held1) / (held0 + held1) >= 0.62:
		options.append("dominance")
	if config.weather == MT.Weather.RAIN:
		options.append("rain_talk")
	elif config.weather == MT.Weather.SNOW:
		options.append("snow_talk")
	options = options.filter(func(c: String) -> bool: return _now - float(_filler_at.get(c, -999.0)) >= FILLER_COOLDOWN)

	var category := "possession_talk"
	if not options.is_empty() and _rng.randf() < 0.4:
		category = options[_rng.randi_range(0, options.size() - 1)]
		_filler_at[category] = _now
		if category == "score_lead":
			vars = _vars(state, 0 if home > away else 1, -1)
		elif category == "dominance":
			vars = _vars(state, leader, -1)
	return _say(category, 1, vars)


func _half_time(state: MatchState) -> Dictionary:
	var home: int = state.teams[0].score
	var away: int = state.teams[1].score
	if home == away:
		return _say("half_time_goalless" if home == 0 else "half_time_draw", 4, _vars(state, -1, -1))
	return _say("half_time_lead", 4, _vars(state, 0 if home > away else 1, -1))


## Fin du temps de jeu : le match peut continuer en prolongation ou aux tirs au but.
func _full_time(state: MatchState) -> Dictionary:
	if state.teams[0].score == state.teams[1].score:
		if config.extra_time and state.period == MT.Period.SECOND:
			return _say("to_extra", 4, _vars(state, -1, -1))
		if config.shootout and state.period != MT.Period.SHOOTOUT:
			return _say("to_shootout", 4, _vars(state, -1, -1))
	return _final(state)


func _final(state: MatchState) -> Dictionary:
	if _final_said:
		return {}
	_final_said = true
	if state.period == MT.Period.SHOOTOUT:
		var scored0: int = state.teams[0].shootout.count(1)
		var scored1: int = state.teams[1].shootout.count(1)
		if scored0 != scored1:
			return _say("final_shootout", ALWAYS, _vars(state, 0 if scored0 > scored1 else 1, -1))
	var home: int = state.teams[0].score
	var away: int = state.teams[1].score
	if home == away:
		return _say("final_goalless" if home == 0 else "final_draw", ALWAYS, _vars(state, -1, -1))
	var category := "final_big_win" if absi(home - away) >= 3 else "final_home_or_away_win"
	return _say(category, ALWAYS, _vars(state, 0 if home > away else 1, -1))


func _send_off(category: String, player: int, vars: Dictionary) -> Dictionary:
	# Un second jaune arrive souvent avec son rouge : une seule annonce.
	if _sent_off.has(player):
		return {}
	_sent_off[player] = true
	return _say(category, ALWAYS, vars)


# ---------------------------------------------------------------- choix d'une phrase

## Phrase de jeu courant : pas systématique, et seulement quand c'est calme.
func _chatter(category: String, chance: float, vars: Dictionary) -> Dictionary:
	if _now < _free_at + QUIET_BEFORE_CHATTER or _rng.randf() >= chance:
		return {}
	return _say(category, 1, vars)


func _say(category: String, priority: int, vars: Dictionary, interrupts := true) -> Dictionary:
	if _now < _free_at and priority < ALWAYS and (priority <= _priority or not interrupts):
		return {}
	var line := _build(category, vars)
	if line.is_empty():
		return {}
	line["priority"] = priority
	line["duration"] = _duration(line.text)
	_priority = priority
	_free_at = _now + line.duration
	return line


## Tire dans la moitié la moins récemment utilisée des phrases dont on connaît toutes les variables.
func _build(category: String, vars: Dictionary) -> Dictionary:
	var bank: Array = Lines.BANK.get(category, [])
	var usable: Array[Vector3] = []   # (dernière utilisation, départage, rang)
	for i in bank.size():
		if _fits(bank[i], vars):
			usable.append(Vector3(_used.get("%s.%d" % [category, i], 0), _rng.randf(), i))
	if usable.is_empty():
		return {}
	usable.sort()
	var pick := int(usable[_rng.randi_range(0, ceili(usable.size() / 2.0) - 1)].z)
	var key := "%s.%d" % [category, pick]
	_serial += 1
	_used[key] = _serial
	return {"text": _fill(bank[pick], vars), "key": key}


static func _fits(template: String, vars: Dictionary) -> bool:
	var from := template.find("{")
	while from >= 0:
		var to := template.find("}", from)
		if String(vars.get(template.substr(from + 1, to - from - 1), "")).is_empty():
			return false
		from = template.find("{", to)
	return true


static func _fill(template: String, vars: Dictionary) -> String:
	var text := template
	for k: String in vars:
		var value := String(vars[k])
		var slot := "{%s}" % k
		# Élision : « le service d'Aubin », pas « de Aubin ».
		if not value.is_empty() and "AEIOUÀÂÉÈÊËÎÏÔÖÛÜ".contains(value[0]):
			text = text.replace(" de " + slot, " d'" + slot).replace(" que " + slot, " qu'" + slot)
			if text.begins_with("De " + slot):
				text = "D'" + text.substr(3)
		text = text.replace(slot, value)
	# Espace insécable : la ponctuation double ne passe jamais seule à la ligne.
	for mark in ["!", "?", ":"]:
		text = text.replace(" " + mark, "\u00a0" + mark)
	return text


static func _duration(text: String) -> float:
	return clampf(1.6 + text.length() * 0.045, 2.4, 5.5)


# ---------------------------------------------------------------- variables

func _vars(state: MatchState, team: int, player: int) -> Dictionary:
	var home: int = state.teams[0].score
	var away: int = state.teams[1].score
	var vars := {
		"domicile": config.home.name,
		"exterieur": config.away.name,
		"stade": config.home.stadium_name,
		"score": "%d à %d" % [maxi(home, away), mini(home, away)],
		"n": str(home) if home == away else "",
		"joueur": _name(state, player),
	}
	if team == 0 or team == 1:
		vars["equipe"] = config.home.name if team == 0 else config.away.name
		vars["adverse"] = config.away.name if team == 0 else config.home.name
	return vars


static func _ball_team(state: MatchState, fouling: int) -> int:
	return 1 - fouling if fouling >= 0 else state.owner_team()


static func _name(state: MatchState, player: int) -> String:
	if player < 0 or player >= state.players.size():
		return ""
	return _last_name(state.players[player].data)


static func _last_name(p: PlayerData) -> String:
	if p == null:
		return ""
	return p.last_name if not p.last_name.is_empty() else p.full_name()

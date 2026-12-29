extends SceneTree
## Tests sans écran des commentaires : -s res://tests/commentary_test.gd
## Ajouter « -- --print » pour relire les phrases du premier match.

const Commentator := preload("res://commentary/commentator.gd")
const Lines := preload("res://commentary/lines.gd")

const MATCHES := 20
const VARS := ["joueur", "passeur", "gardien", "entrant", "sortant", "equipe", "adverse",
	"domicile", "exterieur", "stade", "score", "n", "minutes"]

var _fails := 0
var _db: Node
var _state: MatchState
var _com: RefCounted
var _out: Array[Dictionary] = []    # phrases sorties : { line, ev, t }
var _sent := 0
var _print := false


func _init() -> void:
	_run()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_fails += 1
		if _fails <= 30:
			print("ÉCHEC : ", message)


func _run() -> void:
	await process_frame
	_db = root.get_node("Db")
	_test_bank()
	_test_situations()
	_test_elision()
	_test_determinism()
	_test_twenty_matches()
	print("Commentaires : %d échec(s)" % _fails)
	quit(1 if _fails > 0 else 0)


# ---------------------------------------------------------------- outils

func _config(home := 0, away := 1, seed_value := 7) -> MatchConfig:
	var c := MatchConfig.new()
	c.home = _db.clubs()[home]
	c.away = _db.clubs()[away]
	c.seed = seed_value
	return c


func _new_match(config: MatchConfig) -> void:
	_state = MatchState.new()
	_state.config = config
	_state.rng.seed = config.seed
	for t in 2:
		var data: TeamData = config.home if t == 0 else config.away
		var ts := TeamState.new()
		ts.index = t
		ts.data = data
		_state.teams.append(ts)
		for i in 11:
			var p := PlayerState.new()
			p.id = t * 11 + i
			p.team = t
			p.data = data.player_by_id(data.lineup[i])
			p.role = MT.Pos.GK if i == 0 else MT.Pos.CM
			_state.players.append(p)
	_com = Commentator.new()
	_com.setup(config)


## Envoie un événement au commentateur, à `seconds` secondes réelles après le précédent.
func _send(type: MT.Ev, team := -1, player := -1, data := {}, seconds := 8.0) -> Dictionary:
	_state.tick += int(seconds * 60.0)
	_state.events.clear()
	_state.emit(type, team, player, Vector3.ZERO, data)
	var line: Dictionary = _com.on_event(_state.events[0], _state)
	_sent += 1
	if not line.is_empty():
		_out.append({"line": line, "type": type, "t": _state.tick / 60.0})
		var text: String = line.text
		_check(line.keys().size() == 4 and line.has("priority") and line.has("duration") and line.has("key"), "clés : %s" % line)
		_check(not text.contains("{") and not text.contains("}"), "variable oubliée : " + text)
		_check(not text.contains("  ") and text == text.strip_edges(), "espaces : " + text)
		_check(not text.contains(" !") and not text.contains(" ?") and not text.contains(" :"), "espace insécable : " + text)
		_check(line.duration >= 2.4 and line.duration <= 5.5, "durée : %s" % line)
		_check(line.priority >= 1 and line.priority <= 5, "priorité : %s" % line)
		_check(text.length() <= 125, "trop long (%d) : %s" % [text.length(), text])
		if _print:
			print("  %02d' [%d] %s" % [_state.minute(), line.priority, text])
	return line


func _goal(team: int, scorer: int, extra := {}, assist := -1) -> Dictionary:
	_state.teams[team].score += 1
	var data := {"scorer": scorer, "assist": assist, "own_goal": false, "penalty": false, "minute": _state.minute()}
	data.merge(extra, true)
	return _send(MT.Ev.GOAL, team, scorer, data)


func _cat(line: Dictionary) -> String:
	return "" if line.is_empty() else String(line.key).get_slice(".", 0)


# ---------------------------------------------------------------- tests

func _test_bank() -> void:
	var seen := {}
	var total := 0
	for category: String in Lines.BANK:
		var bank: Array = Lines.BANK[category]
		_check(bank.size() >= 4, "moins de 4 phrases : " + category)
		for text: String in bank:
			total += 1
			_check(not seen.has(text), "phrase en double : " + text)
			seen[text] = true
			_check(text.right(1) in [".", "!", "?"], "sans ponctuation finale : " + text)
			var from := text.find("{")
			while from >= 0:
				var to := text.find("}", from)
				_check(text.substr(from + 1, to - from - 1) in VARS, "variable inconnue : " + text)
				from = text.find("{", to)
	print("Banque : %d phrases, %d catégories" % [total, Lines.BANK.size()])


func _test_situations() -> void:
	Commentator.reset_history()
	_new_match(_config())
	_check(_cat(_send(MT.Ev.KICKOFF)).begins_with("opening"), "ouverture")
	_check(_send(MT.Ev.PERIOD_START).is_empty(), "l'ouverture n'est dite qu'une fois")
	_state.clock = 600.0
	var first := _goal(0, 9)
	_check(first.priority == 5, "un but est prioritaire")
	_check(_state.players[9].data.last_name in first.text or _cat(first) == "goal", "le buteur est nommé : " + first.text)
	_check(_cat(first) in ["goal", "goal_opener"], "ouverture du score : " + first.key)
	_check(_cat(_send(MT.Ev.KICKOFF)) == "restart", "reprise après but")
	_check(_cat(_goal(1, 20)) in ["goal", "goal_equalizer"], "égalisation")
	_check(_cat(_goal(0, 9)) == "goal_brace", "doublé")
	_check(_cat(_goal(0, 9)) == "goal_hattrick", "triplé")
	_check(_cat(_goal(1, 3, {"own_goal": true})) == "goal_own", "contre son camp")
	_check(_cat(_goal(1, 15, {"penalty": true})) == "goal_penalty", "penalty")
	_state.period = MT.Period.SECOND
	_state.clock = 88.0 * 60.0
	_check(_cat(_goal(1, 16)) == "goal_late", "but tardif")
	_check(not _goal(0, -1).is_empty(), "but sans buteur connu")

	# Priorités : une frappe n'écrase pas un but, un rouge passe toujours.
	_check(_send(MT.Ev.SHOT, 0, 9, {"dist": 12.0}, 0.5).is_empty(), "le but reste affiché")
	_check(_cat(_send(MT.Ev.RED, 0, 4, {}, 0.1)) == "red", "rouge immédiat")
	_check(_send(MT.Ev.RED, 0, 4, {}, 0.1).is_empty(), "un seul rouge par joueur")
	_check(_cat(_send(MT.Ev.YELLOW, 1, 14, {"second": true})) == "second_yellow", "second jaune")
	_check(_send(MT.Ev.RED, 1, 14, {"second": true}, 0.0).is_empty(), "rouge du second jaune déjà dit")
	_check(_cat(_send(MT.Ev.SHOT, 1, 12, {"dist": 30.0})) == "shot_long", "tir de loin")
	_check(_cat(_send(MT.Ev.SAVE, 0, 0, {"held": false, "hard": true}, 0.6)) == "save", "l'arrêt coupe la frappe")
	var sub := {"out": _state.players[5].data, "in": _state.players[6].data}
	_check(_cat(_send(MT.Ev.SUBSTITUTION, 0, 5, sub)) == "substitution", "remplacement")
	var added := _send(MT.Ev.ADDED_TIME, -1, -1, {"minutes": 1})
	_check("1\u00a0minute" in added.text or "1 minute" in added.text, "singulier : " + added.text)
	_check(not "minutes" in added.text, "singulier : " + added.text)

	# Fin de match, une seule fois.
	var end := _send(MT.Ev.FULL_TIME)
	_check(_cat(end).begins_with("final_"), "fin : " + str(end))
	_check(_send(MT.Ev.MATCH_OVER).is_empty(), "verdict une seule fois")

	# Coupe : égalité, prolongation, tirs au but.
	var cup := _config()
	cup.extra_time = true
	cup.shootout = true
	_new_match(cup)
	_state.period = MT.Period.SECOND
	_check(_cat(_send(MT.Ev.FULL_TIME)) == "to_extra", "vers la prolongation")
	_state.period = MT.Period.EXTRA_FIRST
	_check(_cat(_send(MT.Ev.PERIOD_START)) == "extra_time", "prolongation")
	_state.period = MT.Period.EXTRA_SECOND
	_check(_cat(_send(MT.Ev.FULL_TIME)) == "to_shootout", "vers les tirs au but")
	_state.period = MT.Period.SHOOTOUT
	_check(_cat(_send(MT.Ev.PERIOD_START)) == "shootout_start", "début de séance")
	_state.teams[0].shootout = [1, 1, 1]
	_state.teams[1].shootout = [0, 1, 0]
	_check(_cat(_send(MT.Ev.SHOOTOUT_KICK, 1, -1, {"scored": false})) == "shootout_missed", "tir manqué")
	var won := _send(MT.Ev.MATCH_OVER)
	_check(_cat(won) == "final_shootout" and cup.home.name in won.text, "vainqueur aux tirs au but : " + str(won))

	# Derby, mi-temps, et tout type d'événement sans données ni joueur.
	var derby := _config()
	derby.away = _db.team(derby.home.rival_id)
	_new_match(derby)
	_check(_cat(_send(MT.Ev.KICKOFF)) == "opening_derby", "derby")
	_check(_cat(_send(MT.Ev.HALF_TIME)) == "half_time_goalless", "mi-temps sans but")
	for type: int in MT.Ev.values():
		_send(type)


func _test_elision() -> void:
	var text: String = Commentator._fill("Le service de {passeur}.", {"passeur": "Aubin"})
	_check(text == "Le service d'Aubin.", "élision : " + text)
	text = Commentator._fill("Le service de {passeur}.", {"passeur": "Morel"})
	_check(text == "Le service de Morel.", "sans élision : " + text)


func _play_short(config: MatchConfig) -> Array:
	Commentator.reset_history()
	_new_match(config)
	_out.clear()
	_scripted_match(config.seed)
	return _out.map(func(o: Dictionary) -> String: return o.line.text)


func _test_determinism() -> void:
	var a := _play_short(_config(2, 3, 41))
	var state_after := _state.rng.state
	var b := _play_short(_config(2, 3, 41))
	_check(a == b, "même graine, mêmes phrases")
	var fresh := RandomNumberGenerator.new()
	fresh.seed = 41
	_check(state_after == fresh.state, "le tirage de la simulation ne doit pas bouger")


## Un match inventé : environ 4 minutes par mi-temps, un événement toutes les 1 à 2 secondes.
func _scripted_match(seed_value: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value * 977
	_state.teams[0].stats.possession = 0.0
	for half in 2:
		_state.period = MT.Period.FIRST if half == 0 else MT.Period.SECOND
		_state.clock = half * 2700.0
		_send(MT.Ev.KICKOFF, 0, -1, {}, 3.0)
		while _state.clock < (half + 1) * 2700.0:
			var gap := r.randf_range(0.6, 2.2)
			_state.clock += gap * 11.25
			var t := r.randi_range(0, 1)
			var p := t * 11 + r.randi_range(1, 10)
			var keeper := (1 - t) * 11
			_state.teams[t].stats.possession += gap * (1.6 if t == 0 else 0.7)
			var roll := r.randf()
			if roll < 0.55:
				var kind: int = [MT.Act.PASS, MT.Act.PASS, MT.Act.PASS, MT.Act.THROUGH, MT.Act.LOB, MT.Act.CROSS][r.randi_range(0, 5)]
				_send(MT.Ev.PASS, t, p, {"kind": kind, "dist": r.randf_range(5.0, 45.0)}, gap)
			elif roll < 0.63:
				_send(MT.Ev.PASS_INTERCEPTED, t, p, {}, gap)
			elif roll < 0.69:
				_send(MT.Ev.TACKLE_WON, t, p, {}, gap)
			elif roll < 0.78:
				var header := r.randf() < 0.15
				var dist := r.randf_range(6.0, 32.0)
				_send(MT.Ev.SHOT, t, p, {"dist": dist, "header": header}, gap)
				var fate := r.randf()
				if fate < 0.17:
					_goal(t, p, {}, t * 11 + r.randi_range(1, 10) if r.randf() < 0.7 else -1)
					_send(MT.Ev.KICKOFF, 1 - t, -1, {}, 8.0)
				elif fate < 0.55:
					_send(MT.Ev.SAVE, 1 - t, keeper, {"held": r.randf() < 0.4, "hard": r.randf() < 0.4}, 0.6)
				elif fate < 0.62:
					_send(MT.Ev.POST, t, p, {}, 0.6)
				elif fate < 0.85:
					_send(MT.Ev.NEAR_MISS, t, p, {}, 0.6)
				else:
					_send(MT.Ev.SHOT_BLOCKED, 1 - t, keeper + 3, {}, 0.3)
			elif roll < 0.82:
				_send(MT.Ev.FOUL, t, p, {"severity": r.randf()}, gap)
				_send(MT.Ev.FREE_KICK, 1 - t, -1, {}, 0.0)
				if r.randf() < 0.25:
					_send(MT.Ev.YELLOW, t, p, {}, 0.5)
			elif roll < 0.86:
				_send(MT.Ev.CORNER, t, -1, {}, gap)
			elif roll < 0.90:
				_send(MT.Ev.THROW_IN, t, -1, {}, gap)
			elif roll < 0.93:
				_send(MT.Ev.OFFSIDE, t, p, {}, gap)
			elif roll < 0.95:
				_send(MT.Ev.GOAL_KICK, t, -1, {}, gap)
			elif roll < 0.965:
				_send(MT.Ev.SKILL_USED, t, p, {"success": true}, gap)
			elif roll < 0.975:
				_send(MT.Ev.KEEPER_CLAIM, 1 - t, keeper, {}, gap)
		_send(MT.Ev.ADDED_TIME, -1, -1, {"minutes": r.randi_range(1, 4)}, 2.0)
		_send(MT.Ev.HALF_TIME if half == 0 else MT.Ev.FULL_TIME, -1, -1, {}, 5.0)
	_send(MT.Ev.MATCH_OVER, -1, -1, {}, 3.0)


func _test_twenty_matches() -> void:
	Commentator.reset_history()
	_out.clear()
	_sent = 0
	var per_match: Array[int] = []
	for m in MATCHES:
		var config := _config(m % 16, (m + 5) % 16, 100 + m)
		config.weather = m % 4 as MT.Weather
		config.time_of_day = m % 3 as MT.TimeOfDay
		_new_match(config)
		var before := _out.size()
		_print = m == 0 and OS.get_cmdline_user_args().has("--print")
		_scripted_match(config.seed)
		_print = false
		per_match.append(_out.size() - before)

	# Répétitions : on suit chaque phrase de base (avant remplacement des noms).
	var uses := {}          # catégorie -> nombre d'utilisations
	var last := {}          # clé -> rang d'utilisation dans sa catégorie
	var last_global := {}   # clé -> rang parmi toutes les phrases
	var min_global := 1 << 30
	var spoken := 0
	var keys := {}
	for o in _out:
		for key: String in String(o.line.key).split("+"):
			var category := key.get_slice(".", 0)
			var n: int = Lines.BANK[category].size()
			var rank: int = uses.get(category, 0)
			uses[category] = rank + 1
			# Les phrases à variable absente réduisent le choix : marge d'une phrase.
			var needed := maxi(1, n / 2 - 2)
			if last.has(key):
				_check(rank - int(last[key]) >= needed, "%s revient après %d emploi(s), minimum %d" % [key, rank - int(last[key]), needed])
			if last_global.has(key):
				min_global = mini(min_global, spoken - int(last_global[key]))
			last[key] = rank
			last_global[key] = spoken
			spoken += 1
			keys[key] = true
	_check(min_global >= 3, "une phrase revient presque aussitôt (%d)" % min_global)

	# Deux phrases identiques ne doivent pas se suivre de près à l'écran.
	var closest := 1 << 30
	var seen := {}
	for i in _out.size():
		var text: String = _out[i].line.text
		if seen.has(text):
			closest = mini(closest, i - int(seen[text]))
		seen[text] = i
	_check(closest >= 8, "texte identique à %d phrases d'écart" % closest)

	var mean := float(_out.size()) / MATCHES
	_check(mean > 60.0 and mean < 200.0, "bavardage anormal : %.0f phrases par match" % mean)
	print("%d matchs : %d événements, %d phrases (%.0f par match, de %d à %d), %d phrases de base différentes" % [
		MATCHES, _sent, _out.size(), mean, per_match.min(), per_match.max(), keys.size()])
	print("Écart minimal avant qu'une phrase de base revienne : %d phrases ; texte identique : %d" % [min_global, closest])

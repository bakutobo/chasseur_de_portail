extends RefCounted
## Socle commun aux modes jouables : compétitions, avance des jours, lien avec le match joué.

const Link := preload("db_link.gd")
const Cal := preload("cal.gd")
const Comps := preload("comps.gd")
const Squad := preload("squad.gd")
const QuickSim := preload("quick_sim.gd")

signal day_played(day: int, results: Array)          ## rencontres jouées ce jour-là
signal competition_event(event: Dictionary)          ## { type: "draw" | "champion", comp, ... }

## Tout ce qui est sauvegardé (données simples uniquement).
var state: Dictionary = {}
var rng := RandomNumberGenerator.new()
var autosave_enabled := true
var last_results: Array = []   ## fiches des rencontres de la dernière journée jouée


func _begin(kind: String, user_team: int, seed_value: int, day: int) -> void:
	rng.seed = seed_value if seed_value != 0 else randi()
	state = {"kind": kind, "user_team": user_team, "day": day, "comps": [], "form": {}}


# --- Composition de l'équipe du joueur --------------------------------------
# Tant que l'entraîneur n'a rien choisi, la meilleure équipe du jour est alignée. Dès qu'il modifie
# la composition (ici ou directement dans TeamData), elle devient sa composition préférée : les
# absents sont remplacés le temps de leur absence, puis reprennent leur place.

## Choisit la composition préférée.
func set_lineup(lineup: Array, bench: Array) -> void:
	var t := user_team()
	if t == null:
		return
	t.lineup.assign(lineup)
	t.bench.assign(bench)
	state.preferred = {"lineup": lineup.duplicate(), "bench": bench.duplicate(), "formation": t.formation}
	_remember_lineup(t)


## Revient à la composition automatique.
func use_auto_lineup() -> void:
	state.preferred = {}
	var t := user_team()
	if t:
		Squad.write(t, Squad.pick(t))
		_remember_lineup(t)


## Met à jour TeamData.lineup et bench pour le prochain match.
func prepare_lineup() -> void:
	var t := user_team()
	if t == null:
		return
	if state.has("written") and (Array(t.lineup) != state.written[0] or Array(t.bench) != state.written[1]):
		state.preferred = {"lineup": Array(t.lineup), "bench": Array(t.bench), "formation": t.formation}
	var preferred: Dictionary = state.get("preferred", {})
	if not preferred.is_empty() and preferred.formation == t.formation:
		t.lineup.assign(preferred.lineup)
		t.bench.assign(preferred.bench)
		Squad.keep_lineup(t)
	else:
		state.preferred = {}
		Squad.write(t, Squad.pick(t))
	_remember_lineup(t)


func _remember_lineup(t: TeamData) -> void:
	state.written = [Array(t.lineup).duplicate(), Array(t.bench).duplicate()]


## Appelé par SaveGame avant d'écrire.
func prepare_save() -> Dictionary:
	state.rng_seed = rng.seed
	state.rng_state = rng.state
	return state


func restore_state(saved: Dictionary) -> void:
	state = saved
	rng.seed = saved.get("rng_seed", 1)
	rng.state = saved.get("rng_state", 1)


func kind() -> String:
	return state.kind


func today() -> int:
	return state.day


func today_text() -> String:
	return Cal.text(state.day)


func user_team_id() -> int:
	return state.user_team


func user_team() -> TeamData:
	return Link.team(state.user_team) if state.user_team >= 0 else null


func competitions() -> Array:
	return state.comps


func comp(id: String) -> Dictionary:
	for c: Dictionary in state.comps:
		if c.id == id:
			return c
	return {}


func table(comp_id: String, group := -1) -> Array:
	return Comps.table(comp(comp_id), group)


func scorers(comp_id: String, count := 20) -> Array:
	return Comps.leaders(comp(comp_id), "goals", count)


func assists(comp_id: String, count := 20) -> Array:
	return Comps.leaders(comp(comp_id), "assists", count)


func best_ratings(comp_id: String, count := 20) -> Array:
	return Comps.leaders(comp(comp_id), "rating", count)


func clean_sheets(comp_id: String, count := 20) -> Array:
	return Comps.clean_sheets(comp(comp_id), count)


## Cinq derniers résultats toutes compétitions : "V", "N", "D".
func team_form(tid: int) -> Array:
	return state.form.get(tid, [])


func is_over() -> bool:
	for c: Dictionary in state.comps:
		if c.phase != "done":
			return false
	return true


## Toutes les rencontres d'une équipe, triées par date.
func fixtures_of(tid: int) -> Array:
	var out: Array = []
	for c: Dictionary in state.comps:
		for f: Dictionary in c.fixtures:
			if f.home == tid or f.away == tid:
				out.append(f)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.day < b.day)
	return out


## Prochaine rencontre de l'équipe (la vôtre par défaut), {} s'il n'y en a plus de connue.
## La fiche porte en plus "comp_name" et "round_name".
func next_fixture(tid := -2) -> Dictionary:
	var t: int = state.user_team if tid == -2 else tid
	var best := {}
	var best_comp := {}
	for c: Dictionary in state.comps:
		for f: Dictionary in c.fixtures:
			if not f.played and (f.home == t or f.away == t) and (best.is_empty() or f.day < best.day):
				best = f
				best_comp = c
	if best.is_empty():
		return {}
	var out := best.duplicate(true)
	out.comp_name = best_comp.name
	out.round_name = best_comp.rounds[best.round].name
	return out


func _user_fixture_today() -> Dictionary:
	for c: Dictionary in state.comps:
		for f: Dictionary in c.fixtures:
			if f.day == state.day and not f.played and (f.home == state.user_team or f.away == state.user_team):
				return f
	return {}


func match_today() -> bool:
	return not _user_fixture_today().is_empty()


## Joue les jours jusqu'au prochain match de votre équipe (sans le jouer).
## Rend { reason: "match" | "over" | autre (carrière), day, fixture }.
func advance_to_next_match() -> Dictionary:
	var guard := 0
	while guard < 800:
		guard += 1
		var f := _user_fixture_today()
		if not f.is_empty():
			return {"reason": "match", "day": state.day, "fixture": f}
		var stop := _stop_reason()
		if stop != "":
			return {"reason": stop, "day": state.day, "fixture": {}}
		advance_day()
	return {"reason": "over", "day": state.day, "fixture": {}}


func _stop_reason() -> String:
	return "over" if is_over() else ""


## Joue la journée en cours (tout, y compris votre match simulé) puis passe au lendemain.
func advance_day() -> Array:
	last_results = []
	_play_day({})
	_next_day()
	return last_results


## Avance jusqu'au jour du prochain match ; {} s'il n'y en a plus (fini, ou entraîneur sans club).
func _seek_match() -> Dictionary:
	var report := advance_to_next_match()
	var guard := 0
	while report.reason != "match" and report.reason != "over" and report.reason != "sacked" and guard < 800:
		guard += 1
		report = advance_to_next_match()
	return report.fixture if report.reason == "match" else {}


## Prépare le prochain match (avance le temps jusqu'à son jour). null s'il n'y en a plus.
func next_match_config() -> MatchConfig:
	var f := _seek_match()
	return null if f.is_empty() else _config(f)


func _config(f: Dictionary) -> MatchConfig:
	var c := comp(f.comp)
	var config := MatchConfig.new()
	config.home = Link.team(f.home)
	config.away = Link.team(f.away)
	for t: TeamData in [config.home, config.away]:
		if t.id == state.user_team:
			prepare_lineup()
		else:
			Squad.write(t, Squad.pick(t))
	var kits: Array = Link.db().kits_for(config.home, config.away)
	config.home_kit = kits[0]
	config.away_kit = kits[1]
	config.stadium_id = "arena" if f.neutral else config.home.stadium_id
	var date := Cal.date_of(f.day)
	if date.weekday != 6 and date.weekday != 0:
		config.time_of_day = MT.TimeOfDay.NIGHT
	else:
		config.time_of_day = [MT.TimeOfDay.DAY, MT.TimeOfDay.DAY, MT.TimeOfDay.SUNSET][rng.randi_range(0, 2)]
	var cold: bool = date.month in [12, 1, 2]
	var roll := rng.randf()
	if roll < (0.06 if cold else 0.0):
		config.weather = MT.Weather.SNOW
	elif roll < (0.3 if cold else 0.14):
		config.weather = MT.Weather.RAIN
	elif roll < 0.5:
		config.weather = MT.Weather.CLOUDY
	var settings := _node("Settings")
	if settings:
		config.half_minutes = float(settings.get_v("half_minutes"))
		config.difficulty = int(settings.get_v("difficulty")) as MT.Difficulty
	config.human_teams.assign([0 if f.home == state.user_team else 1])
	config.extra_time = f.ko
	config.shootout = f.ko
	config.seed = rng.randi() + 1
	config.competition = "%s · %s" % [c.name, c.rounds[f.round].name]
	config.context = {"mode": state.kind, "comp": c.id, "fixture": f.id}
	return config


static func _node(node_name: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null(node_name) if tree else null


## Reçoit le résultat du match joué, simule les autres rencontres du jour et passe au lendemain.
## Rend les fiches de la journée. Un match abandonné reste à jouer.
func apply_result(result: MatchResult) -> Array:
	if result == null or result.abandoned:
		return []
	var f := {}
	var c := comp(str(result.context.get("comp", "")))
	for x: Dictionary in c.get("fixtures", []):
		if x.id == result.context.get("fixture", -1) and not x.played:
			f = x
	if f.is_empty():
		f = _user_fixture_today()
		if f.is_empty() or f.home != result.home_id or f.away != result.away_id:
			return []
		c = comp(f.comp)
	last_results = []
	_play_day({"comp": c, "fixture": f, "result": result})
	_next_day()
	if autosave_enabled:
		var saver := _node("SaveGame")
		if saver and saver.has_method("autosave"):
			saver.autosave(self)
	return last_results


## Simule votre prochain match et l'applique. null s'il n'y en a plus.
func sim_next_match() -> MatchResult:
	var f := _seek_match()
	if f.is_empty():
		return null
	var r := _simulate(f, true)
	apply_result(r)
	return r


## Termine toutes les compétitions en simulant.
func simulate_to_end() -> void:
	var guard := 0
	while not is_over() and guard < 800:
		guard += 1
		advance_day()


func _simulate(f: Dictionary, user_involved: bool) -> MatchResult:
	var form := [_form_value(f.home), _form_value(f.away)]
	if user_involved:
		prepare_lineup()
	return QuickSim.simulate(Link.team(f.home), Link.team(f.away), {
		"rng": rng, "neutral": f.neutral, "extra_time": f.ko, "shootout": f.ko, "form": form,
		"lineups": [user_involved and f.home == state.user_team, user_involved and f.away == state.user_team],
		"context": {"mode": state.kind, "comp": f.comp, "fixture": f.id}})


func _form_value(tid: int) -> float:
	var v := 0.0
	for m: String in team_form(tid):
		v += 0.2 if m == "V" else (-0.2 if m == "D" else 0.0)
	return v


func _play_day(played: Dictionary) -> void:
	var day: int = state.day
	var results: Array = []
	for c: Dictionary in state.comps:
		var any := false
		for f: Dictionary in c.fixtures:
			if f.played or f.day > day:
				continue
			any = true
			var r: MatchResult
			if not played.is_empty() and is_same(f, played.fixture):
				r = played.result
			else:
				r = _simulate(f, f.home == state.user_team or f.away == state.user_team)
			_apply(c, f, r)
			results.append(f.duplicate(true))
		if any:
			for event: Dictionary in Comps.progress(c, rng):
				_on_comp_event(c, event)
				competition_event.emit(event)
	last_results = results
	if not results.is_empty():
		day_played.emit(day, results)


func _apply(c: Dictionary, f: Dictionary, r: MatchResult) -> void:
	if f.ko and r.score[0] == r.score[1] and r.shootout_score[0] == r.shootout_score[1]:
		r.shootout_score.assign([5, 4] if rng.randf() < 0.5 else [4, 5])
	var teams := [Link.team(f.home), Link.team(f.away)]
	if r.ratings.is_empty():
		# Résultat sans notes : on considère que les onze alignés ont joué.
		for t: TeamData in teams:
			for pid: int in t.lineup:
				r.ratings[pid] = 6.0
	var keepers := [-1, -1]
	var cards := {}
	for card: Dictionary in r.cards:
		var got: Array = cards.get(card.player_id, [0, 0])
		got[1 if card.red else 0] += 1
		cards[card.player_id] = got
	for i in 2:
		var t: TeamData = teams[i]
		for p: PlayerData in t.players:
			if not r.ratings.has(p.id):
				# Les absents purgent leur peine et se soignent à chaque match manqué.
				if p.injured_matches > 0:
					p.injured_matches -= 1
				if p.suspended_matches > 0:
					p.suspended_matches -= 1
				continue
			if p.pos == MT.Pos.GK and keepers[i] < 0:
				keepers[i] = p.id
			for q: PlayerData in _with_source(p):
				var s: Dictionary = q.season_stats
				s["apps"] = int(s.get("apps", 0)) + 1
				s["rating_sum"] = float(s.get("rating_sum", 0.0)) + float(r.ratings[p.id])
			p.fitness = float(r.fitness.get(p.id, p.fitness))
	for g: Dictionary in r.goals:
		if not g.own_goal:
			_count(g.player_id, "goals")
			_count(g.assist_id, "assists")
	for pid: int in cards:
		var p := Link.player(pid)
		if p == null:
			continue
		var yellows: int = cards[pid][0]
		for n in yellows:
			_count(pid, "yellow")
		var ban := 0
		if cards[pid][1] > 0:
			_count(pid, "red")
			ban = 2 if yellows == 0 else 1
		elif yellows > 0 and int(p.season_stats.get("yellow", 0)) % 5 == 0:
			ban = 1
		for q: PlayerData in _with_source(p):
			q.suspended_matches += ban
	for hurt: Dictionary in r.injuries:
		var p := Link.player(hurt.player_id)
		if p:
			for q: PlayerData in _with_source(p):
				q.injured_matches = maxi(q.injured_matches, int(hurt.matches))
	for i in 2:
		var diff: int = r.score[i] - r.score[1 - i]
		var t: TeamData = teams[i]
		for p: PlayerData in t.players:
			var played := r.ratings.has(p.id)
			var move := (0.035 if diff > 0 else (-0.03 if diff < 0 else 0.0)) * (1.0 if played else 0.4)
			# Sans temps de jeu, un bon joueur s'impatiente ; le moral revient vers le calme.
			if not played and p.injured_matches == 0:
				move -= 0.012
			elif played:
				move += 0.008
			p.morale = clampf(p.morale + move + (0.6 - p.morale) * 0.03, 0.05, 1.0)
		var form: Array = state.form.get(t.id, [])
		form.append("V" if diff > 0 else ("D" if diff < 0 else "N"))
		if form.size() > 5:
			form.pop_front()
		state.form[t.id] = form
	Comps.record(c, f, r, keepers)
	_after_match(c, f, r)


func _count(pid: int, key: String) -> void:
	if pid < 0:
		return
	var p := Link.player(pid)
	if p:
		for q: PlayerData in _with_source(p):
			q.season_stats[key] = int(q.season_stats.get(key, 0)) + 1


## Le joueur et, pour un sélectionné, sa fiche en club.
static func _with_source(p: PlayerData) -> Array:
	var original := Link.player(p.source_id) if p.source_id >= 0 else null
	return [p, original] if original else [p]


func _next_day() -> void:
	state.day += 1
	_recover()


## Récupération physique quotidienne.
func _recover() -> void:
	var seen := {}
	for c: Dictionary in state.comps:
		for tid: int in c.teams:
			if seen.has(tid):
				continue
			seen[tid] = true
			for p: PlayerData in Link.team(tid).players:
				if p.fitness < 1.0:
					p.fitness = minf(1.0, p.fitness + 0.05 + float(p.attrs.get("stamina", 60)) * 0.0006)


## Points d'extension de la carrière.
func _after_match(_c: Dictionary, _f: Dictionary, _r: MatchResult) -> void:
	pass


func _on_comp_event(_c: Dictionary, _event: Dictionary) -> void:
	pass


## Ligne de résumé pour les sauvegardes.
func summary() -> Dictionary:
	var t := user_team()
	return {"kind": state.kind, "club": t.name if t else "Sans club", "date": Cal.text(state.day, false),
		"season": Cal.season_name(state.get("year", Cal.date_of(state.day).year))}

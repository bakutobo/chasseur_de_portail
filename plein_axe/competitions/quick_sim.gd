extends RefCounted
## Résultat statistique d'un match entre deux équipes, en moins d'une milliseconde.

const Link := preload("db_link.gd")
const Squad := preload("squad.gd")

const BASE_GOALS := 1.27      ## buts attendus par équipe à niveau égal, terrain neutre
const GAP_WEIGHT := 0.046     ## effet d'un point d'écart de niveau
## Poids de chaque poste (ordre de MT.Pos) dans l'attaque, le milieu et la défense.
const W_ATT := [0.0, 0.15, 0.08, 0.15, 0.3, 0.3, 0.15, 0.35, 0.7, 0.6, 0.6, 0.9, 0.9, 1.0, 1.0]
const W_MID := [0.0, 0.3, 0.15, 0.3, 0.45, 0.45, 0.8, 1.0, 0.9, 0.7, 0.7, 0.3, 0.3, 0.4, 0.1]
const W_DEF := [0.0, 0.8, 1.0, 0.8, 0.7, 0.7, 0.6, 0.3, 0.1, 0.2, 0.2, 0.05, 0.05, 0.0, 0.0]
const W_GOAL := [0.003, 0.7, 0.8, 0.7, 1.0, 1.0, 1.0, 2.2, 3.8, 2.8, 2.8, 4.6, 4.6, 6.0, 7.5]
const W_ASSIST := [0.1, 2.2, 0.7, 2.2, 2.8, 2.8, 1.5, 3.2, 5.0, 4.2, 4.2, 4.5, 4.5, 3.2, 2.5]
const W_CARD := [0.15, 1.3, 1.7, 1.3, 1.2, 1.2, 1.8, 1.3, 0.8, 0.9, 0.9, 0.6, 0.6, 0.6, 0.7]


## opts : rng ou seed, neutral, extra_time, shootout, injuries (vrai par défaut),
## form [-1..1, -1..1], lineups [bool, bool] (garder la composition choisie), context.
static func simulate(home: TeamData, away: TeamData, opts: Dictionary = {}) -> MatchResult:
	var rng: RandomNumberGenerator = opts.get("rng")
	if rng == null:
		rng = RandomNumberGenerator.new()
		if opts.has("seed"):
			rng.seed = int(opts.seed)
		else:
			rng.randomize()
	var keep: Array = opts.get("lineups", [false, false])
	var teams := [home, away]
	var sides: Array = []
	for i in 2:
		sides.append(_side(teams[i], keep[i]))

	var form: Array = opts.get("form", [0.0, 0.0])
	var lambda := [0.0, 0.0]
	for i in 2:
		var s: Dictionary = sides[i]
		var o: Dictionary = sides[1 - i]
		lambda[i] = BASE_GOALS * exp((s.attack - o.defense) * GAP_WEIGHT) * exp(float(form[i]) * 0.07)
	if not opts.get("neutral", false):
		lambda[0] *= 1.14
		lambda[1] *= 0.89
	for i in 2:
		var bold := float(int(teams[i].tactics.get("mentality", MT.Mentality.BALANCED)) - MT.Mentality.BALANCED)
		lambda[i] *= 1.0 + 0.06 * bold
		lambda[1 - i] *= 1.0 + 0.05 * bold

	var r := MatchResult.new()
	r.home_id = home.id
	r.away_id = away.id
	r.context = opts.get("context", {}).duplicate()
	var injuries_on: bool = opts.get("injuries", true)
	for i in 2:
		_substitutions(sides[i], rng)
	for i in 2:
		var red_at := _cards(r, sides[i], i, rng)
		if red_at >= 0:
			var share := (90.0 - red_at) / 90.0
			lambda[i] *= 1.0 - 0.32 * share
			lambda[1 - i] *= 1.0 + 0.45 * share
		if injuries_on:
			_injury(r, sides[i], i, rng)

	var goals := [0, 0]
	for i in 2:
		goals[i] = _poisson(clampf(lambda[i], 0.12, 4.6), rng)
		for g in goals[i]:
			_goal(r, sides, i, _minute(rng), rng)
	# Mené d'un but, on pousse jusqu'au bout : quelques égalisations tardives en plus.
	if absi(goals[0] - goals[1]) == 1 and rng.randf() < 0.07:
		var behind := 0 if goals[0] < goals[1] else 1
		goals[behind] += 1
		_goal(r, sides, behind, rng.randi_range(82, 90), rng)
	if goals[0] == goals[1] and opts.get("extra_time", false):
		r.after_extra = true
		for i in 2:
			var more := _poisson(lambda[i] * 0.3, rng)
			goals[i] += more
			for g in more:
				_goal(r, sides, i, rng.randi_range(91, 120), rng)
	r.score.assign(goals)
	if goals[0] == goals[1] and opts.get("shootout", false):
		r.shootout_score.assign(_shootout(sides, rng))
	r.goals.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.minute < b.minute)

	_ratings_and_fitness(r, sides, rng)
	_team_stats(r, sides, lambda, rng)
	return r


static func _side(t: TeamData, keep: bool) -> Dictionary:
	var sel: Dictionary = Squad.keep_lineup(t) if keep else Squad.pick(t)
	var roles := Formations.roles(t.formation)
	var on: Array = []   # [joueur, poste, entrée, sortie, niveau]
	var att := 0.0
	var mid := 0.0
	var def := 0.0
	var wa := 0.0
	var wm := 0.0
	var wd := 0.0
	var gk := 40.0
	for i in sel.starters.size():
		var p: PlayerData = sel.starters[i]
		var role: int = roles[i]
		var e := Squad.effective(p, role)
		on.append([p, role, 0, 90, e])
		if role == MT.Pos.GK:
			gk = e
		att += e * W_ATT[role]
		wa += W_ATT[role]
		mid += e * W_MID[role]
		wm += W_MID[role]
		def += e * W_DEF[role]
		wd += W_DEF[role]
	att /= maxf(wa, 0.01)
	mid /= maxf(wm, 0.01)
	def /= maxf(wd, 0.01)
	var bench: Array = sel.bench.duplicate()
	return {"team": t, "on": on, "bench": bench, "attack": att * 0.65 + mid * 0.35,
		"defense": def * 0.55 + mid * 0.25 + gk * 0.2, "mid": mid, "subs": 5, "cards": {}}


static func _substitute(s: Dictionary, index: int, minute: int) -> bool:
	if s.subs <= 0:
		return false
	var out: Array = s.on[index]
	var best := -1
	var best_v := -1e9
	for i in s.bench.size():
		var v := Squad.effective(s.bench[i], out[1])
		if v > best_v:
			best_v = v
			best = i
	if best < 0:
		return false
	var p: PlayerData = s.bench[best]
	s.bench.remove_at(best)
	out[3] = minute
	s.on.append([p, out[1], minute, 90, best_v])
	s.subs -= 1
	return true


static func _substitutions(s: Dictionary, rng: RandomNumberGenerator) -> void:
	for n in rng.randi_range(2, 4):
		var i := rng.randi_range(1, 10)
		if i < s.on.size() and s.on[i][3] == 90:
			_substitute(s, i, rng.randi_range(55, 87))


## Entrées présentes à la minute donnée.
static func _present(s: Dictionary, minute: int) -> Array:
	var m := mini(minute, 89)
	return s.on.filter(func(e: Array) -> bool: return e[2] <= m and e[3] > m)


static func _weighted(list: Array, weights: PackedFloat32Array, total: float, rng: RandomNumberGenerator) -> int:
	var x := rng.randf() * total
	for i in list.size():
		x -= weights[i]
		if x <= 0.0:
			return i
	return list.size() - 1


static func _choose(list: Array, table: Array, attr: String, rng: RandomNumberGenerator, skip := -1) -> PlayerData:
	var w := PackedFloat32Array()
	var total := 0.0
	for e: Array in list:
		var p: PlayerData = e[0]
		var v: float = 0.0
		if p.id != skip:
			var a := float(p.attrs.get(attr, 50)) / 70.0
			v = table[e[1]] * a * a * a
		w.append(v)
		total += v
	if total <= 0.0:
		return null
	return list[_weighted(list, w, total, rng)][0]


static func _minute(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(1, 45) if rng.randf() < 0.45 else rng.randi_range(46, 90)


static func _goal(r: MatchResult, sides: Array, team: int, minute: int, rng: RandomNumberGenerator) -> void:
	var mine := _present(sides[team], minute)
	var g := {"team": team, "player_id": -1, "assist_id": -1, "minute": minute, "own_goal": false, "penalty": false}
	var roll := rng.randf()
	if roll < 0.022:
		var p := _choose(_present(sides[1 - team], minute), W_CARD, "aggression", rng)
		if p != null:
			g.player_id = p.id
			g.own_goal = true
			r.goals.append(g)
			return
	var scorer: PlayerData
	if roll > 0.91:
		g.penalty = true
		var taker := int(sides[team].team.takers.get("penalty", -1))
		for e: Array in mine:
			if e[0].id == taker:
				scorer = e[0]
		if scorer == null:
			var best := -1.0
			for e: Array in mine:
				var v: float = e[0].attr("finishing") + e[0].attr("composure")
				if e[1] != MT.Pos.GK and v > best:
					best = v
					scorer = e[0]
	else:
		scorer = _choose(mine, W_GOAL, "finishing", rng)
	if scorer == null:
		scorer = mine[-1][0]
	g.player_id = scorer.id
	if not g.penalty and rng.randf() < 0.74:
		var helper := _choose(mine, W_ASSIST, "vision", rng, scorer.id)
		if helper != null:
			g.assist_id = helper.id
	r.goals.append(g)


## Avertissements et exclusions ; rend la minute de la première exclusion (-1 sinon).
static func _cards(r: MatchResult, s: Dictionary, team: int, rng: RandomNumberGenerator) -> int:
	var minutes: Array = []
	for n in _poisson(1.6, rng):
		minutes.append(rng.randi_range(8, 90))
	minutes.sort()
	if rng.randf() < 0.035:
		minutes.append(-rng.randi_range(20, 88))   # négatif : rouge direct
	var first_red := -1
	for raw: int in minutes:
		var minute := absi(raw)
		var list := _present(s, minute).filter(func(e: Array) -> bool: return int(s.cards.get(e[0].id, 0)) < 2)
		var p := _choose(list, W_CARD, "aggression", rng)
		if p == null:
			continue
		var red := raw < 0
		if not red:
			# Un joueur déjà averti fait attention : seuls quelques seconds jaunes passent.
			if s.cards.has(p.id) and rng.randf() < 0.75:
				continue
			r.cards.append({"team": team, "player_id": p.id, "minute": minute, "red": false})
			s.cards[p.id] = int(s.cards.get(p.id, 0)) + 1
			red = s.cards[p.id] == 2
		if red:
			r.cards.append({"team": team, "player_id": p.id, "minute": minute, "red": true})
			s.cards[p.id] = 2
			for e: Array in s.on:
				if e[0] == p:
					e[3] = mini(e[3], minute)
			if first_red < 0:
				first_red = minute
	return first_red


static func _injury(r: MatchResult, s: Dictionary, team: int, rng: RandomNumberGenerator) -> void:
	if rng.randf() > 0.15:
		return
	var minute := rng.randi_range(5, 88)
	var list := _present(s, minute)
	if list.is_empty():
		return
	var e: Array = list[rng.randi_range(0, list.size() - 1)]
	# Un joueur fatigué se blesse plus volontiers : on tire deux fois et on garde le moins frais.
	var other: Array = list[rng.randi_range(0, list.size() - 1)]
	if other[0].fitness < e[0].fitness:
		e = other
	var games := 1 + int(pow(rng.randf(), 2.4) * 7.0)
	if rng.randf() < 0.04:
		games = rng.randi_range(9, 22)
	r.injuries.append({"team": team, "player_id": e[0].id, "matches": games})
	var index: int = s.on.find(e)
	if not _substitute(s, index, minute):
		e[3] = minute


static func _poisson(lambda: float, rng: RandomNumberGenerator) -> int:
	var limit := exp(-lambda)
	var k := 0
	var p := rng.randf()
	while p > limit and k < 12:
		k += 1
		p *= rng.randf()
	return k


static func _shootout(sides: Array, rng: RandomNumberGenerator) -> Array:
	var takers: Array = [[], []]
	var keeper := [60.0, 60.0]
	for i in 2:
		for e: Array in sides[i].on:
			if e[1] == MT.Pos.GK:
				keeper[i] = (e[0].attr("gk_reflexes") + e[0].attr("gk_diving")) * 0.5
			elif e[3] >= 90:
				takers[i].append((e[0].attr("finishing") + e[0].attr("composure")) * 0.5)
		takers[i].sort()
		takers[i].reverse()
		if takers[i].is_empty():
			takers[i] = [60.0]
	var score := [0, 0]
	var kick := 0
	while true:
		for i in 2:
			var skill: float = takers[i][kick % takers[i].size()]
			var p := clampf(0.76 + (skill - 70.0) * 0.004 - (keeper[1 - i] - 70.0) * 0.004, 0.55, 0.93)
			if rng.randf() < p:
				score[i] += 1
			# Série décidée avant la fin des cinq tirs.
			if kick < 5:
				var left0 := 4 - kick
				var left1 := 5 - kick if i == 0 else 4 - kick
				if score[0] > score[1] + left1 or score[1] > score[0] + left0:
					return score
		if kick >= 4 and score[0] != score[1]:
			return score
		kick += 1
		if kick > 30:
			score[rng.randi_range(0, 1)] += 1
			return score
	return score


static func _ratings_and_fitness(r: MatchResult, sides: Array, rng: RandomNumberGenerator) -> void:
	var end := 120 if r.after_extra else 90
	var mine := {}
	for g: Dictionary in r.goals:
		if not g.own_goal:
			mine[g.player_id] = float(mine.get(g.player_id, 0.0)) + 0.95
		else:
			mine[g.player_id] = float(mine.get(g.player_id, 0.0)) - 0.7
		if g.assist_id >= 0:
			mine[g.assist_id] = float(mine.get(g.assist_id, 0.0)) + 0.55
	for c: Dictionary in r.cards:
		mine[c.player_id] = float(mine.get(c.player_id, 0.0)) - (1.2 if c.red else 0.2)
	for i in 2:
		var diff := r.score[i] - r.score[1 - i]
		var team_bonus := 0.45 if diff > 0 else (-0.35 if diff < 0 else 0.0)
		team_bonus += clampf(diff * 0.08, -0.3, 0.3)
		for e: Array in sides[i].on:
			var p: PlayerData = e[0]
			var out: int = end if e[3] >= 90 else e[3]
			var played: int = maxi(1, out - e[2])
			var share := clampf(played / 60.0, 0.2, 1.0)
			var v: float = 6.35 + rng.randfn(0.0, 0.35) + team_bonus * share + float(mine.get(p.id, 0.0))
			if e[1] <= MT.Pos.LWB:
				v += (0.5 if r.score[1 - i] == 0 else -0.18 * r.score[1 - i]) * share
			r.ratings[p.id] = snappedf(clampf(v, 3.0, 10.0), 0.1)
			var drain: float = (0.2 + (99.0 - p.attr("stamina")) * 0.0025 + maxf(0.0, p.age - 30) * 0.012) * played / 90.0
			if e[1] == MT.Pos.GK:
				drain *= 0.25
			r.fitness[p.id] = clampf(p.fitness - drain, 0.3, 1.0)


static func _team_stats(r: MatchResult, sides: Array, lambda: Array, rng: RandomNumberGenerator) -> void:
	var share := clampf(0.5 + (sides[0].mid - sides[1].mid) * 0.008 + rng.randfn(0.0, 0.035), 0.28, 0.72)
	var yellow := [0, 0]
	var red := [0, 0]
	for c: Dictionary in r.cards:
		if c.red:
			red[c.team] += 1
		else:
			yellow[c.team] += 1
	for i in 2:
		var mine: float = share if i == 0 else 1.0 - share
		var shots: int = r.score[i] + 2 + _poisson(lambda[i] * 6.2, rng)
		var on_target: int = r.score[i] + rng.randi_range(0, maxi(0, (shots - r.score[i]) / 2))
		var passes := int(880.0 * mine + rng.randfn(0.0, 30.0))
		r.stats[i] = {"possession": 5400.0 * mine, "shots": shots, "on_target": on_target,
			"passes": passes, "passes_ok": int(passes * clampf(0.66 + mine * 0.3, 0.6, 0.9)),
			"tackles": rng.randi_range(10, 24), "fouls": yellow[i] * 3 + rng.randi_range(5, 11),
			"corners": rng.randi_range(1, 9), "offsides": rng.randi_range(0, 4), "saves": 0,
			"yellow": yellow[i], "red": red[i], "xg": snappedf(lambda[i] * rng.randf_range(0.8, 1.2), 0.01)}
	for i in 2:
		r.stats[i]["saves"] = maxi(0, r.stats[1 - i].on_target - r.score[1 - i])

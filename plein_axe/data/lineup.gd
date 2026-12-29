extends RefCounted
## Composition automatique : meilleurs joueurs aux bonnes places.

const Ratings := preload("res://data/ratings.gd")
const BENCH_MAX := 9


static func _value(p: PlayerData, pos: int) -> float:
	# Le malus hors poste compte double : on ne déplace un joueur loin de chez lui qu'en dernier recours.
	return Ratings.overall(p, pos) - Ratings.penalty(p, pos) + (p.fitness - 1.0) * 12.0 + (p.morale - 0.6) * 2.0


static func _available(t: TeamData) -> Array[PlayerData]:
	var out: Array[PlayerData] = []
	var out_hurt: Array[PlayerData] = []
	var out_banned: Array[PlayerData] = []
	for p in t.players:
		if p.suspended_matches > 0:
			out_banned.append(p)
		elif p.injured_matches > 0:
			out_hurt.append(p)
		else:
			out.append(p)
	# Effectif décimé : on complète avec des blessés, puis des suspendus, plutôt que de jouer à dix.
	for spare in [out_hurt, out_banned]:
		while out.size() < 11 and not spare.is_empty():
			out.append(spare.pop_back())
	return out


## 11 joueurs dans l'ordre des places de la formation (null si l'effectif est trop court).
static func starters(t: TeamData) -> Array:
	var roles := Formations.roles(t.formation)
	var pool := _available(t)
	var score: Array = []
	for r in roles:
		var row := PackedFloat32Array()
		for p in pool:
			row.append(_value(p, r))
		score.append(row)
	var pick := PackedInt32Array()
	pick.resize(roles.size())
	pick.fill(-1)
	var used := {}
	# Glouton sur la meilleure paire restante, le gardien d'abord.
	for step in mini(roles.size(), pool.size()):
		var best_s := -1
		var best_p := -1
		var best := -INF
		for s in roles.size():
			if pick[s] >= 0 or (step == 0 and s != 0):
				continue
			for i in pool.size():
				if not used.has(i) and score[s][i] > best:
					best = score[s][i]
					best_s = s
					best_p = i
		pick[best_s] = best_p
		used[best_p] = true
	# Puis échanges entre places et avec le banc tant que le total monte.
	var improved := true
	while improved:
		improved = false
		for a in roles.size():
			if pick[a] < 0:
				continue
			for b in range(a + 1, roles.size()):
				if pick[b] >= 0 and score[a][pick[b]] + score[b][pick[a]] > score[a][pick[a]] + score[b][pick[b]] + 0.01:
					var tmp := pick[a]
					pick[a] = pick[b]
					pick[b] = tmp
					improved = true
			for i in pool.size():
				if not used.has(i) and score[a][i] > score[a][pick[a]] + 0.01:
					used.erase(pick[a])
					pick[a] = i
					used[i] = true
					improved = true
	var out: Array = []
	for s in roles.size():
		out.append(pool[pick[s]] if pick[s] >= 0 else null)
	return out


static func apply(t: TeamData) -> void:
	var eleven := starters(t)
	var lineup: Array[int] = []
	var chosen: Array[PlayerData] = []
	for p in eleven:
		if p != null:
			lineup.append(p.id)
			chosen.append(p)
	t.lineup = lineup
	var rest: Array[PlayerData] = []
	for p in t.players:
		if not lineup.has(p.id) and p.injured_matches == 0 and p.suspended_matches == 0:
			rest.append(p)
	rest.sort_custom(func(a, b): return _value(a, a.pos) > _value(b, b.pos))
	# Banc équilibré : un gardien, puis de la couverture par ligne, puis les meilleurs.
	var bench: Array[int] = []
	for group in [[MT.Pos.GK], [MT.Pos.CB], [MT.Pos.RB, MT.Pos.LB, MT.Pos.RWB, MT.Pos.LWB],
			[MT.Pos.CDM, MT.Pos.CM], [MT.Pos.CAM, MT.Pos.RM, MT.Pos.LM], [MT.Pos.RW, MT.Pos.LW], [MT.Pos.ST, MT.Pos.CF]]:
		for p in rest:
			if group.has(p.pos) and not bench.has(p.id):
				bench.append(p.id)
				break
	for p in rest:
		if bench.size() >= BENCH_MAX:
			break
		if not bench.has(p.id) and p.pos != MT.Pos.GK:
			bench.append(p.id)
	t.bench = bench
	if chosen.is_empty():
		return
	t.takers = {
		"penalty": _best(chosen, {"finishing": 2.0, "composure": 2.0, "shot_power": 1.0}),
		"free_kick": _best(chosen, {"curve": 2.0, "long_shots": 1.0, "shot_power": 1.0}),
		# Corners rentrants : pied droit à gauche, pied gauche à droite.
		"corner_left": _best(chosen, {"crossing": 2.0, "curve": 1.0}, 0),
		"corner_right": _best(chosen, {"crossing": 2.0, "curve": 1.0}, 1),
		"captain": _best(chosen, {"reactions": 1.0, "composure": 1.0}, -1, 1.6),
	}


static func _best(players: Array[PlayerData], weights: Dictionary, foot := -1, age_weight := 0.0) -> int:
	var best_id := -1
	var best := -INF
	for p in players:
		if p.pos == MT.Pos.GK:
			continue
		var s := p.age * age_weight
		for k in weights:
			s += p.attr(k) * float(weights[k])
		if foot >= 0 and p.left_footed == (foot == 1):
			s += 8.0
		if s > best:
			best = s
			best_id = p.id
	return best_id

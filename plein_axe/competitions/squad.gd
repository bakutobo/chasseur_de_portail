extends RefCounted
## Choix des compositions : qui est disponible, quel niveau à quel poste, rotation.

const Link := preload("db_link.gd")

static var _roles: Dictionary = {}


static func available(p: PlayerData) -> bool:
	return p.injured_matches <= 0 and p.suspended_matches <= 0


## 0 gardien, 1 défense, 2 milieu, 3 attaque.
static func line_of(pos: int) -> int:
	if pos == MT.Pos.GK:
		return 0
	if pos <= MT.Pos.LWB:
		return 1
	if pos <= MT.Pos.LM:
		return 2
	return 3


static func _twin(a: int, b: int) -> bool:
	const TWINS := [[MT.Pos.RB, MT.Pos.RWB], [MT.Pos.LB, MT.Pos.LWB], [MT.Pos.RM, MT.Pos.RW],
		[MT.Pos.LM, MT.Pos.LW], [MT.Pos.CF, MT.Pos.ST]]
	for t: Array in TWINS:
		if (a == t[0] and b == t[1]) or (a == t[1] and b == t[0]):
			return true
	return false


## Points perdus par un joueur placé hors de son poste.
static func penalty(p: PlayerData, role: int) -> float:
	var pref: int = p.pos
	if pref == role:
		return 0.0
	if (pref == MT.Pos.GK) != (role == MT.Pos.GK):
		return 45.0
	if p.alt_pos.has(role):
		return 1.0
	if _twin(pref, role):
		return 2.0
	var d := absi(line_of(pref) - line_of(role))
	return 5.0 if d == 0 else (11.0 if d == 1 else 18.0)


## Niveau du jour au poste : forme physique et moral comptent.
static func effective(p: PlayerData, role: int) -> float:
	return Link.rating(p) - penalty(p, role) - (1.0 - p.fitness) * 22.0 + (p.morale - 0.6) * 4.0


## { starters: Array (11, dans l'ordre des places), bench: Array (9 au plus) }
static func pick(t: TeamData, formation := "") -> Dictionary:
	var f := formation if formation != "" else t.formation
	var roles: Array = _roles.get(f, [])
	if roles.is_empty():
		roles = Formations.roles(f)
		_roles[f] = roles
	var pool: Array = []
	var base := PackedFloat32Array()   # niveau du jour, sans le malus de poste
	var spare: Array = []
	for p: PlayerData in t.players:
		if p.injured_matches <= 0 and p.suspended_matches <= 0:
			pool.append(p)
			base.append(Link.rating(p) - (1.0 - p.fitness) * 22.0 + (p.morale - 0.6) * 4.0)
		else:
			spare.append(p)
	# Pas assez d'hommes valides : on rappelle les blessés et suspendus.
	while pool.size() < 11 and not spare.is_empty():
		pool.append(spare.pop_back())
		base.append(Link.rating(pool[-1]) - 30.0)
	var taken := PackedByteArray()
	taken.resize(pool.size())
	var starters: Array = []
	for role: int in roles:
		var best := -1
		var best_v := -1e9
		for i in base.size():
			# Le malus ne peut que baisser la note : inutile de le calculer pour un joueur déjà battu.
			if taken[i] == 0 and base[i] > best_v:
				var v := base[i] - penalty(pool[i], role)
				if v > best_v:
					best_v = v
					best = i
		if best < 0:
			break
		starters.append(pool[best])
		taken[best] = 1
	var rest: Array = []
	for i in pool.size():
		if taken[i] == 0:
			rest.append(pool[i])
	return {"starters": starters, "bench": _bench(rest)}


static func _bench(pool: Array) -> Array:
	# Clé entière (note du jour puis identifiant) : tri natif, bien plus rapide qu'un comparateur.
	var keys := PackedInt64Array()
	var by_id := {}
	for p: PlayerData in pool:
		by_id[p.id] = p
		keys.append(int((Link.rating(p) - (1.0 - p.fitness) * 22.0 + 100.0) * 100.0) * 10_000_000 + (9_999_999 - p.id))
	keys.sort()
	var bench: Array = []
	var keeper_in := false
	for k in range(keys.size() - 1, -1, -1):
		var p: PlayerData = by_id[9_999_999 - keys[k] % 10_000_000]
		if p.pos == MT.Pos.GK:
			if not keeper_in:
				keeper_in = true
				bench.push_front(p)
		elif bench.size() < (9 if keeper_in else 8):
			bench.append(p)
	return bench


static func write(t: TeamData, sel: Dictionary) -> void:
	t.lineup.assign(sel.starters.map(func(p: PlayerData) -> int: return p.id))
	t.bench.assign(sel.bench.map(func(p: PlayerData) -> int: return p.id))


## Garde les choix de l'entraîneur et ne remplace que les absents. Rend la sélection.
static func keep_lineup(t: TeamData) -> Dictionary:
	var by_id := {}
	for p: PlayerData in t.players:
		by_id[p.id] = p
	if t.lineup.size() != 11:
		var fresh := pick(t)
		write(t, fresh)
		return fresh
	var used := {}
	var starters: Array = []
	for pid: int in t.lineup:
		var p: PlayerData = by_id.get(pid)
		if p != null and available(p) and not used.has(pid):
			starters.append(p)
			used[pid] = true
		else:
			starters.append(null)
	var bench: Array = []
	for pid: int in t.bench:
		var p: PlayerData = by_id.get(pid)
		if p != null and available(p) and not used.has(pid):
			bench.append(p)
			used[pid] = true
	var roles := Formations.roles(t.formation)
	for i in 11:
		if starters[i] != null:
			continue
		var best: PlayerData = null
		var best_v := -1e9
		for p: PlayerData in t.players:
			if starters.has(p):
				continue
			var v := effective(p, roles[i]) - (0.0 if available(p) else 200.0)
			if v > best_v:
				best_v = v
				best = p
		starters[i] = best
		bench.erase(best)
		used[best.id] = true
	var rest: Array = t.players.filter(func(p: PlayerData) -> bool:
		return available(p) and not starters.has(p) and not bench.has(p))
	for p: PlayerData in _bench(rest):
		if bench.size() >= 9:
			break
		bench.append(p)
	var sel := {"starters": starters, "bench": bench}
	write(t, sel)
	return sel

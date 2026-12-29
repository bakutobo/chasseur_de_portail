extends "mode.gd"
## Tournoi des nations : 24 sélections, six poules de quatre, puis les deux premiers
## et les quatre meilleurs troisièmes en huitièmes de finale.


static func create(user_nation_id: int, seed_value := 0, year := 2028) -> RefCounted:
	Link.fresh()
	var m := (load("res://competitions/tournament_mode.gd") as GDScript).new() as RefCounted
	m._setup(user_nation_id, seed_value, year)
	return m


func _setup(user_nation_id: int, seed_value: int, year: int) -> void:
	_begin("tournament", user_nation_id, seed_value, Cal.day_of(year, 6, 9))
	state.year = year
	var list: Array = []
	for t: TeamData in Link.nations():
		list.append([Link.db().team_rating(t).overall, t.id])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var ids: Array = list.slice(0, 24).map(func(e: Array) -> int: return e[1])
	if not ids.has(user_nation_id):
		ids[23] = user_nation_id
	# Quatre chapeaux de six : un de chaque par poule.
	var groups: Array = [[], [], [], [], [], []]
	for pot in 4:
		var drawn := Cal.shuffled(ids.slice(pot * 6, pot * 6 + 6), rng)
		for g in 6:
			groups[g].append(drawn[g])
	var first: int = state.day + 1
	state.comps.append(Comps.make_groups("nations", "Tournoi des Nations", groups,
		[first, first + 5, first + 10], [first + 15, first + 19, first + 23, first + 28], false, 4, rng, true))
	if user_team():
		_remember_lineup(user_team())


func tournament() -> Dictionary:
	return state.comps[0]


func champion() -> int:
	return state.comps[0].champion


func still_in() -> bool:
	var c := tournament()
	return c.phase == "groups" or (c.phase == "ko" and c.alive.has(state.user_team))


static func group_name(index: int) -> String:
	return "Groupe " + "ABCDEFGH"[index]

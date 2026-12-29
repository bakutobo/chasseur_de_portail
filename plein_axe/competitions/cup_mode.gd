extends "mode.gd"
## Coupe à élimination directe entre les équipes choisies.


static func create(team_ids: Array, user_team_id: int, cup_name := "Coupe de l'Axe", seed_value := 0, year := 2027) -> RefCounted:
	Link.fresh()
	var m := (load("res://competitions/cup_mode.gd") as GDScript).new() as RefCounted
	m._setup(team_ids, user_team_id, cup_name, seed_value, year)
	return m


func _setup(team_ids: Array, user_team_id: int, cup_name: String, seed_value: int, year: int) -> void:
	_begin("cup", user_team_id, seed_value, Cal.next_weekday(Cal.day_of(year, 9, 1), 6))
	state.year = year
	var days: Array = []
	for i in Comps.ko_rounds_needed(team_ids.size()):
		days.append(state.day + i * 14)
	state.comps.append(Comps.make_cup("cup", cup_name, team_ids, days, rng))
	if user_team():
		_remember_lineup(user_team())


func cup() -> Dictionary:
	return state.comps[0]


func champion() -> int:
	return state.comps[0].champion


## Vrai si votre équipe est encore en course.
func still_in() -> bool:
	return cup().phase != "done" and cup().alive.has(state.user_team)

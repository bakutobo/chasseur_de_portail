extends "mode.gd"
## Saison de championnat : un championnat en aller-retour.


static func create(league_id: String, team_id: int, seed_value := 0, year := 2027) -> RefCounted:
	Link.fresh()
	var m := (load("res://competitions/season_mode.gd") as GDScript).new() as RefCounted
	m._setup(league_id, team_id, seed_value, year)
	return m


func _setup(league_id: String, team_id: int, seed_value: int, year: int) -> void:
	_begin("season", team_id, seed_value, Cal.season_start(year))
	state.year = year
	state.league_id = league_id
	for l: Dictionary in Link.leagues():
		if l.id == league_id:
			var dates := Cal.season_dates(year, 2 * (l.team_ids.size() - 1))
			state.comps.append(Comps.make_league("league:" + league_id, l.name, l.team_ids, dates.league, rng))
	if user_team():
		_remember_lineup(user_team())


func league() -> Dictionary:
	return state.comps[0]


func champion() -> int:
	return state.comps[0].champion

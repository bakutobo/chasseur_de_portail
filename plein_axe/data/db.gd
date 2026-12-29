extends Node
## Base de données du jeu (autoload Db). Voir data/README.md.

const Generator := preload("res://data/generator.gd")
const Ratings := preload("res://data/ratings.gd")
const Lineup := preload("res://data/lineup.gd")
const Kits := preload("res://data/kits.gd")

const POS_NAMES := ["G", "DD", "DC", "DG", "PD", "PG", "MDC", "MC", "MOC", "MD", "MG", "AD", "AG", "AT", "BU"]

var _clubs: Array[TeamData] = []
var _nations: Array[TeamData] = []
var _free: Array[PlayerData] = []
var _leagues: Array[Dictionary] = []
var _nation_names := {}
var _teams := {}       # id -> TeamData
var _players := {}     # id -> PlayerData
var _owner := {}       # id de joueur -> TeamData (cache, vérifié à chaque lecture)


func _init() -> void:
	reset()


func reset() -> void:
	var g := Generator.new()
	g.build()
	_clubs = g.clubs
	_nations = g.nations
	_free = g.free_agents
	_leagues = g.leagues
	_nation_names = g.nation_names
	_teams.clear()
	_players.clear()
	_owner.clear()
	for list in [_clubs, _nations]:
		for t: TeamData in list:
			_teams[t.id] = t
			for p in t.players:
				_players[p.id] = p
				_owner[p.id] = t
	for p in _free:
		_players[p.id] = p


func clubs() -> Array[TeamData]:
	return _clubs


func nations() -> Array[TeamData]:
	return _nations


func leagues() -> Array[Dictionary]:
	return _leagues


func team(id: int) -> TeamData:
	return _teams.get(id)


func player(id: int) -> PlayerData:
	var p: PlayerData = _players.get(id)
	if p == null:
		# Joueur ajouté après le chargement (centre de formation, recrutement).
		var t := team_of(id)
		if t != null:
			p = t.player_by_id(id)
		else:
			for f in _free:
				if f.id == id:
					p = f
		if p != null:
			_players[id] = p
	return p


## null pour un agent libre. Suit les transferts faits en cours de partie.
func team_of(player_id: int) -> TeamData:
	var t: TeamData = _owner.get(player_id)
	if t != null and t.player_by_id(player_id) != null:
		return t
	for other: TeamData in _teams.values():
		if other.player_by_id(player_id) != null:
			_owner[player_id] = other
			return other
	_owner.erase(player_id)
	return null


func overall(p: PlayerData, pos := -1) -> int:
	return Ratings.overall(p, pos)


func team_rating(t: TeamData) -> Dictionary:
	var roles := Formations.roles(t.formation)
	var eleven: Array = []
	for pid in t.lineup:
		eleven.append(t.player_by_id(pid))
	if eleven.size() != roles.size() or eleven.has(null):
		eleven = Lineup.starters(t)
	var sums := {"att": 0.0, "mid": 0.0, "def": 0.0, "overall": 0.0}
	var counts := {"att": 0, "mid": 0, "def": 0, "overall": 0}
	for i in eleven.size():
		if eleven[i] == null:
			continue
		var r := roles[i]
		var line := "mid"
		if r in [MT.Pos.ST, MT.Pos.CF, MT.Pos.RW, MT.Pos.LW]:
			line = "att"
		elif r in [MT.Pos.GK, MT.Pos.RB, MT.Pos.CB, MT.Pos.LB]:
			line = "def"
		var o := Ratings.overall(eleven[i], r)
		for key in [line, "overall"]:
			sums[key] += o
			counts[key] += 1
	var out := {}
	for key in sums:
		out[key] = roundi(sums[key] / maxi(counts[key], 1))
	return out


func auto_lineup(t: TeamData) -> void:
	Lineup.apply(t)


func pos_name(pos: int) -> String:
	return POS_NAMES[pos] if pos >= 0 and pos < POS_NAMES.size() else "?"


func nation_name(code: String) -> String:
	return _nation_names.get(code, code)


func free_agents() -> Array[PlayerData]:
	return _free


func kits_for(home: TeamData, away: TeamData) -> Array[String]:
	return Kits.kits_for(home, away)


func rival_of(team_id: int) -> TeamData:
	var t := team(team_id)
	return team(t.rival_id) if t != null and t.rival_id >= 0 else null

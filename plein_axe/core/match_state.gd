class_name MatchState
extends RefCounted
## Etat complet du match. Aucune dependance aux noeuds 3D : la simulation tourne aussi sans ecran.

const DT := 1.0 / 60.0

var config: MatchConfig
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var tick: int = 0
var phase: MT.Phase = MT.Phase.PRE_MATCH
var period: MT.Period = MT.Period.FIRST
var clock: float = 0.0               ## secondes de match affichees (0..5400 et plus)
var added_time: int = 0              ## minutes de temps additionnel annoncees
var phase_time: float = 0.0          ## secondes reelles dans la phase actuelle
var players: Array[PlayerState] = []
var teams: Array[TeamState] = []
var ball: BallState = BallState.new()
## Coup de pied arrete en cours : { team, taker, pos: Vector3, ready: bool, indirect: bool }
var restart: Dictionary = {}
var shootout_turn: int = 0
var events: Array[Dictionary] = []   ## evenements de CE pas : { type, tick, clock, team, player, pos, data }
var log: Array[Dictionary] = []      ## evenements marquants de tout le match (buts, cartons...)


func emit(type: MT.Ev, team := -1, player := -1, pos := Vector3.ZERO, data := {}) -> void:
	events.append({"type": type, "tick": tick, "clock": clock, "team": team, "player": player,
		"pos": pos, "data": data})


func minute() -> int:
	return int(clock / 60.0) + 1


func opponents(team: int) -> int:
	return 1 - team


## Identifiants des joueurs d'une equipe : 0..10 ou 11..21.
func team_ids(team: int) -> Array:
	return range(team * 11, team * 11 + 11)


func owner_team() -> int:
	return players[ball.owner].team if ball.owner >= 0 else -1


func keeper_id(team: int) -> int:
	for i in team_ids(team):
		if players[i].on_pitch and players[i].is_keeper():
			return i
	return -1

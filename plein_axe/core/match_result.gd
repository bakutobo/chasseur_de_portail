class_name MatchResult
extends Resource
## Resultat rendu a la competition ou au menu.

@export var home_id: int = 0
@export var away_id: int = 0
@export var score: Array[int] = [0, 0]
@export var shootout_score: Array[int] = [-1, -1]   ## -1 = pas de tirs au but
@export var after_extra: bool = false
## Chaque but : { team, player_id, assist_id, minute, own_goal, penalty }
@export var goals: Array[Dictionary] = []
## Chaque carton : { team, player_id, minute, red }
@export var cards: Array[Dictionary] = []
@export var injuries: Array[Dictionary] = []         ## { team, player_id, matches }
@export var stats: Array[Dictionary] = [{}, {}]      ## cles de TeamState.stats
@export var ratings: Dictionary = {}                 ## player_id -> note
@export var fitness: Dictionary = {}                 ## player_id -> fraicheur 0..1 a la fin
@export var context: Dictionary = {}
@export var abandoned: bool = false


## 0, 1 ou -1 si match nul.
func winner() -> int:
	if score[0] != score[1]:
		return 0 if score[0] > score[1] else 1
	if shootout_score[0] >= 0 and shootout_score[0] != shootout_score[1]:
		return 0 if shootout_score[0] > shootout_score[1] else 1
	return -1

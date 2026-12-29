class_name TeamState
extends RefCounted
## Etat d'une equipe pendant le match.

var index: int = 0
var data: TeamData
var attack_dir: float = 1.0          ## +1 : attaque vers x = +52.5 ; change a la mi-temps
var formation: String = "4-3-3"
var mentality: MT.Mentality = MT.Mentality.BALANCED
var score: int = 0
var shootout: Array[int] = []        ## 1 = marque, 0 = manque
var bench: Array[PlayerData] = []
var subs_left: int = 5
var sub_queue: Array[Dictionary] = [] ## { out: id joueur sur le terrain, in: PlayerData }
var kit: Dictionary = {}
var ai: Dictionary = {}
## possession (secondes), shots, on_target, passes, passes_ok, tackles, fouls, corners, offsides,
## saves, yellow, red, xg
var stats: Dictionary = {"possession": 0.0, "shots": 0, "on_target": 0, "passes": 0, "passes_ok": 0,
	"tackles": 0, "fouls": 0, "corners": 0, "offsides": 0, "saves": 0, "yellow": 0, "red": 0, "xg": 0.0}

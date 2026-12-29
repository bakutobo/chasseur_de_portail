class_name TeamData
extends Resource
## Club ou selection (fictifs).

@export var id: int = 0
@export var rival_id: int = -1
@export var name: String = ""
@export var short_name: String = ""         ## 3 lettres
@export var city: String = ""
@export var league_id: String = ""
@export var is_national: bool = false
@export var stadium_id: String = "arena"    ## voir stadium/README.md
@export var stadium_name: String = ""
@export var reputation: int = 60            ## 1..99
@export var budget: int = 20_000_000
## Un maillot : { pattern: String, c1: Color, c2: Color, shorts: Color, socks: Color, number: Color }
## pattern : plain, stripes, hoops, halves, sash, pinstripes, checks, center_band, gradient, sleeves
@export var kit_home: Dictionary = {}
@export var kit_away: Dictionary = {}
@export var kit_keeper: Dictionary = {}
## Ecusson dessine par le jeu : { shape: String, c1: Color, c2: Color, c3: Color, symbol: String }
@export var crest: Dictionary = {}
@export var players: Array[PlayerData] = []
@export var formation: String = "4-3-3"     ## cle de Formations.LIST
@export var lineup: Array[int] = []         ## 11 ids de joueurs, dans l'ordre des places de la formation
@export var bench: Array[int] = []          ## ids des remplacants (9 au plus)
## 0..1 : line_height, width, pressing, tempo, directness, risk ; mentality: MT.Mentality
@export var tactics: Dictionary = {}
## Tireurs : ids de joueurs, -1 = automatique. Cles : penalty, free_kick, corner_left, corner_right, captain
@export var takers: Dictionary = {}


func player_by_id(pid: int) -> PlayerData:
	for p in players:
		if p.id == pid:
			return p
	return null


func tactic(key: String, fallback := 0.5) -> float:
	return float(tactics.get(key, fallback))

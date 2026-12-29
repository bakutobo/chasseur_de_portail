class_name PlayerData
extends Resource
## Fiche d'un footballeur (fictif). Notes de 1 a 99.

@export var id: int = 0
@export var source_id: int = -1            ## selection : id du joueur de club d origine
@export var first_name: String = ""
@export var last_name: String = ""
@export var number: int = 0
@export var age: int = 24
@export var archetype: String = ""          ## style de jeu, voir data/README.md
@export var nation: String = ""            ## code de nation fictive ou libre, voir Db
@export var pos: MT.Pos = MT.Pos.CM         ## poste prefere
@export var alt_pos: Array[int] = []        ## autres postes (MT.Pos)
@export var left_footed: bool = false
@export var weak_foot: int = 3              ## 1 a 5
@export var skill_stars: int = 3            ## 1 a 5
@export var height_cm: int = 180
@export var weight_kg: int = 75
## Cles : pace, accel, stamina, strength, jump, agility, short_pass, long_pass, vision, crossing,
## finishing, shot_power, long_shots, curve, dribbling, control, heading, composure,
## marking, interceptions, tackling, sliding, aggression, reactions, positioning,
## gk_diving, gk_reflexes, gk_handling, gk_kicking, gk_positioning
@export var attrs: Dictionary = {}
## Cles : skin (0-5), hair (0-11), hair_color (0-7), beard (0-4), face (0-7), boots (Color),
## build (0-2), sleeves_long (bool)
@export var look: Dictionary = {}
@export var potential: int = 70
@export var value: int = 1_000_000          ## en couronnes, monnaie du jeu
@export var wage: int = 5_000               ## par semaine
@export var contract_years: int = 3
## Etat de saison
@export var fitness: float = 1.0            ## 0..1, fraicheur avant match
@export var morale: float = 0.6             ## 0..1
@export var injured_matches: int = 0
@export var suspended_matches: int = 0
@export var season_stats: Dictionary = {}   ## apps, goals, assists, yellow, red, rating_sum


func attr(key: String) -> float:
	return float(attrs.get(key, 50))


## Note 0..1 pratique pour les formules.
func n(key: String) -> float:
	return clampf(float(attrs.get(key, 50)) / 99.0, 0.0, 1.0)


func full_name() -> String:
	return (first_name + " " + last_name).strip_edges()


func is_keeper() -> bool:
	return pos == MT.Pos.GK

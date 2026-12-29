class_name MatchConfig
extends Resource
## Tout ce qu'il faut pour lancer un match.

@export var home: TeamData
@export var away: TeamData
@export var home_kit: String = "kit_home"  ## propriete de TeamData, choisie par Db.kits_for
@export var away_kit: String = "kit_away"
@export var stadium_id: String = "arena"
@export var time_of_day: MT.TimeOfDay = MT.TimeOfDay.DAY
@export var weather: MT.Weather = MT.Weather.CLEAR
@export var half_minutes: float = 4.0       ## minutes reelles par mi-temps
@export var difficulty: MT.Difficulty = MT.Difficulty.PRO
@export var mode: MT.Mode = MT.Mode.MATCH
## Equipe jouee par chaque manette : index = numero de joueur humain, valeur = 0 ou 1.
@export var human_teams: Array[int] = [0]
@export var extra_time: bool = false        ## prolongation si egalite
@export var shootout: bool = false          ## tirs au but si egalite
@export var offsides: bool = true
@export var fouls: bool = true
@export var injuries: bool = true
@export var seed: int = 0                   ## 0 = aleatoire
@export var competition: String = ""        ## titre affiche
@export var context: Dictionary = {}        ## libre : la competition y retrouve son match

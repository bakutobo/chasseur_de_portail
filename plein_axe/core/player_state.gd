class_name PlayerState
extends RefCounted
## Etat d'un joueur sur le terrain. id = 0..10 equipe 0, 11..21 equipe 1. slot = place dans la formation.

var id: int = 0
var team: int = 0
var slot: int = 0
var role: MT.Pos = MT.Pos.CM
var data: PlayerData

var pos: Vector3 = Vector3.ZERO      ## pieds ; y > 0 pendant un saut
var vel: Vector3 = Vector3.ZERO
var facing: float = 0.0              ## angle dans le plan : direction = (cos, 0, sin)
var stamina: float = 1.0             ## 0..1
var on_pitch: bool = true            ## faux apres une expulsion
var yellow: int = 0
var red: bool = false
var injured: bool = false

var move: MT.Move = MT.Move.IDLE_RUN
var move_time: float = 0.0           ## temps ecoule dans le geste
var move_len: float = 0.0            ## duree totale du geste
var move_contact: float = 0.0        ## instant du contact avec le ballon
var move_dir: Vector3 = Vector3.ZERO ## direction du geste (frappe, plongeon, tacle), y = hauteur visee
var move_left: bool = false          ## pied ou cote gauche
var skill: MT.Skill = MT.Skill.STEP_OVER
var variant: int = 0                 ## variante d'animation (celebration, chute...)
var locked: float = 0.0              ## temps restant sans controle possible

var cmd: PlayerCommand = PlayerCommand.new()
var controller: int = -1             ## numero de manette humaine, -1 = IA
var home_pos: Vector3 = Vector3.ZERO ## place tactique voulue (IA)
var ai: Dictionary = {}              ## memoire privee de l'IA
var ctl: Dictionary = {}             ## memoire privee du moteur (sim/)
var rating: float = 6.0
var stats: Dictionary = {}           ## goals, assists, shots, passes, passes_ok, tackles, saves, distance


func facing_vec() -> Vector3:
	return Vector3(cos(facing), 0.0, sin(facing))


func is_keeper() -> bool:
	return role == MT.Pos.GK


## Vrai si le joueur peut accepter un nouvel ordre.
func is_free() -> bool:
	return on_pitch and locked <= 0.0

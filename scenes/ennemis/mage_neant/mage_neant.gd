extends Creature
class_name MageNeant
## MageNeant : il reste à distance et tire une boule de néant.
##
## Deux différences avec une créature de base :
##   - `_vitesse_de_poursuite` : il veut rester entre 6 et 9 mètres de sa cible.
##     Trop près, il recule ; trop loin, il avance ; entre les deux, il attend.
##   - `_frapper` : au lieu de toucher une zone, il lance une `BouleNeant` qui
##     vole tout droit. Le héros peut la renvoyer avec un contre.
##
## Il continue de viser pendant son avertissement (`vise_pendant_preparation`
## est coché dans sa scène) : passer dans son dos ne suffit pas, il faut
## esquiver la boule, se cacher derrière un obstacle, ou la renvoyer.

const SCENE_BOULE: PackedScene = preload("res://scenes/ennemis/mage_neant/boule_neant.tscn")

## Il veut rester à cette distance de sa cible (cahier des charges : 6 à 9).
const DISTANCE_MIN: float = 6.0
const DISTANCE_MAX: float = 9.0
## La boule part de ses mains : à cette hauteur, un peu devant lui.
const HAUTEUR_TIR: float = 1.25
const AVANCE_TIR: float = 0.7
## Coincé contre un mur, il arrête de reculer pendant ce temps (en secondes).
const DUREE_ACCULE: float = 1.5

var _temps_accule: float = 0.0


func _vitesse_de_poursuite(vers_cible: Vector3, distance: float) -> Vector3:
	_temps_accule -= get_physics_process_delta_time()
	if distance < DISTANCE_MIN:
		# Trop près : il recule. S'il bute contre un mur, il reste sur place et
		# se bat, au lieu de glisser le long du mur.
		if is_on_wall() and _temps_accule <= 0.0 and velocity.length() < vitesse * 0.5:
			_temps_accule = DUREE_ACCULE
		if _temps_accule > 0.0:
			return Vector3.ZERO
		return -vers_cible.normalized() * vitesse
	if distance > DISTANCE_MAX:
		return _direction_vers(cible.global_position) * vitesse
	return Vector3.ZERO


func _frapper() -> void:
	var boule: BouleNeant = SCENE_BOULE.instantiate()
	# La boule est accrochée à la zone, pas au mage : si le mage meurt, elle continue.
	get_parent().add_child(boule, true)
	boule.global_position = global_position + Vector3.UP * HAUTEUR_TIR + direction_regard() * AVANCE_TIR
	boule.lancer(direction_regard(), degats, recul_du_coup, self)

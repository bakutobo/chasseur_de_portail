extends Area3D
class_name OndeLame
## OndeLame : le croissant lumineux que lance le coup final du katana.
##
## Il file droit devant, traverse tout, et annonce chaque créature qu'il
## croise avec le signal `cible_touchee`. Il ne calcule aucun dégât : c'est
## celui qui l'a lancé qui écoute le signal et décide (voir ARCHITECTURE.md,
## « on signale vers le haut »).
##
## L'onde est sur la couche `coups_heros` et regarde la couche `ennemis` :
## elle ne peut donc toucher ni le héros, ni un mur.

## Annoncé une seule fois par créature croisée.
signal cible_touchee(cible: Node3D)

## Chiffres de la V33 : 24 unités par seconde pendant 0,55 seconde.
const VITESSE: float = 24.0
const DUREE_DE_VIE: float = 0.55
const RAYON: float = 1.7
## Forme du croissant (mêmes réglages qu'un cône de `TraceCoup`).
const OUVERTURE_CROISSANT: float = 0.35
const DEBUT_CROISSANT: float = 0.7

var _direction: Vector3 = Vector3.FORWARD
var _temps_restant: float = DUREE_DE_VIE

@onready var _croissant: MeshInstance3D = $Croissant


func _physics_process(delta: float) -> void:
	global_position += _direction * VITESSE * delta
	_temps_restant -= delta
	if _temps_restant <= 0.0:
		queue_free()


## Lance l'onde vers `direction`. À appeler une fois l'onde posée au départ.
func lancer(direction: Vector3, couleur: Color) -> void:
	_direction = direction
	look_at(global_position + direction, Vector3.UP)
	_croissant.mesh = TraceCoup.creer_arc(RAYON, OUVERTURE_CROISSANT, DEBUT_CROISSANT)
	_croissant.material_override = TraceCoup.creer_matiere(couleur)


func _on_body_entered(corps: Node3D) -> void:
	cible_touchee.emit(corps)

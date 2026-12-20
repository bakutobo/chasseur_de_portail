extends Node
class_name Regard
## Regard : un personnage tourne vraiment la tête vers ce qu'il regarde.
##
## Godot sait le faire tout seul avec un `LookAtModifier3D` : posé sur l'os de
## la tête, il la tourne vers une cible, sans dépasser des angles naturels
## (on ne se tord pas le cou à l'envers) et en douceur. Ce nœud décide QUAND
## regarder : si la cible est assez près et devant le personnage, la tête la
## suit ; sinon elle revient doucement à sa place (le geste reprend la main).

## On ne tourne pas la tête de plus de ça, de chaque côté (degrés).
const ANGLE_MAX: float = 65.0
## Le temps pour tourner la tête vers la cible, ou pour la ramener (secondes).
const DUREE: float = 0.35
const VITESSE_DE_L_INFLUENCE: float = 3.0

## Ce qu'on regarde (le héros...), et à quelle distance au plus.
var cible: Node3D = null
var portee: float = 3.5
## La hauteur de ce qu'on regarde au-dessus de `cible` (ses yeux).
var hauteur_de_la_cible: float = 1.6

var _personnage: Node3D = null
var _tete: LookAtModifier3D = null
var _point: Marker3D = null


## Fait regarder `cible` au personnage dont `squelette` porte la tête.
static func installer(personnage: Node3D, squelette: Skeleton3D, cible_a_regarder: Node3D, distance: float) -> Regard:
	var os_de_la_tete: String = "Head" if squelette.find_bone("Head") >= 0 else "DEF-head"
	if squelette.find_bone(os_de_la_tete) < 0:
		return null
	var regard: Regard = Regard.new()
	regard.name = "Regard"
	regard._personnage = personnage
	regard.cible = cible_a_regarder
	regard.portee = distance
	regard._point = Marker3D.new()
	regard._point.top_level = true
	regard.add_child(regard._point)
	regard._tete = LookAtModifier3D.new()
	regard._tete.name = "TeteQuiRegarde"
	regard._tete.bone_name = os_de_la_tete
	regard._tete.forward_axis = SkeletonModifier3D.BONE_AXIS_PLUS_Z
	regard._tete.use_angle_limitation = true
	regard._tete.symmetry_limitation = true
	regard._tete.primary_limit_angle = deg_to_rad(ANGLE_MAX * 2.0)
	regard._tete.secondary_limit_angle = deg_to_rad(25.0)
	regard._tete.duration = DUREE
	regard._tete.influence = 0.0
	squelette.add_child(regard._tete)
	personnage.add_child(regard)
	regard._tete.target_node = regard._tete.get_path_to(regard._point)
	return regard


## Retire le regard (la tête reprend son geste tout de suite).
func retirer() -> void:
	if is_instance_valid(_tete):
		_tete.queue_free()
	queue_free()


func _process(delta: float) -> void:
	var voulu: float = 0.0
	if cible == null:
		cible = get_tree().get_first_node_in_group(&"heros") as Node3D
	if is_instance_valid(cible):
		_point.global_position = cible.global_position + Vector3.UP * hauteur_de_la_cible
		var vers: Vector3 = cible.global_position - _personnage.global_position
		vers.y = 0.0
		var devant: Vector3 = -_personnage.global_basis.z
		devant.y = 0.0
		if vers.length() < portee and vers.length() > 0.01 \
				and rad_to_deg(devant.normalized().angle_to(vers.normalized())) < ANGLE_MAX + 30.0:
			voulu = 1.0
	_tete.influence = move_toward(_tete.influence, voulu, VITESSE_DE_L_INFLUENCE * delta)

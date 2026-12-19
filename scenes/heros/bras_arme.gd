extends SkeletonModifier3D
class_name BrasArme
## BrasArme : garde le bras qui tient l'épée à l'écart du corps.
##
## Les gestes de marche et de course ont été animés pour un personnage aux
## mains vides : les bras se balancent près du corps. Avec une épée dans la
## main, la lame traverserait le héros à chaque foulée.
##
## Ce nœud corrige ça : après le geste de course, il replace les os du bras
## droit comme dans la garde à l'épée (lame basse, pointée vers l'avant).
## Les jambes, le dos et le bras gauche continuent de courir normalement.
##
## `influence` (une propriété de tous les SkeletonModifier3D) règle la force
## de la correction : 0 = aucune, 1 = totale. `animation_heros.gd` la monte
## quand le héros se déplace épée en main, et la baisse pendant les coups.

# Pour chaque os du bras : la rotation à lui donner.
var _pose: Dictionary = {}


## Recopie la pose du bras depuis la première image d'un geste (la garde).
func apprendre_la_pose(geste: Animation, os_du_bras: Array[StringName]) -> void:
	var squelette: Skeleton3D = get_skeleton()
	for nom: StringName in os_du_bras:
		var piste: int = geste.find_track(NodePath("%GeneralSkeleton:" + nom), Animation.TYPE_ROTATION_3D)
		var numero_os: int = squelette.find_bone(nom)
		if piste >= 0 and numero_os >= 0:
			_pose[numero_os] = geste.track_get_key_value(piste, 0)


# Godot appelle cette fonction à chaque image, juste après le geste en cours.
func _process_modification() -> void:
	var squelette: Skeleton3D = get_skeleton()
	for numero_os: int in _pose:
		squelette.set_bone_pose_rotation(numero_os, _pose[numero_os])

extends SkeletonModifier3D
class_name TenueDeLame
## TenueDeLame : tourne la main droite pour que la lame pointe où on veut.
##
## Les gestes du pack ne savent pas que le héros tient une épée. Dans certains
## (debout au repos, par exemple), la lame finirait dans la jambe ou le ventre.
## Ce nœud passe après le geste et tourne seulement la main.
##
## Il a deux façons de travailler :
##   - `direction` : la lame pointe dans cette direction (repère du squelette :
##     X = la gauche du héros, Y = le haut, Z = devant lui) ;
##   - `orientation_complete` : la main prend exactement cette orientation
##     (sert quand la main doit s'aligner sur le fourreau).
##
## `influence` (0 à 1) règle la force de la correction, comme pour `BrasArme`.

var os_de_la_main: int = -1
## Dans quelle direction part la lame, vue depuis la main.
var lame_dans_la_main: Vector3 = Vector3.RIGHT
var direction: Vector3 = Vector3.FORWARD
var utilise_l_orientation_complete: bool = false
var orientation_complete: Basis = Basis.IDENTITY


func _process_modification() -> void:
	var squelette: Skeleton3D = get_skeleton()
	var pose: Transform3D = squelette.get_bone_global_pose(os_de_la_main)
	if utilise_l_orientation_complete:
		pose.basis = orientation_complete
	else:
		var lame: Vector3 = (pose.basis * lame_dans_la_main).normalized()
		pose.basis = Basis(Quaternion(lame, direction.normalized())) * pose.basis
	squelette.set_bone_global_pose(os_de_la_main, pose)

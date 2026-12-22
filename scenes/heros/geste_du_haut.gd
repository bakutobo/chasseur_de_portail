extends SkeletonModifier3D
class_name GesteDuHaut
## GesteDuHaut : joue un geste sur une partie du corps seulement.
##
## Sert à boire une potion en marchant : les jambes gardent leur geste (repos,
## marche), et ce nœud donne au dos, à la tête et au bras gauche la pose du
## geste « Potion ».
##
## `influence` règle la force du geste (0 = aucune, 1 = totale), et `temps` dit
## où on en est dans le geste, en secondes. `animation_heros.gd` change les deux.

var temps: float = 0.0

var _geste: Animation = null
# Pour chaque os : la piste du geste qui le fait tourner.
var _pistes: Dictionary = {}


## Choisit le geste. Les os dont le nom commence par un des mots de `debuts`
## le suivent, sauf ceux de `sauf`.
func apprendre(geste: Animation, debuts: Array[String], sauf: Array[String]) -> void:
	_geste = geste
	_pistes.clear()
	var squelette: Skeleton3D = get_skeleton()
	for os: int in squelette.get_bone_count():
		var nom: String = squelette.get_bone_name(os)
		if sauf.has(nom) or not debuts.any(func(debut: String) -> bool: return nom.begins_with(debut)):
			continue
		var piste: int = geste.find_track(NodePath("%GeneralSkeleton:" + nom), Animation.TYPE_ROTATION_3D)
		if piste >= 0:
			_pistes[os] = piste


# Godot appelle cette fonction à chaque image, juste après le geste en cours.
func _process_modification() -> void:
	if _geste == null:
		return
	var squelette: Skeleton3D = get_skeleton()
	for os: int in _pistes:
		squelette.set_bone_pose_rotation(os, _geste.rotation_track_interpolate(_pistes[os], temps))

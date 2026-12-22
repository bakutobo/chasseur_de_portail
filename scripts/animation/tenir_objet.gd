class_name TenirObjet
extends SkeletonModifier3D
## Garde le bras qui porte un objet (fourche, bâton, panier...) dans la pose « tenir »
## rangée dans le .glb du villageois, pendant que le reste du corps joue ses animations.
## À poser comme enfant du Skeleton3D. `influence` à 0 rend le bras libre (cacher alors « Objet »).

var _os := PackedInt32Array()
var _pose: Array[Quaternion] = []


func _ready() -> void:
	var sq := get_skeleton()
	if sq == null:
		return
	var racine: Node = sq.owner if sq.owner else sq.get_parent()
	for lecteur: AnimationPlayer in racine.find_children("*", "AnimationPlayer", true, false):
		if not lecteur.has_animation("tenir"):
			continue
		var anim := lecteur.get_animation("tenir")
		# L'import de Godot ajoute à l'animation les jambes et l'autre bras au repos : on ne garde
		# que les bras dont la main est posée.
		var cotes := PackedStringArray()
		for i in anim.get_track_count():
			var nom_piste := String(anim.track_get_path(i).get_concatenated_subnames())
			if nom_piste == "LeftHand" or nom_piste == "RightHand":
				cotes.append(nom_piste.trim_suffix("Hand"))
		for i in anim.get_track_count():
			if anim.track_get_type(i) != Animation.TYPE_ROTATION_3D:
				continue
			var nom_os := String(anim.track_get_path(i).get_concatenated_subnames())
			var os_ := sq.find_bone(nom_os)
			if os_ >= 0 and _dans_le_bras(nom_os, cotes):
				_os.append(os_)
				_pose.append(anim.rotation_track_interpolate(i, 0.0))
		return


func _dans_le_bras(nom_os: String, cotes: PackedStringArray) -> bool:
	for cote in cotes:
		if nom_os.begins_with(cote) and not (nom_os.contains("Leg") or nom_os.contains("Foot") or nom_os.contains("Toe")):
			return true
	return false


func _process_modification_with_delta(_delta: float) -> void:
	var sq := get_skeleton()
	for i in _os.size():
		sq.set_bone_pose_rotation(_os[i], _pose[i])

extends MeshInstance3D
class_name SolEmbrase
## SolEmbrase : le sol brûlé par un feu. De la suie, et des veines de braise
## qui refroidissent. Avec `duree_du_front`, un front de feu court d'abord du
## centre jusqu'au bord.
##
##     SolEmbrase.poser(parent, position, rayon, duree)
##     SolEmbrase.poser(parent, position, rayon, duree, 0.5)   # avec le front

const SHADER: Shader = preload("res://scenes/effets/feu/sol_embrase.gdshader")
## La boîte dépasse sous le sol et au-dessus : elle peint aussi les pentes.
const HAUTEUR: float = 1.2
const FORCE_DU_FRONT: float = 1.0
const DUREE_DE_LA_SUIE: float = 1.5


static func poser(parent: Node, position_au_sol: Vector3, rayon: float, duree: float,
		duree_du_front: float = 0.0) -> SolEmbrase:
	var sol := SolEmbrase.new()
	var boite := BoxMesh.new()
	boite.size = Vector3.ONE
	sol.mesh = boite
	sol.scale = Vector3(rayon * 2.0, HAUTEUR, rayon * 2.0)
	sol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER
	matiere.render_priority = -2       # Sous les flammes et la fumée.
	matiere.set_shader_parameter(&"bruit", Feu.bruit())
	matiere.set_shader_parameter(&"rayon", rayon)
	sol.material_override = matiere
	parent.add_child(sol)
	sol.global_position = position_au_sol
	sol._vivre(matiere, duree, duree_du_front)
	return sol


func _vivre(matiere: ShaderMaterial, duree: float, duree_du_front: float) -> void:
	var regler: Callable = func(valeur: float, nom: StringName) -> void:
		matiere.set_shader_parameter(nom, valeur)
	if duree_du_front > 0.0:
		var course: Tween = create_tween().set_parallel()
		course.tween_method(regler.bind(&"front"), 0.12, 1.1, duree_du_front) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		course.tween_method(regler.bind(&"eclat"), FORCE_DU_FRONT, 0.0, duree_du_front) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	else:
		matiere.set_shader_parameter(&"front", 1.1)
	# Les braises refroidissent d'abord, la suie s'efface ensuite.
	var vie: Tween = create_tween()
	vie.tween_method(regler.bind(&"braise"), 1.0, 0.0, duree) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	vie.tween_method(regler.bind(&"suie"), 0.8, 0.0, DUREE_DE_LA_SUIE)
	vie.tween_callback(queue_free)

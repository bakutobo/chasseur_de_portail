extends MeshInstance3D
class_name SolGele
## SolGele : une plaque de givre au sol. Elle court du centre vers le bord,
## reste, puis fond par endroits.
##
##     SolGele.poser(parent, position, rayon, duree)
##     SolGele.poser(parent, position, rayon, duree, 0.4)   # le givre court 0,4 s

const SHADER: Shader = preload("res://scenes/effets/givre/sol_gele.gdshader")
## La boîte dépasse sous le sol et au-dessus : elle peint aussi les pentes.
const HAUTEUR: float = 1.2
const DUREE_DE_LA_FONTE: float = 1.6


static func poser(parent: Node, position_au_sol: Vector3, rayon: float, duree: float,
		duree_du_front: float = 0.15) -> SolGele:
	var sol := SolGele.new()
	var boite := BoxMesh.new()
	boite.size = Vector3.ONE
	sol.mesh = boite
	sol.scale = Vector3(rayon * 2.0, HAUTEUR, rayon * 2.0)
	sol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER
	matiere.render_priority = -2       # Sous la brume et les cristaux.
	matiere.set_shader_parameter(&"dessin", Givre.DESSIN)
	matiere.set_shader_parameter(&"front", 0.0)
	sol.material_override = matiere
	parent.add_child(sol)
	sol.global_position = position_au_sol
	sol._vivre(matiere, duree, duree_du_front)
	return sol


func _vivre(matiere: ShaderMaterial, duree: float, duree_du_front: float) -> void:
	var regler: Callable = func(valeur: float, nom: StringName) -> void:
		matiere.set_shader_parameter(nom, valeur)
	var course: Tween = create_tween().set_parallel()
	course.tween_method(regler.bind(&"front"), 0.05, 1.25, duree_du_front) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	course.tween_method(regler.bind(&"eclat"), 1.0, 0.0, duree_du_front + 0.1)
	var vie: Tween = create_tween()
	vie.tween_interval(duree)
	vie.tween_method(regler.bind(&"force"), 1.0, 0.0, DUREE_DE_LA_FONTE)
	vie.tween_callback(queue_free)

extends MeshInstance3D
class_name TerreFendue
## TerreFendue : le sol crevé par les racines du Fruit de Ronce. Les fentes
## courent du centre vers le bord, restent, puis s'effacent.
##
##     TerreFendue.poser(parent, position, rayon, duree)
##     TerreFendue.poser(parent, position, rayon, duree, 0.5).boire()   # la sève y court

const SHADER: Shader = preload("res://scenes/effets/ronce_vivante/terre_fendue.gdshader")
const HUMUS: Texture2D = preload("res://assets/textures/vertombre/humus_albedo.jpg")
## La boîte dépasse sous le sol et au-dessus : elle peint aussi les pentes.
const HAUTEUR: float = 1.2
const DUREE_DE_LA_FIN: float = 1.4

var _matiere: ShaderMaterial = null


static func poser(parent: Node, position_au_sol: Vector3, rayon: float, duree: float,
		duree_du_front: float = 0.12) -> TerreFendue:
	var sol := TerreFendue.new()
	var boite := BoxMesh.new()
	boite.size = Vector3.ONE
	sol.mesh = boite
	sol.scale = Vector3(rayon * 2.0, HAUTEUR, rayon * 2.0)
	sol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sol._matiere = ShaderMaterial.new()
	sol._matiere.shader = SHADER
	sol._matiere.render_priority = -2       # Sous la poussière.
	sol._matiere.set_shader_parameter(&"humus", HUMUS)
	sol._matiere.set_shader_parameter(&"bruit", RonceVivante.BRUIT)
	sol._matiere.set_shader_parameter(&"cassures", Givre.DESSIN)
	sol._matiere.set_shader_parameter(&"rayon", rayon)
	sol._matiere.set_shader_parameter(&"graine", randf())
	sol.material_override = sol._matiere
	parent.add_child(sol)
	sol.global_position = position_au_sol
	sol._vivre(duree, duree_du_front)
	return sol


## La sève court dans les fentes pendant `duree` secondes.
func boire(duree: float) -> void:
	var seve: Tween = create_tween()
	seve.tween_method(_regler.bind(&"seve"), 0.0, 1.0, 0.3)
	seve.tween_interval(duree)
	seve.tween_method(_regler.bind(&"seve"), 1.0, 0.0, 0.5)


func _vivre(duree: float, duree_du_front: float) -> void:
	create_tween().tween_method(_regler.bind(&"front"), 0.1, 1.15, duree_du_front) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var vie: Tween = create_tween()
	vie.tween_interval(duree)
	vie.tween_method(_regler.bind(&"force"), 1.0, 0.0, DUREE_DE_LA_FIN)
	vie.tween_callback(queue_free)


func _regler(valeur: float, nom: StringName) -> void:
	_matiere.set_shader_parameter(nom, valeur)

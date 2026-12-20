extends MeshInstance3D
class_name OndeAuSol
## OndeAuSol : un anneau de lumière qui court sur le sol et s'éteint.
## Un portail qui surgit en lance une ; le Glas du Fruit d'Écho aussi.
##
##     OndeAuSol.lancer(parent, position, couleur, rayon, duree)

const SHADER: Shader = preload("res://scenes/effets/onde_au_sol/onde_au_sol.gdshader")
const HAUTEUR_AU_DESSUS_DU_SOL: float = 0.04


## Pose une onde dans `parent`, centrée sur `position` (au sol), qui grandit
## jusqu'à `rayon` mètres en `duree` secondes, puis disparaît.
static func lancer(parent: Node, position: Vector3, couleur: Color, rayon: float,
		duree: float) -> OndeAuSol:
	var onde := OndeAuSol.new()
	var forme := PlaneMesh.new()
	forme.size = Vector2.ONE * rayon * 2.0
	onde.mesh = forme
	onde.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER
	matiere.set_shader_parameter(&"couleur", couleur)
	matiere.set_shader_parameter(&"progres", 0.0)
	onde.material_override = matiere
	parent.add_child(onde)
	onde.global_position = position + Vector3.UP * HAUTEUR_AU_DESSUS_DU_SOL
	var anime: Tween = onde.create_tween()
	anime.tween_method(func(valeur: float) -> void: matiere.set_shader_parameter(&"progres", valeur),
			0.0, 1.0, duree).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	anime.tween_callback(onde.queue_free)
	return onde

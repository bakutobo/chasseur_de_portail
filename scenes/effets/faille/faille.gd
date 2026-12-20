extends MeshInstance3D
class_name FailleAuSol
## FailleAuSol : une fissure bleue que le héros laisse derrière lui en
## esquivant (passif « Pas de faille » du Fruit du Seuil). Les ennemis qui
## la traversent sont ralentis. Elle s'ouvre, reste un moment, se referme.
##
##     FailleAuSol.creer(parent, depart, arrivee, couleur)

const SHADER: Shader = preload("res://scenes/effets/faille/faille.gdshader")
const LARGEUR: float = 1.3
const DUREE: float = 3.5
const DUREE_OUVERTURE: float = 0.15
const DUREE_FERMETURE: float = 0.6
## Les ennemis à moins de ça de la ligne sont ralentis (à 35 % de leur vitesse).
const DISTANCE_D_EFFET: float = 0.8
const RALENTISSEMENT: float = 0.35
const INTERVALLE_DE_VERIFICATION: float = 0.1

var _depart: Vector3
var _arrivee: Vector3
var _matiere: ShaderMaterial
var _temps_avant_verification: float = 0.0


static func creer(parent: Node, depart: Vector3, arrivee: Vector3, couleur: Color) -> FailleAuSol:
	var faille := FailleAuSol.new()
	var trajet: Vector3 = arrivee - depart
	trajet.y = 0.0
	var longueur: float = maxf(trajet.length(), 0.5)
	var forme := PlaneMesh.new()
	forme.size = Vector2(LARGEUR, longueur + 0.6)
	faille.mesh = forme
	faille.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	faille._matiere = ShaderMaterial.new()
	faille._matiere.shader = SHADER
	faille._matiere.set_shader_parameter(&"couleur", couleur)
	faille._matiere.set_shader_parameter(&"longueur", longueur)
	faille._matiere.set_shader_parameter(&"ouverture", 0.0)
	faille.material_override = faille._matiere
	faille._depart = depart
	faille._arrivee = arrivee
	parent.add_child(faille)
	faille.global_position = (depart + arrivee) * 0.5 + Vector3.UP * 0.05
	faille.global_position.y = depart.y + 0.05
	if not trajet.is_zero_approx():
		faille.global_rotation.y = atan2(trajet.x, trajet.z)
	faille._animer()
	return faille


func _physics_process(delta: float) -> void:
	_temps_avant_verification -= delta
	if _temps_avant_verification > 0.0:
		return
	_temps_avant_verification = INTERVALLE_DE_VERIFICATION
	for corps: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var ennemi: Ennemi = corps as Ennemi
		if ennemi == null or ennemi.est_mort:
			continue
		var point: Vector3 = Geometry3D.get_closest_point_to_segment(
				ennemi.global_position, _depart, _arrivee)
		var ecart: Vector3 = ennemi.global_position - point
		ecart.y = 0.0
		if ecart.length() < DISTANCE_D_EFFET:
			ennemi.ralentir(RALENTISSEMENT, INTERVALLE_DE_VERIFICATION * 3.0)


func _animer() -> void:
	var vie: Tween = create_tween()
	vie.tween_method(_regler, 0.0, 1.0, DUREE_OUVERTURE).set_ease(Tween.EASE_OUT)
	vie.tween_interval(DUREE)
	vie.tween_method(_regler, 1.0, 0.0, DUREE_FERMETURE)
	vie.tween_callback(queue_free)


func _regler(valeur: float) -> void:
	_matiere.set_shader_parameter(&"ouverture", valeur)

extends Node3D
class_name EpeeDeLumiere
## EpeeDeLumiere : une grande épée de lumière qui tombe du ciel, se plante dans
## le sol, y reste un instant et s'efface (« Jugement » du Fruit du Serment).
##
##     var epee := EpeeDeLumiere.faire_tomber(parent, point_au_sol, couleur, cible)
##     epee.plantee.connect(...)      # au moment où elle touche

## Annoncé quand la pointe touche le sol.
signal plantee

const EPEE: PackedScene = preload("res://assets/modeles/chevalier/epee.glb")
const SCENE_IMPACT: PackedScene = preload("res://scenes/effets/impact/impact.tscn")
const LONGUEUR: float = 2.6
const HAUTEUR_DE_DEPART: float = 9.0
const DUREE_APPARITION: float = 0.22
const DUREE_CHUTE: float = 0.2
const DUREE_PLANTEE: float = 0.9
const DUREE_DISPARITION: float = 0.5
## La part de la lame qui entre dans le sol, en mètres.
const ENFONCEMENT: float = 0.35
const PENCHE_MAX: float = 0.16
const FORCE_LUMIERE: float = 2.4
const ETINCELLES: int = 10

var _cible: Node3D = null
var _point: Vector3 = Vector3.ZERO
var _matiere: ShaderMaterial = null
var _lampe: OmniLight3D = null
var _hauteur: float = HAUTEUR_DE_DEPART


## `cible` : l'épée la suit pendant qu'elle tombe (ou null).
static func faire_tomber(parent: Node, point: Vector3, couleur: Color, cible: Node3D = null) -> EpeeDeLumiere:
	var epee := EpeeDeLumiere.new()
	epee._cible = cible
	epee._point = point
	parent.add_child(epee)
	epee.global_position = point + Vector3.UP * HAUTEUR_DE_DEPART
	epee._fabriquer(couleur)
	epee._tomber(couleur)
	return epee


func _physics_process(_delta: float) -> void:
	if is_instance_valid(_cible) and _hauteur > 0.0:
		_point = Vector3(_cible.global_position.x, _point.y, _cible.global_position.z)
	global_position = _point + Vector3.UP * _hauteur


# Le nœud est la pointe de l'épée ; le modèle est au-dessus, pointe en bas.
func _fabriquer(couleur: Color) -> void:
	var modele: Node3D = EPEE.instantiate()
	add_child(modele)
	var lame: Lame = Lame.creer(modele, 0.0, 0.05)
	var trajet: Vector3 = lame.pointe_locale - lame.pied_local
	var taille: float = LONGUEUR / maxf(trajet.length(), 0.01)
	modele.basis = Basis(Quaternion(trajet.normalized(), Vector3.DOWN)).scaled(Vector3.ONE * taille)
	modele.position = -(modele.basis * lame.pointe_locale) + Vector3.DOWN * ENFONCEMENT
	rotation = Vector3(randf_range(-PENCHE_MAX, PENCHE_MAX), randf() * TAU,
			randf_range(-PENCHE_MAX, PENCHE_MAX))
	_matiere = ShaderMaterial.new()
	_matiere.shader = RempartDeLumiere.SHADER
	_matiere.set_shader_parameter(&"couleur", couleur)
	_matiere.set_shader_parameter(&"force", 0.0)
	RempartDeLumiere.habiller(modele, _matiere)
	_lampe = OmniLight3D.new()
	_lampe.light_color = couleur
	_lampe.omni_range = 5.0
	_lampe.light_energy = 0.0
	_lampe.position = Vector3.UP * 0.8
	add_child(_lampe)


func _tomber(couleur: Color) -> void:
	var vie: Tween = create_tween()
	vie.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	vie.tween_method(_regler, 0.0, 1.0, DUREE_APPARITION)
	vie.tween_property(self, "_hauteur", 0.0, DUREE_CHUTE) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	vie.tween_callback(_se_planter.bind(couleur))
	vie.tween_interval(DUREE_PLANTEE)
	vie.tween_method(_regler, 1.0, 0.0, DUREE_DISPARITION)
	vie.tween_callback(queue_free)


func _se_planter(couleur: Color) -> void:
	var impact: Impact = SCENE_IMPACT.instantiate()
	get_parent().add_child(impact)
	impact.global_position = _point + Vector3.UP * 0.15
	impact.lancer(couleur, ETINCELLES, false)
	_lampe.light_energy = FORCE_LUMIERE
	create_tween().tween_property(_lampe, "light_energy", 0.0, DUREE_PLANTEE + DUREE_DISPARITION)
	plantee.emit()


func _regler(force: float) -> void:
	_matiere.set_shader_parameter(&"force", force)

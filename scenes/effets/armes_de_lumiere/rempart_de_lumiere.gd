extends Node3D
class_name RempartDeLumiere
## RempartDeLumiere : trois boucliers de lumière qui tournent lentement autour
## du héros pendant le « Rempart » du Fruit du Serment. Quand un coup tombe,
## ils jettent un éclat.
##
##     var rempart := RempartDeLumiere.entourer(heros, couleur)
##     rempart.encaisser()     # un coup vient de tomber
##     rempart.disparaitre()

const SHADER: Shader = preload("res://scenes/effets/armes_de_lumiere/lumiere_du_serment.gdshader")
const BOUCLIER: PackedScene = preload("res://assets/modeles/chevalier/bouclier.glb")
const NOMBRE: int = 3
const RAYON: float = 1.05
const TAILLE: float = 1.45
const HAUTEUR: float = 1.05
const TOURS_PAR_SECONDE: float = 0.22
const DUREE_APPARITION: float = 0.3
const DUREE_DISPARITION: float = 0.45
const DUREE_ECLAT: float = 0.35
const FORCE: float = 0.75

var _matiere: ShaderMaterial = null
var _force: float = 0.0
var _eclat: float = 0.0
var _est_fini: bool = false


static func entourer(porteur: Node3D, couleur: Color) -> RempartDeLumiere:
	var rempart := RempartDeLumiere.new()
	rempart._matiere = ShaderMaterial.new()
	rempart._matiere.shader = SHADER
	rempart._matiere.set_shader_parameter(&"couleur", couleur)
	porteur.add_child(rempart)
	return rempart


## Habille un modèle d'arme avec une matière de lumière.
static func habiller(modele: Node, matiere: Material) -> void:
	for noeud: Node in modele.find_children("*", "MeshInstance3D", true, false):
		var maillage: MeshInstance3D = noeud as MeshInstance3D
		maillage.material_override = matiere
		maillage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _ready() -> void:
	position = Vector3.UP * HAUTEUR
	for i: int in NOMBRE:
		var bras := Node3D.new()
		bras.rotation.y = TAU * i / NOMBRE
		add_child(bras)
		var bouclier: Node3D = BOUCLIER.instantiate()
		bouclier.position = Vector3(0.0, 0.0, -RAYON)
		bouclier.rotation.y = PI          # Le dehors du bouclier vers l'extérieur.
		bouclier.scale = Vector3.ONE * TAILLE
		bras.add_child(bouclier)
	RempartDeLumiere.habiller(self, _matiere)
	create_tween().tween_property(self, "_force", FORCE, DUREE_APPARITION)


func _process(delta: float) -> void:
	rotation.y += TAU * TOURS_PAR_SECONDE * delta
	_matiere.set_shader_parameter(&"force", _force)
	_matiere.set_shader_parameter(&"eclat", _eclat)


## Un coup vient de tomber : les boucliers brillent un instant.
func encaisser() -> void:
	_eclat = 1.0
	create_tween().tween_property(self, "_eclat", 0.0, DUREE_ECLAT)


func disparaitre() -> void:
	if _est_fini:
		return
	_est_fini = true
	var fondu: Tween = create_tween()
	fondu.tween_property(self, "_force", 0.0, DUREE_DISPARITION)
	fondu.tween_callback(queue_free)

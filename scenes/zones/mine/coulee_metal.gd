extends Node3D
class_name CouleeMetal
## CouleeMetal : une flaque de métal en fusion, dans la fonderie.
##
## Sous la moitié de sa vie, le Contremaître ouvre les coulées des murs : le
## métal déborde des bacs et prend une part de la salle. D'abord le bac gronde et
## s'éclaire (`DUREE_DE_L_ALERTE`), puis la flaque s'étale lentement : on a le
## temps de sortir. Marcher dedans brûle, sans faire tomber. Le boss, lui, ne la
## craint pas. Quand le combat est fini, elle refroidit et ne brûle plus.

const SHADER: Shader = preload("res://scenes/zones/mine/coulee_metal.gdshader")
const DUREE_DE_L_ALERTE: float = 1.4
const DUREE_DE_L_ETALEMENT: float = 5.0
const DUREE_DU_REFROIDISSEMENT: float = 4.0
const RAYON: float = 6.2
## La flaque visible déborde un peu de ce rayon : on ne brûle pas à côté.
const PART_QUI_BRULE: float = 0.88
const HAUTEUR: float = 0.05
const DEGATS: int = 8
const RECUL: float = 3.0
const LUEUR: Color = Color(1.0, 0.42, 0.13)
const FORCE_LUEUR: float = 5.0

var rayon: float = 0.0:
	set(valeur):
		rayon = valeur
		_matiere.set_shader_parameter(&"rayon", rayon)
var est_brulante: bool = false

var _matiere := ShaderMaterial.new()
var _lampe: OmniLight3D = null
var _suite: Tween = null


func _ready() -> void:
	var plan := PlaneMesh.new()
	plan.size = Vector2.ONE * RAYON * 2.6
	var flaque := MeshInstance3D.new()
	flaque.mesh = plan
	flaque.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_matiere.shader = SHADER
	_matiere.set_shader_parameter(&"bruit", MatieresBrumefer.bruit())
	flaque.material_override = _matiere
	flaque.position.y = HAUTEUR
	add_child(flaque)
	_lampe = OmniLight3D.new()
	_lampe.light_color = LUEUR
	_lampe.light_energy = 0.0
	_lampe.omni_range = RAYON * 1.8
	_lampe.position.y = 1.6
	add_child(_lampe)
	rayon = 0.0


## Le bac gronde, puis le métal déborde et s'étale.
func couler() -> void:
	Sons.jouer("grondement", global_position)
	Sons.jouer("coulee_metal", global_position)
	_suite = create_tween()
	_suite.tween_property(_lampe, "light_energy", FORCE_LUEUR, DUREE_DE_L_ALERTE)
	_suite.tween_callback(func() -> void: est_brulante = true)
	_suite.tween_property(self, "rayon", RAYON, DUREE_DE_L_ETALEMENT).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Le combat est fini : le métal se fige en croûte noire.
func refroidir() -> void:
	est_brulante = false
	if _suite != null:
		_suite.kill()
	var fin: Tween = create_tween().set_parallel()
	fin.tween_property(_lampe, "light_energy", 0.0, DUREE_DU_REFROIDISSEMENT)
	fin.tween_method(func(froid: float) -> void: _matiere.set_shader_parameter(&"froid", froid), 0.0, 1.0,
			DUREE_DU_REFROIDISSEMENT)


## Vrai si un pied posé à `point` brûle.
func brule_a(point: Vector3) -> bool:
	var ecart: Vector3 = point - global_position
	return est_brulante and absf(ecart.y) < 0.6 and Vector2(ecart.x, ecart.z).length() < rayon * PART_QUI_BRULE


func _physics_process(_delta: float) -> void:
	if not est_brulante:
		return
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if heros == null or not heros.is_on_floor() or heros.est_intouchable or not brule_a(heros.global_position):
		return
	# Entre deux brûlures, le héros est intouchable un instant : pas de chrono ici.
	var brulure := Coup.new()
	brulure.degats = DEGATS
	brulure.direction = (heros.global_position - global_position) * Vector3(1, 0, 1)
	brulure.direction = brulure.direction.normalized()
	brulure.force_recul = RECUL
	brulure.nom = &"CouleeMetal"
	heros.recevoir_coup(brulure)

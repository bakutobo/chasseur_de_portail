extends MultiMeshInstance3D
class_name ChaineLancee
## ChaineLancee : la chaîne que le Contremaître lance pour attraper le héros.
##
## Elle ne fait que le dessin : des maillons de fer et un crochet, tendus entre
## la main du boss et le crochet (`placer`, à chaque image). C'est lui qui décide
## où va le crochet et ce qu'il touche (voir `Contremaitre.lancer_chaine`).

const PAS_DES_MAILLONS: float = 0.17
const NOMBRE_MAX: int = 90
const RAYON_DU_MAILLON: float = 0.095
const RAYON_DU_FER: float = 0.028
const RAYON_DU_CROCHET: float = 0.2
## De combien elle pend au milieu quand elle est molle (en part de sa longueur).
const CREUX: float = 0.09

var _crochet: MeshInstance3D = null


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var maillon := TorusMesh.new()
	maillon.inner_radius = RAYON_DU_MAILLON - RAYON_DU_FER
	maillon.outer_radius = RAYON_DU_MAILLON + RAYON_DU_FER
	maillon.rings = 10
	maillon.ring_segments = 6
	maillon.material = MatieresMine.matiere("Fer")
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = maillon
	multimesh.instance_count = NOMBRE_MAX
	multimesh.visible_instance_count = 0
	custom_aabb = AABB(Vector3.ONE * -500.0, Vector3.ONE * 1000.0)
	# Le crochet : un grappin court, quatre dents recourbées vers l'arrière.
	_crochet = MeshInstance3D.new()
	var pointe := CylinderMesh.new()
	pointe.top_radius = 0.0
	pointe.bottom_radius = RAYON_DU_FER * 1.5
	pointe.height = RAYON_DU_CROCHET * 1.5
	pointe.radial_segments = 8
	pointe.material = MatieresMine.matiere("Fer")
	for i: int in 4:
		var dent := MeshInstance3D.new()
		dent.mesh = pointe
		var tour := Basis(Vector3.BACK, TAU * i / 4.0)
		dent.transform = Transform3D(tour * Basis(Vector3.RIGHT, deg_to_rad(55.0)), tour * Vector3(0.0, RAYON_DU_CROCHET * 0.55, 0.05))
		_crochet.add_child(dent)
	add_child(_crochet)


## Tend la chaîne de `main` à `crochet`. `mollesse` : 0 = bien tendue, 1 = elle pend.
func placer(main: Vector3, crochet: Vector3, mollesse: float) -> void:
	var fleche: Vector3 = crochet - main
	var longueur: float = fleche.length()
	if longueur < 0.05:
		multimesh.visible_instance_count = 0
		return
	var creux: float = longueur * CREUX * mollesse
	var nombre: int = clampi(ceili(longueur / PAS_DES_MAILLONS), 1, NOMBRE_MAX)
	multimesh.visible_instance_count = nombre
	for i: int in nombre:
		var part: float = (i + 0.5) / nombre
		var ici: Vector3 = main + fleche * part + Vector3.DOWN * creux * 4.0 * part * (1.0 - part)
		var pente: Vector3 = (fleche + Vector3.DOWN * creux * 4.0 * (1.0 - 2.0 * part)).normalized()
		# Un maillon sur deux est tourné d'un quart de tour, et tous sont allongés.
		var sens: Basis = Basis.looking_at(pente, Vector3.UP) * Basis(Vector3.BACK, PI / 2.0 * (i % 2) + 0.4)
		multimesh.set_instance_transform(i, Transform3D(sens * Basis.from_scale(Vector3(0.75, 1.0, 1.25)), ici))
	_crochet.global_transform = Transform3D(Basis.looking_at(fleche.normalized(), Vector3.UP), crochet)

extends Node3D
class_name FeuAuSol
## FeuAuSol : un foyer de flammes par terre, laissé par la Ruée du Fruit de
## Braise. Les ennemis qui marchent dedans prennent feu (voir `brulure.gd`).
##
##     FeuAuSol.poser(parent, position, attaquant)

const GROUPE: StringName = &"feux_au_sol"
const RAYON: float = 0.95
const DUREE: float = 3.5
const DUREE_EXTINCTION: float = 0.7
const DELAI_DE_NETTOYAGE: float = 1.0
const INTERVALLE_DE_VERIFICATION: float = 0.15
const FORCE_LUMIERE: float = 1.1
const PORTEE_LUMIERE: float = 4.0
## La trace noire que le feu laisse sur le sol.
const NOIRCEUR_DE_LA_TRACE: float = 0.75

var _attaquant: Node3D = null
var _reste: float = DUREE
var _temps_avant_verification: float = 0.0
var _est_eteint: bool = false
var _force: float = 0.0
var _decalage: float = randf() * 100.0
var _flammes: GPUParticles3D = null
var _braises: GPUParticles3D = null
var _lampe: OmniLight3D = null


static func poser(parent: Node, position_au_sol: Vector3, attaquant: Node3D) -> FeuAuSol:
	var feu := FeuAuSol.new()
	feu._attaquant = attaquant
	parent.add_child(feu)
	feu.global_position = position_au_sol
	FeuAuSol.bruler_le_sol(parent, position_au_sol, RAYON, DUREE)
	return feu


## Une trace de brûlé au sol, qui s'efface après `duree` secondes.
static func bruler_le_sol(parent: Node, position_au_sol: Vector3, rayon: float, duree: float) -> void:
	var trace := Decal.new()
	trace.size = Vector3(rayon * 2.0, 0.6, rayon * 2.0)
	trace.texture_albedo = Flamme._texture_de_tache()
	trace.modulate = Color(0.012, 0.01, 0.009, NOIRCEUR_DE_LA_TRACE)
	trace.normal_fade = 0.5      # Le sol seulement, pas les jambes ni les murs.
	parent.add_child(trace)
	trace.global_position = position_au_sol
	var fin: Tween = trace.create_tween()
	fin.tween_interval(duree)
	fin.tween_property(trace, "modulate:a", 0.0, 1.5)
	fin.tween_callback(trace.queue_free)


func _ready() -> void:
	add_to_group(GROUPE)
	_flammes = Feu.langues(24, 0.6, Vector2(0.5, 0.85), 0.5, 1.3, 1.8)
	var foyer: ParticleProcessMaterial = _flammes.process_material
	foyer.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	foyer.emission_box_extents = Vector3(0.5, 0.03, 0.5)
	_flammes.position = Vector3.UP * 0.22
	add_child(_flammes)
	_braises = Feu.braises(8, 1.4, 0.5, 1.4)
	add_child(_braises)
	_lampe = Feu.lumiere(0.0, PORTEE_LUMIERE)
	_lampe.position = Vector3.UP * 0.6
	add_child(_lampe)
	create_tween().tween_property(self, "_force", 1.0, 0.15)


func _process(_delta: float) -> void:
	_lampe.light_energy = FORCE_LUMIERE * _force * Feu.vacillement(_decalage)


func _physics_process(delta: float) -> void:
	if _est_eteint:
		return
	_reste -= delta
	if _reste <= 0.0:
		eteindre()
		return
	_temps_avant_verification -= delta
	if _temps_avant_verification > 0.0:
		return
	_temps_avant_verification = INTERVALLE_DE_VERIFICATION
	for corps: Node3D in ZonesTouche.cercle(get_world_3d(), global_position, RAYON,
			ZonesTouche.MASQUE_ENNEMIS):
		Brulure.enflammer(corps as Ennemi, _attaquant)


func eteindre() -> void:
	if _est_eteint:
		return
	_est_eteint = true
	_flammes.emitting = false
	_braises.emitting = false
	var fin: Tween = create_tween()
	fin.tween_property(self, "_force", 0.0, DUREE_EXTINCTION)
	fin.tween_interval(DELAI_DE_NETTOYAGE)
	fin.tween_callback(queue_free)

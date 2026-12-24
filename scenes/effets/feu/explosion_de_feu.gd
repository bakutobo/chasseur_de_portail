extends Node3D
class_name ExplosionDeFeu
## ExplosionDeFeu : le « Brasier » du Fruit de Braise. Un éclair, des
## boules de feu basses au centre, un rideau de flammes qui court jusqu'à
## `rayon`, puis des étincelles et un sol noirci, veiné de braise.
##
##     ExplosionDeFeu.lancer(parent, position, rayon)

const DUREE_DE_LA_COURONNE: float = 0.75
const FORCE_ECLAIR: float = 6.0
const DUREE_ECLAIR: float = 0.9
const DUREE_DU_SOL_BRULE: float = 5.0
## Le front de feu qui court sur le sol, en même temps que la couronne.
const DUREE_DU_FRONT: float = 0.85
const DELAI_DE_NETTOYAGE: float = 4.5


static func lancer(parent: Node, centre: Vector3, rayon: float) -> ExplosionDeFeu:
	var explosion := ExplosionDeFeu.new()
	parent.add_child(explosion)
	explosion.global_position = centre
	explosion._exploser(rayon)
	return explosion


func _exploser(rayon: float) -> void:
	# Au centre, des boules de feu basses, qui noircissent en s'écartant.
	var coeur: GPUParticles3D = Feu.boules(9, 0.9, 2.2, 1.35, 5.0)
	coeur.position = Vector3.UP * 0.55
	var souffle: ParticleProcessMaterial = coeur.process_material
	souffle.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	souffle.emission_ring_axis = Vector3.UP
	souffle.emission_ring_radius = 1.1
	souffle.emission_ring_inner_radius = 0.8
	souffle.emission_ring_height = 0.2
	souffle.initial_velocity_min = 0.3
	souffle.initial_velocity_max = 0.9
	souffle.radial_velocity_min = rayon * 0.35
	souffle.radial_velocity_max = rayon * 0.6
	souffle.radial_velocity_curve = Feu.courbe([Vector2(0.0, 1.0), Vector2(0.35, 0.35), Vector2(1.0, 0.1)])
	Feu.effacer_pres_de_la_camera(coeur)
	_un_seul_coup(coeur, 0.05)
	# La couronne : un rideau de flammes debout qui court jusqu'au bord.
	var couronne: GPUParticles3D = Feu.flammes(84, DUREE_DE_LA_COURONNE, Vector2(1.7, 2.3), 0.5, 2.1, 0.6)
	couronne.position = Vector3.UP * 0.02
	var jet: ParticleProcessMaterial = couronne.process_material
	jet.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	jet.emission_ring_axis = Vector3.UP
	jet.emission_ring_radius = 1.2
	jet.emission_ring_inner_radius = 1.0
	jet.emission_ring_height = 0.0
	jet.initial_velocity_min = 0.0
	jet.initial_velocity_max = 0.0
	jet.radial_velocity_min = rayon * 1.0
	jet.radial_velocity_max = rayon * 1.35
	jet.radial_velocity_curve = Feu.courbe([Vector2(0.0, 1.0), Vector2(0.5, 0.75), Vector2(1.0, 0.1)])
	Feu.effacer_pres_de_la_camera(couronne)
	_un_seul_coup(couronne, 0.08)
	# Des flammes qui restent un instant, çà et là, sur le sol brûlé.
	var foyers: GPUParticles3D = Feu.flammes(9, 1.5, Vector2(0.75, 1.0), 0.5, 2.2, 0.4)
	var places: ParticleProcessMaterial = foyers.process_material
	places.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	places.emission_ring_axis = Vector3.UP
	places.emission_ring_radius = rayon * 0.75
	places.emission_ring_inner_radius = rayon * 0.3
	places.emission_ring_height = 0.0
	places.initial_velocity_min = 0.0
	places.initial_velocity_max = 0.0
	Feu.effacer_pres_de_la_camera(foyers)
	_un_seul_coup(foyers, 0.35)
	# Les étincelles, et des braises qui flottent après.
	_un_seul_coup(Feu.etincelles(90, 1.1, 8.0), 0.05)
	var gerbe: GPUParticles3D = Feu.braises(45, 2.6, rayon * 0.4, 1.4, 0.03)
	_un_seul_coup(gerbe, 0.4)
	# L'éclair qui illumine le décor.
	var eclair: OmniLight3D = Feu.lumiere(FORCE_ECLAIR, rayon * 2.4)
	eclair.position = Vector3.UP * 1.6
	add_child(eclair)
	create_tween().tween_property(eclair, "light_energy", 0.0, DUREE_ECLAIR) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	SolEmbrase.poser(get_parent(), global_position, rayon, DUREE_DU_SOL_BRULE, DUREE_DU_FRONT)
	get_tree().create_timer(DELAI_DE_NETTOYAGE).timeout.connect(queue_free)


# `etalement` : 0 = tout part à la fois, 1 = étalé sur toute la durée.
func _un_seul_coup(particules: GPUParticles3D, etalement: float) -> void:
	particules.one_shot = true
	particules.explosiveness = 1.0 - etalement
	particules.visibility_aabb = AABB(Vector3(-12, -2, -12), Vector3(24, 14, 24))
	add_child(particules)
	particules.emitting = true

extends Node3D
class_name ExplosionDeFeu
## ExplosionDeFeu : le « Brasier » du Fruit de Braise. Un éclair, une couronne
## de flammes qui court au ras du sol jusqu'à `rayon`, une colonne de feu au
## milieu, puis de la fumée, des braises et un sol noirci.
##
##     ExplosionDeFeu.lancer(parent, position, rayon)

const DUREE_DE_LA_COURONNE: float = 0.75
const FORCE_ECLAIR: float = 6.0
const DUREE_ECLAIR: float = 0.9
const DUREE_DU_SOL_BRULE: float = 6.0
const DELAI_DE_NETTOYAGE: float = 4.5


static func lancer(parent: Node, centre: Vector3, rayon: float) -> ExplosionDeFeu:
	var explosion := ExplosionDeFeu.new()
	parent.add_child(explosion)
	explosion.global_position = centre
	explosion._exploser(rayon)
	return explosion


func _exploser(rayon: float) -> void:
	# La couronne : des flammes jetées vers l'extérieur, vite freinées.
	var couronne: GPUParticles3D = Feu.langues(110, DUREE_DE_LA_COURONNE, Vector2(1.4, 1.7), 0.5, 1.0, 0.85)
	couronne.position = Vector3.UP * 0.4
	var jet: ParticleProcessMaterial = couronne.process_material
	jet.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	jet.emission_ring_axis = Vector3.UP
	jet.emission_ring_radius = 0.9
	jet.emission_ring_inner_radius = 0.4
	jet.emission_ring_height = 0.2
	jet.spread = 0.0
	jet.initial_velocity_min = 0.2
	jet.initial_velocity_max = 1.2
	jet.radial_velocity_min = rayon * 1.0
	jet.radial_velocity_max = rayon * 1.55
	jet.radial_velocity_curve = Feu.courbe([Vector2(0.0, 1.0), Vector2(0.5, 0.75), Vector2(1.0, 0.1)])
	jet.gravity = Vector3.UP * 1.5
	_un_seul_coup(couronne, 0.35)
	# La colonne du milieu.
	var colonne: GPUParticles3D = Feu.langues(22, 0.7, Vector2(1.3, 2.1), 1.0, 3.6, 0.8)
	colonne.position = Vector3.UP * 0.6
	_un_seul_coup(colonne, 0.2)
	# La fumée et les braises, qui restent un peu.
	var nuage: GPUParticles3D = Feu.fumee(34, 2.4, 3.0, rayon * 0.55, 1.2, 0.3)
	nuage.position = Vector3.UP * 0.8
	_un_seul_coup(nuage, 0.1)
	var gerbe: GPUParticles3D = Feu.braises(110, 2.2, 1.0, 4.5, 0.045)
	var envol: ParticleProcessMaterial = gerbe.process_material
	envol.spread = 75.0
	envol.gravity = Vector3.DOWN * 2.0
	_un_seul_coup(gerbe, 0.05)
	# L'éclair qui illumine le décor.
	var eclair: OmniLight3D = Feu.lumiere(FORCE_ECLAIR, rayon * 2.4)
	eclair.position = Vector3.UP * 1.6
	add_child(eclair)
	create_tween().tween_property(eclair, "light_energy", 0.0, DUREE_ECLAIR) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	FeuAuSol.bruler_le_sol(get_parent(), global_position, rayon * 0.7, DUREE_DU_SOL_BRULE)
	get_tree().create_timer(DELAI_DE_NETTOYAGE).timeout.connect(queue_free)


# `etalement` : 0 = tout part à la fois, 1 = étalé sur toute la durée.
func _un_seul_coup(particules: GPUParticles3D, etalement: float) -> void:
	particules.one_shot = true
	particules.explosiveness = 1.0 - etalement
	particules.visibility_aabb = AABB(Vector3(-12, -2, -12), Vector3(24, 14, 24))
	add_child(particules)
	particules.emitting = true

extends Node3D
class_name GrandFroid
## GrandFroid : l'ultime du Fruit de Givre. Le givre court sur le sol, des
## cristaux de plus en plus grands jaillissent en s'éloignant, la brume roule ;
## puis tout casse d'un coup.
##
##     var froid := GrandFroid.lancer(parent, position)
##     froid.casser()        # le fruit choisit le moment
##
## Il ne blesse personne lui-même : c'est le fruit qui gèle et qui frappe.

const RAYON: float = Cristaux.RAYON_DE_LA_COURONNE
## Le temps que met le givre pour aller au bord.
const DUREE_DE_LA_COURSE: float = 0.5
const DUREE_DU_SOL_GELE: float = 4.0
const FORCE_ECLAIR: float = 4.5

var _couronne: Cristaux = null


static func lancer(parent: Node, centre: Vector3) -> GrandFroid:
	var froid := GrandFroid.new()
	parent.add_child(froid)
	froid.global_position = centre
	froid._geler_tout()
	return froid


func _geler_tout() -> void:
	SolGele.poser(get_parent(), global_position, RAYON * 1.15, DUREE_DU_SOL_GELE, DUREE_DE_LA_COURSE)
	_couronne = Cristaux.planter(self, global_position, Cristaux.COURONNE)
	_couronne.rotation.y = randf() * TAU
	_couronne.jaillir(DUREE_DE_LA_COURSE + 0.12)
	# Un anneau de brume roule jusqu'au bord, et une nappe reste.
	var vague: GPUParticles3D = Givre.brume(46, 1.5, 1.9, 0.5)
	_en_anneau(vague.process_material, 0.8, 0.4)
	var course: ParticleProcessMaterial = vague.process_material
	course.radial_velocity_min = RAYON * 1.1
	course.radial_velocity_max = RAYON * 1.6
	course.radial_velocity_curve = Feu.courbe([Vector2(0.0, 1.0), Vector2(0.4, 0.4), Vector2(1.0, 0.05)])
	vague.position = Vector3.UP * 0.35
	Givre.un_seul_coup(self, vague, 0.1)
	var nappe: GPUParticles3D = Givre.brume(24, 2.6, 2.4, 0.28)
	_en_anneau(nappe.process_material, RAYON * 0.9, RAYON * 0.25)
	nappe.position = Vector3.UP * 0.3
	Givre.un_seul_coup(self, nappe, 0.35)
	var neige: GPUParticles3D = Givre.flocons(170, 2.6, 1.0, 0.035)
	var chute: ParticleProcessMaterial = neige.process_material
	chute.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	chute.emission_box_extents = Vector3(RAYON, 1.6, RAYON) * 0.85
	neige.position = Vector3.UP * 1.9
	Givre.un_seul_coup(self, neige, 0.4)
	var glacons: GPUParticles3D = Givre.eclats(80, 1.0, 6.5, 0.1)
	_en_anneau(glacons.process_material, RAYON * 0.8, 1.0)
	Givre.un_seul_coup(self, glacons, 0.45)
	var eclair: OmniLight3D = Givre.lumiere(FORCE_ECLAIR, RAYON * 2.2)
	eclair.position = Vector3.UP * 1.8
	add_child(eclair)
	var baisse: Tween = create_tween()
	baisse.tween_property(eclair, "light_energy", 0.9, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	baisse.tween_interval(1.2)
	baisse.tween_property(eclair, "light_energy", 0.0, 0.8)


## Tous les cristaux éclatent.
func casser() -> void:
	if not is_instance_valid(_couronne):
		return
	_couronne.queue_free()
	_couronne = null
	var morceaux: GPUParticles3D = Givre.eclats(230, 1.3, 7.0, 0.2)
	_en_anneau(morceaux.process_material, RAYON * 0.9, RAYON * 0.25)
	morceaux.position = Vector3.UP * 0.7
	Givre.un_seul_coup(self, morceaux, 0.06)
	var poudre: GPUParticles3D = Givre.brume(22, 1.3, 1.9, 0.4)
	_en_anneau(poudre.process_material, RAYON * 0.85, RAYON * 0.3)
	poudre.position = Vector3.UP * 0.6
	Givre.un_seul_coup(self, poudre, 0.05)
	get_tree().create_timer(2.5).timeout.connect(queue_free)


func _en_anneau(matiere: ParticleProcessMaterial, dehors: float, dedans: float) -> void:
	matiere.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	matiere.emission_ring_axis = Vector3.UP
	matiere.emission_ring_radius = dehors
	matiere.emission_ring_inner_radius = dedans
	matiere.emission_ring_height = 0.2

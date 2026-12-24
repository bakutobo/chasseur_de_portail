extends Node3D
class_name PerceeDeFeu
## PerceeDeFeu : le feu de la Percée du Fruit de Braise. Pendant l'élan, des
## flammes et des étincelles s'arrachent de la lame et restent en l'air
## derrière le héros. Un ennemi transpercé crache une gerbe de feu.
##
##     var feu := PerceeDeFeu.lancer(parent, heros, direction)
##     feu.finir()
##     PerceeDeFeu.eclater(parent, position, direction)

## La lame, vue du héros : hauteur, et distance devant lui.
const HAUTEUR: float = 0.95
const DEVANT: float = 1.0
const DEMI_LONGUEUR_DE_LA_LAME: float = 0.55
const FORCE_LUMIERE: float = 3.0
const PORTEE_LUMIERE: float = 7.0
const DUREE_EXTINCTION: float = 0.35
const DELAI_DE_NETTOYAGE: float = 1.6

var _heros: Node3D = null
var _direction: Vector3 = Vector3.FORWARD
var _sillage: GPUParticles3D = null
var _etincelles: GPUParticles3D = null
var _lampe: OmniLight3D = null


static func lancer(parent: Node, heros: Node3D, direction: Vector3) -> PerceeDeFeu:
	var feu := PerceeDeFeu.new()
	feu._heros = heros
	feu._direction = direction
	parent.add_child(feu)
	feu._suivre()
	feu._allumer()
	return feu


## La gerbe qui sort dans le dos de l'ennemi, dans le sens du coup.
static func eclater(parent: Node, position_du_coup: Vector3, direction: Vector3) -> void:
	var gerbe := Node3D.new()
	parent.add_child(gerbe)
	gerbe.global_position = position_du_coup
	var boule: GPUParticles3D = Feu.boules(4, 0.55, 1.1, 1.5, 5.0)
	_orienter(boule, direction, 25.0, 1.5, 4.5)
	# Presque pas de fumée : elle cacherait l'ennemi derrière une tache noire.
	((boule.draw_pass_1 as QuadMesh).material as ShaderMaterial).set_shader_parameter(&"fumee", 0.1)
	Feu.effacer_pres_de_la_camera(boule)
	var grains: GPUParticles3D = Feu.etincelles(36, 0.7, 8.0)
	_orienter(grains, direction + Vector3.UP * 0.35, 32.0, 4.0, 10.0)
	for particules: GPUParticles3D in [boule, grains]:
		particules.one_shot = true
		particules.explosiveness = 0.95
		particules.visibility_aabb = AABB(Vector3(-6, -3, -6), Vector3(12, 9, 12))
		gerbe.add_child(particules)
		particules.emitting = true
	var eclair: OmniLight3D = Feu.lumiere(FORCE_LUMIERE, PORTEE_LUMIERE)
	gerbe.add_child(eclair)
	var fin: Tween = gerbe.create_tween()
	fin.tween_property(eclair, "light_energy", 0.0, 0.4)
	fin.tween_interval(DELAI_DE_NETTOYAGE)
	fin.tween_callback(gerbe.queue_free)


## L'élan est fini : plus rien ne sort de la lame, ce qui brûle encore s'éteint.
func finir() -> void:
	set_process(false)
	_sillage.emitting = false
	_etincelles.emitting = false
	var fin: Tween = create_tween()
	fin.tween_property(_lampe, "light_energy", 0.0, DUREE_EXTINCTION)
	fin.tween_interval(DELAI_DE_NETTOYAGE)
	fin.tween_callback(queue_free)


func _process(_delta: float) -> void:
	_suivre()


func _suivre() -> void:
	if is_instance_valid(_heros):
		global_position = _heros.global_position + Vector3.UP * HAUTEUR + _direction * DEVANT


func _allumer() -> void:
	_sillage = Feu.flammes(46, 0.5, Vector2(0.8, 0.95), 0.1, 2.2, 0.15, 0.35)
	_le_long_de_la_lame(_sillage)
	var recul: ParticleProcessMaterial = _sillage.process_material
	recul.direction = -_direction
	recul.spread = 12.0
	recul.initial_velocity_min = 0.5
	recul.initial_velocity_max = 2.0
	Feu.effacer_pres_de_la_camera(_sillage)
	_etincelles = Feu.etincelles(70, 0.6, 6.0)
	_le_long_de_la_lame(_etincelles)
	_orienter(_etincelles, -_direction + Vector3.UP * 0.3, 28.0, 2.0, 6.5)
	_lampe = Feu.lumiere(FORCE_LUMIERE, PORTEE_LUMIERE)
	add_child(_lampe)


# Les particules naissent sur la lame et restent où elles sont nées.
func _le_long_de_la_lame(particules: GPUParticles3D) -> void:
	particules.local_coords = false
	particules.visibility_aabb = AABB(Vector3(-10, -3, -10), Vector3(20, 9, 20))
	var naissance: ParticleProcessMaterial = particules.process_material
	naissance.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	naissance.emission_box_extents = Vector3(0.06, 0.06, 0.06) \
			+ _direction.abs() * DEMI_LONGUEUR_DE_LA_LAME
	add_child(particules)
	particules.emitting = true


static func _orienter(particules: GPUParticles3D, direction: Vector3, ouverture: float,
		vitesse_min: float, vitesse_max: float) -> void:
	var mouvement: ParticleProcessMaterial = particules.process_material
	mouvement.direction = direction.normalized()
	mouvement.spread = ouverture
	mouvement.initial_velocity_min = vitesse_min
	mouvement.initial_velocity_max = vitesse_max

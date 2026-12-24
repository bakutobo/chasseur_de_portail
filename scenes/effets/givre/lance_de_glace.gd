extends Node3D
class_name LanceDeGlace
## LanceDeGlace : le pouvoir R du Fruit de Givre. Elle se forme au-dessus de
## l'épaule du héros, part tout droit, traverse les ennemis et casse contre un
## mur ou une grosse bête. Le sol gèle sous son passage.
##
##     var lance := LanceDeGlace.lancer(parent, heros, direction)
##     lance.touche.connect(...)          # un ennemi à la fois
##
## Elle ne blesse personne elle-même : c'est le fruit qui frappe.

signal touche(ennemi: Ennemi)

const MASQUE_MONDE: int = 1
const DUREE_POUR_SE_FORMER: float = 0.26
const VITESSE: float = 30.0
const PORTEE: float = 16.0
const DEMI_LARGEUR: float = 0.8
const PLACE_PRES_DU_HEROS: Vector3 = Vector3(0.55, 1.75, 0.1)
const HAUTEUR_DE_VOL: float = 1.15
const VITESSE_DE_DESCENTE: float = 3.0
const TOURS_PAR_SECONDE: float = 1.4
## Une plaque de givre tous les tant de mètres.
const ECART_ENTRE_PLAQUES: float = 1.5
const DUREE_DES_PLAQUES: float = 1.6

var _heros: Heros = null
var _direction: Vector3 = Vector3.FORWARD
var _sol: float = 0.0
var _temps: float = 0.0
var _parcouru: float = 0.0
var _derniere_plaque: float = 0.0
var _est_partie: bool = false
var _deja_touches: Array[Ennemi] = []
var _forme: Cristaux = null
var _brume: GPUParticles3D = null


static func lancer(parent: Node, heros: Heros, direction: Vector3) -> LanceDeGlace:
	var lance := LanceDeGlace.new()
	lance._heros = heros
	lance._direction = direction
	lance._sol = heros.global_position.y
	parent.add_child(lance)
	lance._se_placer()
	return lance


func _ready() -> void:
	_forme = Cristaux.planter(self, Vector3.ZERO, Cristaux.LANCE)
	_forme.position = Vector3.ZERO
	_forme.jaillir(DUREE_POUR_SE_FORMER)
	_brume = Givre.brume(70, 0.6, 0.7, 0.16)
	# Une boîte longue comme le trajet d'une image : pas de trous dans la traînée.
	var souffle: ParticleProcessMaterial = _brume.process_material
	souffle.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	souffle.emission_box_extents = Vector3(0.1, 0.1, 0.7)
	_brume.emitting = false
	_brume.visibility_aabb = AABB(Vector3(-20, -3, -20), Vector3(40, 8, 40))
	add_child(_brume)
	var neige: GPUParticles3D = Givre.flocons(60, 0.8, 0.35, 0.03)
	neige.visibility_aabb = _brume.visibility_aabb
	add_child(neige)
	add_child(Givre.lumiere(1.4, 4.5))


func _se_placer() -> void:
	global_basis = Basis.looking_at(_direction)
	global_position = _heros.global_position + global_basis * PLACE_PRES_DU_HEROS


func _physics_process(delta: float) -> void:
	_temps += delta
	if not _est_partie:
		if not is_instance_valid(_heros) or _heros.est_mort:
			_eclater()
			return
		_se_placer()
		if _temps >= DUREE_POUR_SE_FORMER:
			_est_partie = true
			_brume.emitting = true
			Sons.jouer("givre_lance", global_position)
			Rythme.secouer(0.25)
		return
	_voler(VITESSE * delta)


func _voler(pas: float) -> void:
	var avant: Vector3 = global_position
	var apres: Vector3 = avant + _direction * pas
	apres.y = move_toward(avant.y, _sol + HAUTEUR_DE_VOL, VITESSE_DE_DESCENTE * pas / VITESSE)
	_forme.rotate(Vector3.FORWARD, TAU * TOURS_PAR_SECONDE * pas / VITESSE)
	# Un mur ? La pointe le touche avant le milieu de la lance.
	var rayon := PhysicsRayQueryParameters3D.create(avant,
			apres + _direction * Cristaux.LONGUEUR_DE_LA_LANCE * 0.5, MASQUE_MONDE)
	var mur: Dictionary = get_world_3d().direct_space_state.intersect_ray(rayon)
	if not mur.is_empty():
		global_position = mur["position"]
		_eclater()
		return
	global_position = apres
	_parcouru += pas
	var pied := Vector3(avant.x, _sol, avant.z)
	for corps: Node3D in ZonesTouche.ligne(get_world_3d(), pied, _direction,
			pas + Cristaux.LONGUEUR_DE_LA_LANCE * 0.5, DEMI_LARGEUR, ZonesTouche.MASQUE_ENNEMIS):
		var ennemi: Ennemi = corps as Ennemi
		if ennemi == null or ennemi.est_mort or _deja_touches.has(ennemi):
			continue
		_deja_touches.append(ennemi)
		touche.emit(ennemi)
		if ennemi.est_lourde() or ennemi is Boss:
			_eclater()      # Trop solide pour être traversée.
			return
		Givre.casser(get_parent(), ennemi.global_position + Vector3.UP * 1.1, Vector3.ONE * 0.15, 22,
				_direction * 5.0, 0.09)
	if _parcouru - _derniere_plaque >= ECART_ENTRE_PLAQUES:
		_derniere_plaque = _parcouru
		SolGele.poser(get_parent(), Vector3(apres.x, _sol, apres.z), 1.05, DUREE_DES_PLAQUES)
	if _parcouru >= PORTEE:
		_eclater()


func _eclater() -> void:
	set_physics_process(false)
	Givre.casser(get_parent(), global_position, Vector3(0.3, 0.3, 0.3) + (_direction * 0.8).abs(), 60,
			_direction * 2.5)
	Sons.jouer("givre_brise", global_position)
	queue_free()

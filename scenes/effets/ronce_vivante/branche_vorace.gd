extends Node3D
class_name BrancheVorace
## BrancheVorace : le pouvoir R du Fruit de Ronce. Des branches grosses comme
## des troncs crèvent le sol devant le héros et filent droit devant en se
## tordant. Elles transpercent les ennemis, et s'arrêtent sur un mur ou une
## grosse bête. Elles restent plantées, boivent, puis sèchent.
##
##     var branche := BrancheVorace.lancer(parent, position, direction)
##     branche.touche.connect(...)        # un ennemi à la fois
##
## Elle ne blesse personne elle-même : c'est le fruit qui frappe.

signal touche(ennemi: Ennemi)

const MASQUE_MONDE: int = 1
const VITESSE: float = 27.0
const PORTEE: float = BoisVivant.LONGUEUR_DE_LA_BRANCHE
const DEMI_LARGEUR: float = 0.95
const HAUTEUR: float = 1.1
## Le temps qu'elle reste plantée à boire, après son élan.
const DUREE_DU_FESTIN: float = 1.5
const DUREE_POUR_SECHER: float = 0.9
## Une fente dans le sol tous les tant de mètres.
const ECART_ENTRE_FENTES: float = 2.6

var _direction: Vector3 = Vector3.FORWARD
var _portee: float = PORTEE
var _parcouru: float = 0.0
var _derniere_fente: float = 0.0
var _deja_touches: Array[Ennemi] = []
var _bois: BoisVivant = null


static func lancer(parent: Node, depart: Vector3, direction: Vector3) -> BrancheVorace:
	var branche := BrancheVorace.new()
	branche._direction = direction
	parent.add_child(branche)
	branche.global_position = depart
	branche.global_basis = Basis.looking_at(direction)
	branche._sortir()
	return branche


func _sortir() -> void:
	# Jusqu'où peut-elle aller ? Un mur l'arrête.
	var poitrine: Vector3 = global_position + Vector3.UP * HAUTEUR
	var rayon := PhysicsRayQueryParameters3D.create(poitrine, poitrine + _direction * PORTEE, MASQUE_MONDE)
	var mur: Dictionary = get_world_3d().direct_space_state.intersect_ray(rayon)
	if not mur.is_empty():
		_portee = maxf(0.6, poitrine.distance_to(mur["position"]))
	_bois = BoisVivant.planter(self, global_position, BoisVivant.BRANCHE)
	TerreFendue.poser(get_parent(), global_position, 1.9, 2.4)
	RonceVivante.crever_le_sol(get_parent(), global_position + _direction * 0.4, 0.6, 1.5)
	RonceVivante.eclairer(self, global_position + Vector3(0.0, 2.2, 0.0) + _direction * 1.0, 2.2, 6.0, DUREE_DU_FESTIN + 0.8)
	Sons.jouer("ronce_branche", global_position)


func _physics_process(delta: float) -> void:
	var pas: float = minf(VITESSE * delta, _portee - _parcouru)
	var avant: Vector3 = global_position + _direction * _parcouru
	_parcouru += pas
	_bois.regler(_parcouru / PORTEE, &"pousse")
	for corps: Node3D in ZonesTouche.ligne(get_world_3d(), avant, _direction, pas + 0.4, DEMI_LARGEUR,
			ZonesTouche.MASQUE_ENNEMIS):
		var ennemi: Ennemi = corps as Ennemi
		if ennemi == null or ennemi.est_mort or _deja_touches.has(ennemi):
			continue
		_deja_touches.append(ennemi)
		RonceVivante.casser_du_bois(get_parent(), ennemi.global_position + Vector3.UP * HAUTEUR, 16, _direction * 6.0)
		touche.emit(ennemi)
		if not Etreinte.peut_tenir(ennemi):
			_portee = _parcouru      # Trop solide : elle s'y plante.
			break
	if _parcouru - _derniere_fente >= ECART_ENTRE_FENTES:
		_derniere_fente = _parcouru
		var ici: Vector3 = global_position + _direction * _parcouru
		TerreFendue.poser(get_parent(), ici, 1.0, 2.0)
		RonceVivante.eclairer(self, ici + Vector3.UP * 2.2, 1.5, 4.5, DUREE_DU_FESTIN + 0.6)
	if _parcouru >= _portee - 0.001:
		_se_planter()


func _se_planter() -> void:
	set_physics_process(false)
	var bout: Vector3 = global_position + _direction * _parcouru + Vector3.UP * HAUTEUR
	if _portee < PORTEE:
		RonceVivante.casser_du_bois(get_parent(), bout, 34, -_direction * 5.0)
		Rythme.secouer(0.3)
	if not _deja_touches.is_empty():
		_bois.boire(true)
	await get_tree().create_timer(DUREE_DU_FESTIN, false).timeout
	_bois.boire(false, 0.0 if _deja_touches.is_empty() else 1.0)
	_bois.secher(DUREE_POUR_SECHER)
	Sons.jouer("ronce_fane", global_position + _direction * _parcouru * 0.5, -4.0)
	for i: int in 3:
		RonceVivante.tomber_en_miettes(get_parent(), global_position + _direction * _parcouru * (0.2 + 0.3 * i), 0.9, 1.5, 22)
	await get_tree().create_timer(DUREE_POUR_SECHER + 0.1, false).timeout
	queue_free()

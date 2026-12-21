extends PouvoirFruit
## Le Fruit du Serment (argent pâle) : un chevalier qui tient sa garde, puis
## rend les coups.
##
##   - Passif « Riposte » : après une parade réussie, le coup suivant fait
##     double dégâts (le héros luit tant qu'il ne l'a pas donné).
##   - R « Rempart » : des boucliers de lumière l'entourent ; pendant quelques
##     secondes, les coups reçus font moitié moins mal.
##   - A « Charge » : il lève son bouclier et fonce. Ceux qu'il percute sont
##     repoussés et chancellent. Une grosse bête l'arrête net, mais prend le
##     choc. Le bouclier est toujours sur son dos : ça marche avec toutes les armes.
##   - V « Jugement » : des épées de lumière tombent du ciel sur les ennemis
##     proches et les laissent sonnés.

## Riposte.
const RIPOSTE_BONUS: float = 2.0

## Rempart.
const REMPART_DUREE: float = 6.0
const REMPART_DEGATS_RECUS: float = 0.5

## Charge.
const CHARGE_DISTANCE: float = 5.5
const CHARGE_DUREE: float = 0.36
## Le bouclier reste levé un instant après l'arrivée.
const CHARGE_BOUCLIER_LEVE_APRES: float = 0.2
const CHARGE_RAYON: float = 1.4
const CHARGE_DEMI_LARGEUR: float = 0.8
const CHARGE_DEGATS: int = 2
const CHARGE_DEGATS_LOURDS: int = 3
const CHARGE_RECUL: float = 13.0
const CHARGE_CHANCELLE: float = 1.2
## Devant une grosse bête, il s'arrête à tant de mètres.
const CHARGE_ARRET_DEVANT: float = 1.4
const CHARGE_SECOUSSE: float = 0.5
## « Devant » : à moins de 90° du sens de la charge.
const CHARGE_COSINUS_DEVANT: float = 0.0

## Jugement.
const JUGEMENT_RAYON: float = 8.0
const JUGEMENT_DEGATS: int = 5
const JUGEMENT_SONNE: float = 1.8
const JUGEMENT_DEGATS_LOURDS: int = 2          # par épée
const JUGEMENT_EPEES_SUR_UNE_LOURDE: int = 3
const JUGEMENT_EPEES_AU_MOINS: int = 8         # Les autres tombent au hasard : la pluie d'épées.
const JUGEMENT_ECART_ENTRE_EPEES: float = 0.07
const JUGEMENT_ECART_AUTOUR_D_UNE_LOURDE: float = 0.7
const JUGEMENT_SECOUSSE: float = 0.45

var _riposte_prete: bool = false
var _rempart: RempartDeLumiere = null
var _temps_rempart: float = 0.0
var _temps_charge: float = 0.0
var _temps_bouclier: float = 0.0
var _direction_charge: Vector3 = Vector3.FORWARD
var _deja_percutes: Array[Ennemi] = []


func _commencer() -> void:
	Evenements.heros_blesse.connect(_on_heros_blesse)


func _finir() -> void:
	Evenements.heros_blesse.disconnect(_on_heros_blesse)
	_tout_arreter()


func _quand_le_heros_tombe() -> void:
	_tout_arreter()


func _tout_arreter() -> void:
	_lever_le_rempart()
	_temps_charge = 0.0
	_baisser_le_bouclier()
	if _riposte_prete:
		_riposte_prete = false
		heros.combat().bonus_prochain_geste = 1.0
	pouvoirs.allumer_la_lueur(false)


func _physics_process(delta: float) -> void:
	if not est_actif:
		return
	# La riposte est partie : la lueur s'éteint.
	if _riposte_prete and heros.combat().bonus_prochain_geste <= 1.0:
		_riposte_prete = false
		pouvoirs.allumer_la_lueur(false)
	if _temps_rempart > 0.0:
		_temps_rempart -= delta
		if _temps_rempart <= 0.0:
			_lever_le_rempart()
	if _temps_charge > 0.0:
		_temps_charge -= delta
		_percuter()
		if _temps_charge <= 0.0:
			couper_l_elan()
	if _temps_bouclier > 0.0:
		_temps_bouclier -= delta
		if _temps_bouclier <= 0.0:
			_baisser_le_bouclier()


# --- Passif : Riposte -------------------------------------------------------------

func _quand_le_heros_pare(_attaquant: Node3D) -> void:
	_riposte_prete = true
	heros.combat().bonus_prochain_geste = RIPOSTE_BONUS
	pouvoirs.allumer_la_lueur(true)
	Sons.jouer("serment_riposte", heros.global_position)


# --- R : Rempart --------------------------------------------------------------------

func lancer_pouvoir() -> void:
	heros.jouer_le_geste_du_sort()
	_temps_rempart = REMPART_DUREE
	heros.multiplicateur_degats_recus = REMPART_DEGATS_RECUS
	if _rempart == null:
		_rempart = RempartDeLumiere.entourer(heros, couleur)
	Sons.jouer("serment_rempart", heros.global_position)


func _on_heros_blesse(_coup: Coup) -> void:
	if _rempart != null:
		_rempart.encaisser()
		Sons.jouer("serment_rempart_choc", heros.global_position)


func _lever_le_rempart() -> void:
	_temps_rempart = 0.0
	heros.multiplicateur_degats_recus = 1.0
	if _rempart != null:
		_rempart.disparaitre()
		_rempart = null


# --- A : Charge ----------------------------------------------------------------------

func lancer_competence() -> bool:
	if not heros.peut_agir() or heros.est_en_cinematique:
		return false
	var depart: Vector3 = heros.global_position
	_direction_charge = a_plat(Vector3.ZERO, heros.direction_regard())
	# Il s'arrête devant la première grosse bête sur sa route.
	var distance: float = CHARGE_DISTANCE
	for corps: Node3D in ZonesTouche.ligne(heros.get_world_3d(), depart, _direction_charge,
			CHARGE_DISTANCE + CHARGE_ARRET_DEVANT, CHARGE_DEMI_LARGEUR, ZonesTouche.MASQUE_ENNEMIS):
		var ennemi: Ennemi = corps as Ennemi
		if ennemi == null or ennemi.est_mort or not (ennemi.est_lourde() or ennemi is Boss):
			continue
		var loin: float = (ennemi.global_position - depart).dot(_direction_charge)
		if loin > 0.0:
			distance = minf(distance, maxf(0.1, loin - CHARGE_ARRET_DEVANT))
	# Même vitesse sur un trajet plus court.
	var duree: float = maxf(0.08, CHARGE_DUREE * distance / CHARGE_DISTANCE)
	heros.etre_tire_vers(depart + _direction_charge * distance, duree)
	heros.combat().bouclier_impose = true
	_temps_charge = duree + get_physics_process_delta_time()
	_temps_bouclier = duree + CHARGE_BOUCLIER_LEVE_APRES
	_deja_percutes.clear()
	Sons.jouer("serment_charge", heros.global_position)
	return true


# À chaque image de la charge : ceux qui sont contre le bouclier.
func _percuter() -> void:
	for ennemi: Ennemi in ennemis_autour(heros.global_position, CHARGE_RAYON):
		if _deja_percutes.has(ennemi):
			continue
		var vers: Vector3 = a_plat(heros.global_position, ennemi.global_position, _direction_charge)
		if vers.dot(_direction_charge) < CHARGE_COSINUS_DEVANT:
			continue
		_deja_percutes.append(ennemi)
		var est_lourde: bool = ennemi.est_lourde() or ennemi is Boss
		# Un peu sur le côté : il s'ouvre un passage, il ne les traîne pas devant lui.
		var pousse: Vector3 = (_direction_charge + vers * 0.6).normalized()
		pouvoirs.frapper(ennemi, CHARGE_DEGATS_LOURDS if est_lourde else CHARGE_DEGATS,
				pousse, CHARGE_RECUL, CHARGE_CHANCELLE)
		Rythme.secouer(CHARGE_SECOUSSE)
		Sons.jouer("serment_charge_choc", ennemi.global_position)


func _baisser_le_bouclier() -> void:
	_temps_bouclier = 0.0
	heros.combat().bouclier_impose = false


# --- V : Jugement ----------------------------------------------------------------------

func lancer_ultime() -> void:
	heros.jouer_le_geste_du_sort()
	var centre: Vector3 = heros.global_position
	OndeAuSol.lancer(monde(), centre, couleur, JUGEMENT_RAYON, 0.9)
	Sons.jouer("serment_jugement", centre)
	var numero: int = 0
	for ennemi: Ennemi in ennemis_autour(centre, JUGEMENT_RAYON):
		var est_lourde: bool = ennemi.est_lourde() or ennemi is Boss
		for i: int in (JUGEMENT_EPEES_SUR_UNE_LOURDE if est_lourde else 1):
			_lacher_une_epee(numero * JUGEMENT_ECART_ENTRE_EPEES, ennemi, est_lourde, i)
			numero += 1
	# Le reste de la pluie : des épées qui se plantent dans le sol, autour.
	while numero < JUGEMENT_EPEES_AU_MOINS:
		var angle: float = randf() * TAU
		var ou: Vector3 = centre + Vector3(cos(angle), 0.0, sin(angle)) * randf_range(2.5, JUGEMENT_RAYON)
		_planter_une_epee(numero * JUGEMENT_ECART_ENTRE_EPEES, ou)
		numero += 1


func _lacher_une_epee(retard: float, ennemi: Ennemi, est_lourde: bool, numero: int) -> void:
	if not await attendre(retard + 0.01):
		return
	if not is_instance_valid(ennemi) or ennemi.est_mort or ennemi.est_absente:
		return
	var point: Vector3 = ennemi.global_position
	var suit: Node3D = ennemi
	if est_lourde:
		# Trois épées autour d'elle, pas trois au même endroit.
		var angle: float = TAU * numero / JUGEMENT_EPEES_SUR_UNE_LOURDE
		point += Vector3(cos(angle), 0.0, sin(angle)) * JUGEMENT_ECART_AUTOUR_D_UNE_LOURDE
		suit = null
	var epee: EpeeDeLumiere = EpeeDeLumiere.faire_tomber(monde(), point, couleur, suit)
	epee.plantee.connect(_juger.bind(ennemi, est_lourde, point))


func _planter_une_epee(retard: float, ou: Vector3) -> void:
	if not await attendre(retard + 0.01):
		return
	var epee: EpeeDeLumiere = EpeeDeLumiere.faire_tomber(monde(), ou, couleur)
	epee.plantee.connect(func() -> void: Sons.jouer("serment_epee", ou, -4.0))


# L'épée vient de toucher.
func _juger(ennemi: Ennemi, est_lourde: bool, ou: Vector3) -> void:
	Sons.jouer("serment_epee", ou)
	Rythme.secouer(JUGEMENT_SECOUSSE)
	if not est_actif or not is_instance_valid(ennemi) or ennemi.est_mort:
		return
	if est_lourde:
		pouvoirs.frapper(ennemi, JUGEMENT_DEGATS_LOURDS)
		ennemi.faire_chanceler(Vector3.ZERO)
	else:
		pouvoirs.frapper(ennemi, JUGEMENT_DEGATS, Vector3.ZERO, 0.0, JUGEMENT_SONNE)

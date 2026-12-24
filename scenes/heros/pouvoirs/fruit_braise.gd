extends PouvoirFruit
## Le Fruit de Braise (orange brûlé) : le héros se bat avec le feu.
##
##   - Passif « Embrasement » : le 3e coup du combo met le feu à l'ennemi. Il
##     perd des PV quelques secondes, et s'il meurt en brûlant, le feu saute
##     sur ses voisins (une seule fois, voir `scenes/effets/feu/brulure.gd`).
##   - R « Lame ardente » : l'arme brûle quelques secondes et frappe plus fort.
##     R encore une fois pendant qu'elle brûle, épée en main : la PERCÉE. Le
##     héros fonce la pointe en avant, traverse les ennemis, les enflamme et
##     laisse du feu derrière lui. Une seule percée par Lame ardente. Une
##     grosse bête l'arrête : la lame reste plantée dedans.
##   - A « Ruée » : le héros fonce droit devant et laisse du feu derrière lui.
##     Les ennemis qui le touchent brûlent. Les murs l'arrêtent.
##   - V « Brasier » : une grande explosion de feu repousse et enflamme tout
##     autour du héros. Les grosses bêtes (Colosse) ne reculent pas : elles
##     chancellent.

## Lame ardente.
const LAME_DUREE: float = 7.0
const LAME_BONUS_DE_DEGATS: float = 1.5

## Percée. Ses dégâts passent aussi par `LAME_BONUS_DE_DEGATS` et par l'armurier.
const PERCEE_NOM: String = "Percée"
const PERCEE_ICONE: String = "res://assets/textures/pouvoirs/braise_percee.png"
const PERCEE_DISTANCE: float = 7.0
const PERCEE_DUREE: float = 0.26
const PERCEE_DEGATS: float = 4.0
const PERCEE_RECUL: float = 9.0
const PERCEE_CHANCELLE: float = 0.8
## Jusqu'où va la pointe devant le héros, et la moitié de la largeur touchée.
const PERCEE_ALLONGE: float = 1.7
const PERCEE_DEMI_LARGEUR: float = 0.8
## Il s'arrête à cette distance d'une grosse bête : la lame est dedans, pas lui.
const PERCEE_ARRET_DEVANT: float = 1.5
## Sans ennemi ciblé, elle se tourne vers celui qui est presque en face (cosinus).
const PERCEE_AIDE_A_LA_VISEE: float = 0.85
const PERCEE_SECOUSSE: float = 0.45
const PERCEE_ARRET_IMAGE: float = 0.07

## Ruée.
const RUEE_DISTANCE: float = 6.0
const RUEE_DUREE: float = 0.28
## Un foyer tous les tant de mètres.
const RUEE_ECART_ENTRE_FEUX: float = 1.1
const RUEE_SECOUSSE: float = 0.3

## Brasier.
const BRASIER_RAYON: float = 7.0
const BRASIER_DEGATS: int = 5
const BRASIER_DEGATS_LOURDS: int = 6
const BRASIER_RECUL: float = 15.0
const BRASIER_SONNE: float = 1.2
const BRASIER_HAUTEUR_PROJECTION: float = 1.0
const BRASIER_DUREE_PROJECTION: float = 0.55
const BRASIER_AVANT_L_EXPLOSION: float = 0.18
const BRASIER_SECOUSSE: float = 1.0

var _temps_lame: float = 0.0
var _feux_de_l_arme: Array[LameArdente] = []
var _percee_disponible: bool = false
# La percée en cours : ce qu'il reste à armer, puis de l'élan.
var _temps_pour_armer: float = 0.0
var _temps_percee: float = 0.0
var _direction_percee: Vector3 = Vector3.FORWARD
var _distance_percee: float = 0.0
var _deja_perces: Array[Ennemi] = []
var _feu_de_la_percee: PerceeDeFeu = null
# La Ruée en cours : le temps qu'il reste, et où le dernier feu a été posé.
var _temps_ruee: float = 0.0
var _dernier_feu: Vector3 = Vector3.INF


func _commencer() -> void:
	Feu.preparer()   # Maintenant : le premier feu ne ralentira pas le jeu.
	Feu.prechauffer(heros.camera())
	heros.combat().arme_changee.connect(_on_arme_changee)


func _finir() -> void:
	heros.combat().arme_changee.disconnect(_on_arme_changee)
	_eteindre_la_lame()
	_arreter_la_percee()
	_temps_ruee = 0.0
	# Les feux qui restent s'éteignent avec le fruit.
	for groupe: StringName in [FeuAuSol.GROUPE, Brulure.GROUPE]:
		for feu: Node in get_tree().get_nodes_in_group(groupe):
			feu.call(&"eteindre")


func _quand_le_heros_tombe() -> void:
	_eteindre_la_lame()
	_arreter_la_percee()
	_temps_ruee = 0.0


func _physics_process(delta: float) -> void:
	if not est_actif:
		return
	_avancer_la_percee(delta)
	if _temps_lame > 0.0:
		_temps_lame -= delta
		if _temps_lame <= 0.0:
			_eteindre_la_lame()
	if _temps_ruee > 0.0:
		_temps_ruee -= delta
		_laisser_du_feu()
		if _temps_ruee <= 0.0:
			couper_l_elan()


# --- Passif : Embrasement ------------------------------------------------------

func _quand_le_heros_frappe(_coup: Coup, cible: Ennemi) -> void:
	if heros.combat().numero_coup == CombatHeros.NOMBRE_DE_COUPS:
		Brulure.enflammer(cible, heros.combat())


# --- R : Lame ardente -----------------------------------------------------------

func lancer_pouvoir() -> void:
	_temps_lame = LAME_DUREE
	heros.combat().multiplicateur_degats = LAME_BONUS_DE_DEGATS
	pouvoirs.allumer_la_lueur(true)
	_enflammer_l_arme(heros.combat().arme)
	Sons.jouer("braise_lame", heros.global_position)
	_percee_disponible = true
	_annoncer_la_percee()


# Les modèles de l'arme portent son nom, dans une main ou dans les deux.
func _enflammer_l_arme(arme: Arme) -> void:
	_eteindre_les_flammes_de_l_arme()
	for main: String in ["MainDroite", "MainGauche"]:
		var modele: Node3D = heros.get_node_or_null(
				"Modele/Visuel/Armes/%s/%s" % [main, arme.nom]) as Node3D
		if modele != null:
			_feux_de_l_arme.append(LameArdente.allumer(modele))


func _on_arme_changee(arme: Arme) -> void:
	if _temps_lame > 0.0:
		_enflammer_l_arme(arme)
		_annoncer_la_percee()


func _eteindre_la_lame() -> void:
	_temps_lame = 0.0
	heros.combat().multiplicateur_degats = 1.0
	pouvoirs.allumer_la_lueur(false)
	_eteindre_les_flammes_de_l_arme()
	if _percee_disponible:
		_percee_disponible = false
		_annoncer_la_percee()


func _eteindre_les_flammes_de_l_arme() -> void:
	for feu: LameArdente in _feux_de_l_arme:
		if is_instance_valid(feu):
			feu.eteindre()
	_feux_de_l_arme.clear()


# --- R pendant que la lame brûle : la Percée ---------------------------------------

func _peut_percer() -> bool:
	return _percee_disponible and heros.combat().arme.nom == CombatHeros.NOM_DE_L_EPEE


func _annoncer_la_percee() -> void:
	var est_prete: bool = _peut_percer()
	Evenements.suite_du_pouvoir.emit(PERCEE_NOM if est_prete else "", PERCEE_ICONE if est_prete else "")


func enchainer_le_pouvoir() -> bool:
	if not _peut_percer() or _temps_ruee > 0.0 or heros.est_en_cinematique:
		return false
	_percee_disponible = false
	_annoncer_la_percee()
	_direction_percee = _viser_la_percee()
	_distance_percee = _longueur_de_la_percee()
	_deja_perces.clear()
	_temps_pour_armer = AnimationHeros.DUREE_POUR_ARMER_LA_PERCEE
	heros.armer_une_percee(_direction_percee, _duree_de_l_elan())
	return true


# Même vitesse sur un trajet plus court.
func _duree_de_l_elan() -> float:
	return maxf(0.1, PERCEE_DUREE * _distance_percee / PERCEE_DISTANCE)


# Vers l'ennemi ciblé, sinon vers le plus proche de ceux qui sont presque en
# face, sinon droit devant.
func _viser_la_percee() -> Vector3:
	var ici: Vector3 = heros.global_position
	var devant: Vector3 = a_plat(Vector3.ZERO, heros.direction_regard())
	var cible: Ennemi = heros.cible_verrouillee()
	if cible != null:
		return a_plat(ici, cible.global_position, devant)
	var visee: Vector3 = devant
	var plus_pres: float = INF
	for ennemi: Ennemi in ennemis_autour(ici, PERCEE_DISTANCE + PERCEE_ALLONGE):
		var vers: Vector3 = a_plat(ici, ennemi.global_position, devant)
		var loin: float = ici.distance_to(ennemi.global_position)
		if vers.dot(devant) >= PERCEE_AIDE_A_LA_VISEE and loin < plus_pres:
			plus_pres = loin
			visee = vers
	return visee


# Tout le trajet, ou moins si une grosse bête est sur la route.
func _longueur_de_la_percee() -> float:
	var distance: float = PERCEE_DISTANCE
	for ennemi: Ennemi in _ennemis_devant(PERCEE_DISTANCE + PERCEE_ARRET_DEVANT):
		if ennemi.est_lourde() or ennemi is Boss:
			var loin: float = (ennemi.global_position - heros.global_position).dot(_direction_percee)
			distance = minf(distance, maxf(0.1, loin - PERCEE_ARRET_DEVANT))
	return distance


func _ennemis_devant(longueur: float) -> Array[Ennemi]:
	var liste: Array[Ennemi] = []
	for corps: Node3D in ZonesTouche.ligne(heros.get_world_3d(), heros.global_position,
			_direction_percee, longueur, PERCEE_DEMI_LARGEUR, ZonesTouche.MASQUE_ENNEMIS):
		var ennemi: Ennemi = corps as Ennemi
		if ennemi != null and not ennemi.est_mort:
			liste.append(ennemi)
	return liste


func _avancer_la_percee(delta: float) -> void:
	if GelDeCoup.est_fige(heros):
		return
	if _temps_pour_armer > 0.0:
		_temps_pour_armer -= delta
		if _temps_pour_armer <= 0.0:
			_lancer_l_elan()
	elif _temps_percee > 0.0:
		_temps_percee -= delta
		_laisser_du_feu()
		_transpercer()
		if _temps_percee <= 0.0:
			if _distance_percee < PERCEE_DISTANCE:
				heros.velocity = Vector3.ZERO   # La lame est plantée : il s'arrête net.
			else:
				couper_l_elan()
			_arreter_la_percee()


func _lancer_l_elan() -> void:
	var duree: float = _duree_de_l_elan()
	heros.etre_tire_vers(heros.global_position + _direction_percee * _distance_percee, duree)
	_temps_percee = duree + get_physics_process_delta_time()
	_dernier_feu = Vector3.INF
	_feu_de_la_percee = PerceeDeFeu.lancer(monde(), heros, _direction_percee)
	Rythme.secouer(PERCEE_SECOUSSE * 0.6)
	Sons.jouer("braise_ruee", heros.global_position)
	Sons.jouer("epee")


func _transpercer() -> void:
	for ennemi: Ennemi in _ennemis_devant(PERCEE_ALLONGE):
		if _deja_perces.has(ennemi):
			continue
		_deja_perces.append(ennemi)
		var degats: int = roundi(PERCEE_DEGATS * LAME_BONUS_DE_DEGATS * Partie.bonus_de_l_epee())
		# D'abord le feu : s'il meurt du coup, il passe aussi aux voisins.
		Brulure.enflammer(ennemi, heros.combat())
		# Un peu sur le côté : le héros passe à travers, il ne le traîne pas.
		var vers: Vector3 = a_plat(heros.global_position, ennemi.global_position, _direction_percee)
		pouvoirs.frapper(ennemi, degats, (_direction_percee + vers * 0.6).normalized(),
				PERCEE_RECUL, PERCEE_CHANCELLE)
		PerceeDeFeu.eclater(monde(), ennemi.global_position + Vector3.UP * 1.1, _direction_percee)
		Rythme.secouer(PERCEE_SECOUSSE)
		if _deja_perces.size() == 1:
			GelDeCoup.figer([heros, ennemi], PERCEE_ARRET_IMAGE)


func _arreter_la_percee() -> void:
	_temps_pour_armer = 0.0
	_temps_percee = 0.0
	if is_instance_valid(_feu_de_la_percee):
		_feu_de_la_percee.finir()
	_feu_de_la_percee = null


# --- A : Ruée --------------------------------------------------------------------

func lancer_competence() -> bool:
	if not heros.peut_agir() or heros.est_en_cinematique \
			or _temps_pour_armer > 0.0 or _temps_percee > 0.0:
		return false
	var devant: Vector3 = a_plat(Vector3.ZERO, heros.direction_regard())
	# `etre_tire_vers` le fait glisser comme quand il marche : les murs l'arrêtent.
	heros.etre_tire_vers(heros.global_position + devant * RUEE_DISTANCE, RUEE_DUREE)
	_temps_ruee = RUEE_DUREE
	_dernier_feu = Vector3.INF
	_laisser_du_feu()
	Rythme.secouer(RUEE_SECOUSSE)
	Sons.jouer("braise_ruee", heros.global_position)
	return true


# Un foyer là où il passe vraiment (contre un mur, il glisse ou s'arrête).
func _laisser_du_feu() -> void:
	var ici: Vector3 = heros.global_position
	if _dernier_feu != Vector3.INF and ici.distance_to(_dernier_feu) < RUEE_ECART_ENTRE_FEUX:
		return
	_dernier_feu = ici
	FeuAuSol.poser(monde(), ici, heros.combat())


# --- V : Brasier -----------------------------------------------------------------

func lancer_ultime() -> void:
	heros.jouer_le_geste_du_sort()
	pouvoirs.allumer_la_lueur(true)
	if not await attendre(BRASIER_AVANT_L_EXPLOSION):
		return
	if _temps_lame <= 0.0:
		pouvoirs.allumer_la_lueur(false)
	if heros.est_mort:
		return
	var centre: Vector3 = heros.global_position
	ExplosionDeFeu.lancer(monde(), centre, BRASIER_RAYON)
	Rythme.secouer(BRASIER_SECOUSSE)
	Sons.jouer("braise_brasier", centre, 3.0)
	for ennemi: Ennemi in ennemis_autour(centre, BRASIER_RAYON):
		# D'abord le feu : s'il meurt du coup, il passe aussi aux voisins.
		Brulure.enflammer(ennemi, heros.combat())
		if ennemi.est_lourde() or ennemi is Boss:
			pouvoirs.frapper(ennemi, BRASIER_DEGATS_LOURDS)
			ennemi.faire_chanceler(Vector3.ZERO)
		else:
			pouvoirs.frapper(ennemi, BRASIER_DEGATS, a_plat(centre, ennemi.global_position),
					BRASIER_RECUL, BRASIER_SONNE, BRASIER_HAUTEUR_PROJECTION, BRASIER_DUREE_PROJECTION)

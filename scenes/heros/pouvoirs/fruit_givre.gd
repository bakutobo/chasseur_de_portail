extends PouvoirFruit
## Le Fruit de Givre (bleu glacier) : le héros immobilise, puis il brise.
##
##   - Passif « Engelure » : chaque coup refroidit l'ennemi (il ralentit). Le
##     3e coup du combo le prend dans la glace. Le coup suivant BRISE la glace
##     et fait double dégâts. Une grosse bête ne gèle pas : elle ralentit.
##   - R « Lance de glace » : une lance se forme, file tout droit, traverse les
##     ennemis et les gèle. Elle casse contre un mur ou une grosse bête.
##   - A « Muraille » : un mur de glace sort du sol devant le héros et repousse
##     ceux qui étaient là. A encore une fois : il explose vers l'avant.
##   - V « Grand Froid » : le sol gèle tout autour, les ennemis proches sont pris
##     dans la glace, puis tout casse d'un coup.
##
## Ce que le froid fait à un ennemi est dans `scenes/effets/givre/gel.gd`.

## Engelure.
const ENGELURE_GEL: float = 1.6
const BRIS_RECUL: float = 6.0
const BRIS_CHANCELLE: float = 0.7
const BRIS_SECOUSSE: float = 0.4

## Lance de glace.
const LANCE_DEGATS: int = 4
const LANCE_GEL: float = 2.0
const LANCE_RECUL_LOURDE: float = 3.0
## Sans ennemi ciblé, elle se tourne vers celui qui est presque en face (cosinus).
const LANCE_AIDE_A_LA_VISEE: float = 0.9
const LANCE_SECOUSSE: float = 0.3

## Muraille.
const MUR_DEVANT: float = 2.4
const MUR_DEGATS: int = 1
const MUR_RECUL: float = 11.0
const MUR_SECOUSSE: float = 0.45
const ECLATS_NOM: String = "Éclats"
const ECLATS_ICONE: String = "res://assets/textures/pouvoirs/givre_eclats.png"
const ECLATS_PORTEE: float = 7.5
const ECLATS_DEGATS: int = 4
const ECLATS_RECUL: float = 9.0
const ECLATS_CHANCELLE: float = 0.8
const ECLATS_SECOUSSE: float = 0.6

## Grand Froid.
const FROID_AVANT: float = 0.18
const FROID_GEL: float = 2.2
const FROID_DEGATS: int = 6
const FROID_DEGATS_LOURDS: int = 7
const FROID_RECUL: float = 7.0
const FROID_SECOUSSE: float = 0.9

var _mur: MurDeGlace = null


func _commencer() -> void:
	Givre.preparer()   # Maintenant : le premier froid ne ralentira pas le jeu.
	Givre.prechauffer(heros.camera())
	Evenements.zone_changee.connect(_ranger_le_mur)


func _finir() -> void:
	if _mur != null:
		_mur.fondre()
	for gel: Node in get_tree().get_nodes_in_group(Gel.GROUPE):
		(gel as Gel).eteindre()


# --- Passif : Engelure ----------------------------------------------------------

func _quand_le_heros_frappe(coup: Coup, cible: Ennemi) -> void:
	if Gel.est_gele(cible):
		_briser(cible, coup)
	elif heros.combat().numero_coup == CombatHeros.NOMBRE_DE_COUPS:
		Gel.geler(cible, ENGELURE_GEL)
	else:
		Gel.refroidir(cible)


# La glace casse : le coup compte deux fois.
func _briser(cible: Ennemi, coup: Coup) -> void:
	var sens: Vector3 = coup.direction
	if sens.is_zero_approx():
		sens = a_plat(heros.global_position, cible.global_position)
	Gel.briser(cible, sens * 6.0)
	pouvoirs.frapper(cible, coup.degats, sens, BRIS_RECUL, BRIS_CHANCELLE)
	Rythme.secouer(BRIS_SECOUSSE)


# --- R : Lance de glace ------------------------------------------------------------

func lancer_pouvoir() -> void:
	heros.jouer_le_geste_du_sort()
	Sons.jouer("givre_forme", heros.global_position)
	var lance: LanceDeGlace = LanceDeGlace.lancer(monde(), heros, _viser())
	lance.touche.connect(_quand_la_lance_touche.bind(lance))


# Vers l'ennemi ciblé, sinon vers le plus proche de ceux qui sont presque en
# face, sinon droit devant.
func _viser() -> Vector3:
	var ici: Vector3 = heros.global_position
	var devant: Vector3 = a_plat(Vector3.ZERO, heros.direction_regard())
	var cible: Ennemi = heros.cible_verrouillee()
	if cible != null:
		return a_plat(ici, cible.global_position, devant)
	var visee: Vector3 = devant
	var plus_pres: float = INF
	for ennemi: Ennemi in ennemis_autour(ici, LanceDeGlace.PORTEE):
		var vers: Vector3 = a_plat(ici, ennemi.global_position, devant)
		var loin: float = ici.distance_to(ennemi.global_position)
		if vers.dot(devant) >= LANCE_AIDE_A_LA_VISEE and loin < plus_pres:
			plus_pres = loin
			visee = vers
	return visee


func _quand_la_lance_touche(ennemi: Ennemi, lance: LanceDeGlace) -> void:
	if not est_actif:
		return
	var est_lourde: bool = ennemi.est_lourde() or ennemi is Boss
	pouvoirs.frapper(ennemi, LANCE_DEGATS, -lance.global_basis.z, LANCE_RECUL_LOURDE if est_lourde else 0.0)
	Gel.geler(ennemi, LANCE_GEL, true)
	Rythme.secouer(LANCE_SECOUSSE)


# --- A : Muraille, puis Éclats ---------------------------------------------------

func lancer_competence() -> bool:
	if not heros.peut_agir() or heros.est_en_cinematique:
		return false
	if _mur == null:
		_dresser_le_mur()
		return false   # La recharge commence quand le mur tombe.
	_faire_exploser_le_mur()
	return true


func _dresser_le_mur() -> void:
	heros.jouer_le_geste_du_sort()
	var devant: Vector3 = a_plat(Vector3.ZERO, heros.direction_regard())
	var ou: Vector3 = heros.global_position + devant * MUR_DEVANT
	# Ceux qui sont à cet endroit sont poussés du bon côté.
	for ennemi: Ennemi in _ennemis_devant(heros.global_position, devant, MUR_DEVANT + 0.9):
		pouvoirs.frapper(ennemi, MUR_DEGATS, devant, MUR_RECUL)
		Gel.refroidir(ennemi)
	_mur = MurDeGlace.dresser(monde(), ou, devant)
	_mur.tombe.connect(_quand_le_mur_tombe)
	Rythme.secouer(MUR_SECOUSSE)
	Sons.jouer("givre_muraille", ou)
	Evenements.suite_de_la_competence.emit(ECLATS_NOM, ECLATS_ICONE)


func _faire_exploser_le_mur() -> void:
	heros.jouer_le_geste_du_sort()
	var ou: Vector3 = _mur.global_position
	var devant: Vector3 = _mur.direction
	_mur.exploser()
	for ennemi: Ennemi in _ennemis_devant(ou, devant, ECLATS_PORTEE):
		var etait_gele: bool = Gel.briser(ennemi, devant * 6.0)
		pouvoirs.frapper(ennemi, ECLATS_DEGATS * (2 if etait_gele else 1), devant, ECLATS_RECUL, ECLATS_CHANCELLE)
		Gel.refroidir(ennemi)
	Rythme.secouer(ECLATS_SECOUSSE)
	Sons.jouer("givre_brise", ou, 3.0)


func _quand_le_mur_tombe() -> void:
	_mur = null
	Evenements.suite_de_la_competence.emit("", "")


# Le mur ne suit pas le héros dans une autre zone.
func _ranger_le_mur(_zone: Node3D) -> void:
	if _mur != null:
		_mur.queue_free()


func _ennemis_devant(depart: Vector3, devant: Vector3, longueur: float) -> Array[Ennemi]:
	var liste: Array[Ennemi] = []
	for corps: Node3D in ZonesTouche.ligne(heros.get_world_3d(), depart, devant, longueur,
			Cristaux.LARGEUR_DU_MUR * 0.5, ZonesTouche.MASQUE_ENNEMIS):
		var ennemi: Ennemi = corps as Ennemi
		if ennemi != null and not ennemi.est_mort:
			liste.append(ennemi)
	return liste


# --- V : Grand Froid ---------------------------------------------------------------

func lancer_ultime() -> void:
	heros.jouer_le_geste_du_sort()
	pouvoirs.allumer_la_lueur(true)
	var tient: bool = await attendre(FROID_AVANT)
	pouvoirs.allumer_la_lueur(false)
	if not tient or heros.est_mort:
		return
	var centre: Vector3 = heros.global_position
	var froid: GrandFroid = GrandFroid.lancer(monde(), centre)
	Rythme.secouer(FROID_SECOUSSE)
	Sons.jouer("givre_grand_froid", centre, 3.0)
	var pris: Array[Ennemi] = ennemis_autour(centre, GrandFroid.RAYON)
	for ennemi: Ennemi in pris:
		# Le givre court : les plus loin gèlent un peu après.
		var loin: float = a_distance(centre, ennemi) / GrandFroid.RAYON
		_geler_plus_tard(ennemi, loin * GrandFroid.DUREE_DE_LA_COURSE * 0.8)
	await attendre(GrandFroid.DUREE_DE_LA_COURSE + FROID_GEL)
	if is_instance_valid(froid):
		froid.casser()
	Rythme.secouer(FROID_SECOUSSE * 0.8)
	Sons.jouer("givre_brise", centre, 4.0)
	if not est_actif:
		return
	for ennemi: Ennemi in pris:
		if is_instance_valid(ennemi) and not ennemi.est_mort and not ennemi.est_absente:
			_achever(ennemi, a_plat(centre, ennemi.global_position))


func a_distance(centre: Vector3, ennemi: Ennemi) -> float:
	return Vector2(ennemi.global_position.x - centre.x, ennemi.global_position.z - centre.z).length()


func _geler_plus_tard(ennemi: Ennemi, retard: float) -> void:
	if not await attendre(retard + 0.02):
		return
	if is_instance_valid(ennemi) and not ennemi.est_mort:
		Gel.geler(ennemi, GrandFroid.DUREE_DE_LA_COURSE + FROID_GEL + 0.3, true)


func _achever(ennemi: Ennemi, dehors: Vector3) -> void:
	if Gel.briser(ennemi, dehors * 4.0):
		pouvoirs.frapper(ennemi, FROID_DEGATS, dehors, FROID_RECUL, BRIS_CHANCELLE)
	elif ennemi.est_lourde() or ennemi is Boss:
		pouvoirs.frapper(ennemi, FROID_DEGATS_LOURDS)
		ennemi.faire_chanceler(Vector3.ZERO)

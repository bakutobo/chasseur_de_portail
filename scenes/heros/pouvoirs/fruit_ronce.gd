extends PouvoirFruit
## Le Fruit de Ronce (cramoisi) : la forêt obéit au héros, et elle a soif. Les
## racines tiennent, les branches transpercent, et ce qu'elles boivent le soigne.
##
##   - Passif « Sève volée » : le 3e coup du combo fait sortir des racines sous
##     l'ennemi. Elles lui prennent les jambes (il ralentit) et boivent sa force.
##   - R « Branche vorace » : des branches grosses comme des troncs crèvent le
##     sol, filent droit devant et transpercent tout. Elles s'arrêtent sur un
##     mur ou une grosse bête.
##   - A « Étreinte » : des racines s'enroulent autour d'un ennemi, même loin, et
##     le tiennent. A encore une fois : « Empaler », des pieux sortent de terre.
##   - V « Forêt vivante » : des racines géantes et des arbres jaillissent tout
##     autour. Les ennemis sont tenus, bus, puis empalés.
##
## Une grosse bête (Colosse, boss) n'est pas immobilisée : elle ralentit.
## Le bois est dans `scenes/effets/ronce_vivante/`.

## Sève volée : ce que rend une gorgée au héros (points de vie).
const SOIN_PAR_GORGEE: int = 1
const PASSIF_DUREE: float = 3.0

## Branche vorace.
const BRANCHE_DEVANT: float = 0.7
const BRANCHE_DEGATS: int = 3
const BRANCHE_TIENT: float = 1.6
const BRANCHE_SOIN: int = 3
const BRANCHE_RECUL_LOURDE: float = 3.0
const BRANCHE_SECOUSSE: float = 0.55
## Sans ennemi ciblé, elle se tourne vers celui qui est presque en face (cosinus).
const BRANCHE_AIDE_A_LA_VISEE: float = 0.9

## Étreinte, puis Empaler.
const ETREINTE_PORTEE: float = 13.0
const ETREINTE_DEGATS: int = 1
const ETREINTE_TIENT: float = 3.5
## « Devant le héros » : à moins de 60° de son regard (cos 60° = 0,5).
const ETREINTE_COSINUS_DEVANT: float = 0.5
const EMPALER_NOM: String = "Empaler"
const EMPALER_ICONE: String = "res://assets/textures/pouvoirs/ronce_empaler.png"
const EMPALER_DEGATS: int = 5
const EMPALER_DEGATS_AUTOUR: int = 2
const EMPALER_RAYON: float = 2.2
const EMPALER_SOIN: int = 5
const EMPALER_HAUTEUR: float = 1.5
## Il reste en l'air le temps des pieux, et retombe quand ils sèchent.
const EMPALER_VOL: float = 1.1
const EMPALER_SONNE: float = 1.0
const EMPALER_SECOUSSE: float = 0.7
const PIEUX_DUREE: float = 1.1

## Forêt vivante.
const FORET_AVANT: float = 0.2
const FORET_DEGATS: int = 2
const FORET_FESTIN: float = 2.0
const FORET_DEGATS_A_LA_FIN: int = 5
const FORET_SOIN: int = 5
const FORET_SOIN_MAX: int = 30
const FORET_PIEUX_MAX: int = 8
const FORET_SECOUSSE: float = 1.0

var _prise: Etreinte = null


func _commencer() -> void:
	RonceVivante.preparer()   # Maintenant : la première attaque ne ralentira pas le jeu.
	RonceVivante.prechauffer(heros.camera())


func _finir() -> void:
	for prise: Node in get_tree().get_nodes_in_group(Etreinte.GROUPE):
		(prise as Etreinte).lacher()


# --- Boire ------------------------------------------------------------------------

# Des racines prennent cet ennemi ; chaque gorgée rend un peu de vie au héros.
func _enlacer(ennemi: Ennemi, duree: float, jusqu_ou: float = Etreinte.AUX_EPAULES) -> Etreinte:
	var prise: Etreinte = Etreinte.enlacer(ennemi, duree, heros.combat(), jusqu_ou)
	if prise != null and not prise.boit.is_connected(_quand_elle_boit):
		prise.boit.connect(_quand_elle_boit)
	return prise


func _quand_elle_boit(ennemi: Ennemi) -> void:
	if est_actif:
		_boire(ennemi, SOIN_PAR_GORGEE)


# La force volée à l'ennemi vole jusqu'au héros et le soigne.
func _boire(ennemi: Ennemi, soin: int) -> void:
	FiletDeSeve.couler(monde(), ennemi.global_position + Vector3.UP * 1.1, heros)
	Sons.jouer("ronce_seve", ennemi.global_position, -9.0)
	if not await attendre(FiletDeSeve.DUREE * 0.8) or heros.est_mort:
		return
	heros.soigner(soin)


# --- Passif : Sève volée --------------------------------------------------------------

func _quand_le_heros_frappe(_coup: Coup, cible: Ennemi) -> void:
	if heros.combat().numero_coup == CombatHeros.NOMBRE_DE_COUPS and not cible.est_mort:
		_enlacer(cible, PASSIF_DUREE, Etreinte.AUX_JAMBES)
		Sons.jouer("ronce_etreinte", cible.global_position, -5.0)


# --- R : Branche vorace ------------------------------------------------------------------

func lancer_pouvoir() -> void:
	heros.jouer_le_geste_du_sort()
	var vers: Vector3 = _viser()
	var branche: BrancheVorace = BrancheVorace.lancer(monde(), heros.global_position + vers * BRANCHE_DEVANT, vers)
	branche.touche.connect(_quand_la_branche_transperce.bind(vers))
	Rythme.secouer(BRANCHE_SECOUSSE)


# Vers l'ennemi ciblé, sinon vers le plus proche de ceux qui sont presque en
# face, sinon droit devant.
func _viser() -> Vector3:
	var ici: Vector3 = heros.global_position
	var devant: Vector3 = a_plat(Vector3.ZERO, heros.direction_regard())
	var cible: Ennemi = heros.cible_verrouillee()
	if cible != null:
		return a_plat(ici, cible.global_position, devant)
	var proche: Ennemi = _le_plus_proche(BrancheVorace.PORTEE, BRANCHE_AIDE_A_LA_VISEE)
	return a_plat(ici, proche.global_position, devant) if proche != null else devant


# L'ennemi le plus proche parmi ceux que le héros a devant lui, ou null.
func _le_plus_proche(portee: float, cosinus: float) -> Ennemi:
	var ici: Vector3 = heros.global_position
	var devant: Vector3 = a_plat(Vector3.ZERO, heros.direction_regard())
	var trouve: Ennemi = null
	var plus_pres: float = INF
	for ennemi: Ennemi in ennemis_autour(ici, portee):
		var loin: float = ici.distance_to(ennemi.global_position)
		if loin < plus_pres and a_plat(ici, ennemi.global_position, devant).dot(devant) >= cosinus:
			plus_pres = loin
			trouve = ennemi
	return trouve


func _quand_la_branche_transperce(ennemi: Ennemi, vers: Vector3) -> void:
	if not est_actif:
		return
	var est_lourde: bool = not Etreinte.peut_tenir(ennemi)
	pouvoirs.frapper(ennemi, BRANCHE_DEGATS, vers, BRANCHE_RECUL_LOURDE if est_lourde else 0.0)
	Sons.jouer("ronce_perce", ennemi.global_position)
	_enlacer(ennemi, BRANCHE_TIENT)
	_boire(ennemi, BRANCHE_SOIN)


# --- A : Étreinte, puis Empaler --------------------------------------------------------------

func lancer_competence() -> bool:
	if not heros.peut_agir() or heros.est_en_cinematique:
		return false
	if _prise != null:
		_empaler_la_proie()
	else:
		_etreindre()
	return false      # La recharge commence quand la prise est finie.


func _etreindre() -> void:
	var cible: Ennemi = heros.cible_verrouillee()
	if cible == null or cible.est_mort or cible.global_position.distance_to(heros.global_position) > ETREINTE_PORTEE:
		cible = _le_plus_proche(ETREINTE_PORTEE, ETREINTE_COSINUS_DEVANT)
	if cible == null:
		return
	heros.jouer_le_geste_du_sort()
	pouvoirs.frapper(cible, ETREINTE_DEGATS)
	Sons.jouer("ronce_etreinte", cible.global_position)
	Rythme.secouer(0.3)
	_prise = _enlacer(cible, ETREINTE_TIENT)
	if _prise == null:
		pouvoirs.recharger_la_competence()      # Il est mort du premier coup.
		return
	_prise.finie.connect(_quand_la_prise_est_finie)
	Evenements.suite_de_la_competence.emit(EMPALER_NOM, EMPALER_ICONE)


func _quand_la_prise_est_finie() -> void:
	_prise = null
	Evenements.suite_de_la_competence.emit("", "")
	if est_actif:
		pouvoirs.recharger_la_competence()


func _empaler_la_proie() -> void:
	heros.jouer_le_geste_du_sort()
	var proie: Ennemi = _prise.get_parent() as Ennemi
	_prise.lacher()
	var ou: Vector3 = proie.global_position
	for autre: Ennemi in ennemis_autour(ou, EMPALER_RAYON):
		if autre != proie:
			pouvoirs.frapper(autre, EMPALER_DEGATS_AUTOUR, a_plat(ou, autre.global_position), 5.0, 0.4)
	_empaler(proie, EMPALER_DEGATS)
	_boire(proie, EMPALER_SOIN)
	Rythme.secouer(EMPALER_SECOUSSE)


# Des pieux jaillissent sous un ennemi et le soulèvent. Un colosse chancelle.
func _empaler(ennemi: Ennemi, degats: int) -> void:
	var ou: Vector3 = ennemi.global_position
	var est_lourde: bool = not Etreinte.peut_tenir(ennemi)
	var pieux: BoisVivant = BoisVivant.planter(monde(), ou, BoisVivant.PIEUX, randi())
	pieux.scale = Vector3.ONE * (1.35 if est_lourde else 1.0)
	pieux.rotation.y = randf() * TAU
	pieux.jaillir(0.14)
	pieux.boire(true)
	RonceVivante.eclairer(pieux, ou + Vector3(0.0, 2.2, 0.0) + a_plat(ou, heros.global_position) * 1.4, 2.4, 6.0, PIEUX_DUREE + 0.5)
	RonceVivante.crever_le_sol(monde(), ou, 1.0, 1.3)
	RonceVivante.casser_du_bois(monde(), ou + Vector3.UP * 1.1, 22)
	Sons.jouer("ronce_perce", ou, 3.0)
	get_tree().create_timer(PIEUX_DUREE, false).timeout.connect(pieux.secher.bind(0.7))
	if est_lourde:
		pouvoirs.frapper(ennemi, degats)
		ennemi.faire_chanceler(Vector3.ZERO)
	else:
		pouvoirs.frapper(ennemi, degats, Vector3.ZERO, 0.0, EMPALER_SONNE, EMPALER_HAUTEUR, EMPALER_VOL)


# --- V : Forêt vivante -----------------------------------------------------------------------

func lancer_ultime() -> void:
	heros.jouer_le_geste_du_sort()
	pouvoirs.allumer_la_lueur(true)
	if not await attendre(FORET_AVANT) or heros.est_mort:
		pouvoirs.allumer_la_lueur(false)
		return
	var centre: Vector3 = heros.global_position
	var foret: ForetVivante = ForetVivante.lancer(monde(), centre, a_plat(Vector3.ZERO, heros.direction_regard()))
	Rythme.secouer(FORET_SECOUSSE)
	Sons.jouer("ronce_foret", centre, 3.0)
	var pris: Array[Ennemi] = ennemis_autour(centre, ForetVivante.RAYON)
	for ennemi: Ennemi in pris:
		# Les racines courent : les plus loin sont pris un peu après.
		var loin: float = centre.distance_to(ennemi.global_position) / ForetVivante.RAYON
		_prendre_plus_tard(ennemi, loin * ForetVivante.DUREE_DE_LA_COURSE)
	await attendre(ForetVivante.DUREE_DE_LA_COURSE + 0.35)
	if is_instance_valid(foret) and not pris.is_empty():
		foret.boire(FORET_FESTIN)
	await attendre(FORET_FESTIN)
	pouvoirs.allumer_la_lueur(false)
	if est_actif and not heros.est_mort:
		_achever(pris)
	await attendre(0.45)
	if is_instance_valid(foret):
		foret.secher()
		Sons.jouer("ronce_fane", centre, 2.0)


func _prendre_plus_tard(ennemi: Ennemi, retard: float) -> void:
	if not await attendre(retard + 0.02):
		return
	if is_instance_valid(ennemi) and not ennemi.est_mort and not ennemi.est_absente:
		pouvoirs.frapper(ennemi, FORET_DEGATS)
		_enlacer(ennemi, ForetVivante.DUREE_DE_LA_COURSE + FORET_FESTIN + 0.6 - retard)


func _achever(pris: Array[Ennemi]) -> void:
	var vivants: Array[Ennemi] = []
	for ennemi: Variant in pris:
		if is_instance_valid(ennemi) and not ennemi.est_mort and not ennemi.est_absente:
			vivants.append(ennemi)
	var soin: int = mini(FORET_SOIN, FORET_SOIN_MAX / maxi(1, vivants.size()))
	for i: int in vivants.size():
		var prise: Etreinte = Etreinte.sur(vivants[i])
		if prise != null:
			prise.lacher()
		if i < FORET_PIEUX_MAX:
			_empaler(vivants[i], FORET_DEGATS_A_LA_FIN)
			_boire(vivants[i], soin)
		else:
			pouvoirs.frapper(vivants[i], FORET_DEGATS_A_LA_FIN)
	if not vivants.is_empty():
		Rythme.secouer(FORET_SECOUSSE * 0.8)

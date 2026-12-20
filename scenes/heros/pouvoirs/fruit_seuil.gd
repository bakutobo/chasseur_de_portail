extends PouvoirFruit
## Le Fruit du Seuil (bleu) : le héros joue avec les portails.
##
##   - Passif « Pas de faille » : l'esquive va un peu plus loin et laisse une
##     faille au sol ; les ennemis qui la traversent sont ralentis.
##   - R « Passage » : le héros passe par un petit portail et ressort dans le
##     dos de l'ennemi qu'il cible (sans cible : quelques mètres devant). Son
##     coup suivant fait double dégâts.
##   - A « Ancre » : un premier appui pose une ancre (un petit portail) au sol.
##     Un second appui ramène le héros dessus, même au milieu d'une attaque.
##   - V « Effondrement » : un portail s'ouvre sous les ennemis proches. Ils
##     tombent dedans, puis retombent du ciel une seconde plus tard, sonnés.
##     Les grosses bêtes (Colosse, boss) sont trop lourdes : elles chancellent.

## La couche `monde` (murs, sol) : le Passage ne traverse pas les murs.
const MASQUE_MONDE: int = 1

## Pas de faille.
const ESQUIVE_PLUS_LONGUE: float = 1.3

## Passage.
const PASSAGE_PORTEE: float = 7.0
const PASSAGE_DISTANCE_DANS_LE_DOS: float = 1.8
const PASSAGE_MARGE_DU_MUR: float = 0.7
const PASSAGE_RAYON_DU_PORTAIL: float = 0.75
const PASSAGE_DUREE_DU_PORTAIL: float = 0.45
const PASSAGE_BONUS_DE_DEGATS: float = 2.0

## Ancre.
const ANCRE_RAYON: float = 0.4
## Une ancre oubliée se referme toute seule.
const ANCRE_DUREE_DE_VIE: float = 25.0

## Effondrement.
const EFFONDREMENT_RAYON: float = 7.0
const EFFONDREMENT_RAYON_DU_TROU: float = 0.9
const EFFONDREMENT_AVANT_LA_CHUTE: float = 0.3
const EFFONDREMENT_ABSENCE: float = 1.0
const EFFONDREMENT_HAUTEUR: float = 7.0
const EFFONDREMENT_DEGATS: int = 5
const EFFONDREMENT_SONNE: float = 1.8
const EFFONDREMENT_DEGATS_LOURDS: int = 6
const EFFONDREMENT_SECOUSSE: float = 0.8

var _ancre: Portail = null
var _temps_ancre: float = 0.0


func _commencer() -> void:
	heros.multiplicateur_esquive = ESQUIVE_PLUS_LONGUE


func _finir() -> void:
	heros.multiplicateur_esquive = 1.0
	pouvoirs.allumer_la_lueur(false)
	_lever_l_ancre()


func _physics_process(delta: float) -> void:
	if not est_actif:
		return
	# Le double coup du Passage : la lueur reste tant qu'il n'est pas donné.
	if heros.combat().bonus_prochain_geste <= 1.0:
		pouvoirs.allumer_la_lueur(false)
	if _ancre != null:
		_temps_ancre -= delta
		if _temps_ancre <= 0.0:
			_lever_l_ancre()


# --- Passif : Pas de faille ---------------------------------------------------

func _quand_le_heros_esquive() -> void:
	var depart: Vector3 = heros.global_position
	if not await attendre(Heros.DUREE_ESQUIVE * 0.9):
		return
	FailleAuSol.creer(monde(), depart, heros.global_position, couleur)


# --- R : Passage ------------------------------------------------------------

func lancer_pouvoir() -> void:
	var depart: Vector3 = heros.global_position
	var regard: Vector3 = heros.direction_regard()
	var arrivee: Vector3 = depart + regard * PASSAGE_PORTEE
	var origine_du_trajet: Vector3 = depart

	var cible: Ennemi = heros.cible_verrouillee()
	if cible != null:
		# Dans le dos de la cible, tourné vers elle.
		var dos: Vector3 = -cible.direction_regard()
		arrivee = cible.global_position + dos * PASSAGE_DISTANCE_DANS_LE_DOS
		arrivee.y = depart.y
		regard = cible.global_position - arrivee
		origine_du_trajet = cible.global_position

	# Un mur sur le trajet ? On s'arrête juste devant.
	var hauteur: Vector3 = Vector3.UP * 1.0
	var rayon := PhysicsRayQueryParameters3D.create(
			origine_du_trajet + hauteur, arrivee + hauteur, MASQUE_MONDE)
	var touche: Dictionary = heros.get_world_3d().direct_space_state.intersect_ray(rayon)
	if not touche.is_empty():
		var vers_l_arrivee: Vector3 = (arrivee - origine_du_trajet).normalized()
		arrivee = touche["position"] - hauteur - vers_l_arrivee * PASSAGE_MARGE_DU_MUR

	ouvrir_un_portail(depart, PASSAGE_RAYON_DU_PORTAIL, PASSAGE_DUREE_DU_PORTAIL)
	heros.teleporter(arrivee, regard)
	ouvrir_un_portail(arrivee, PASSAGE_RAYON_DU_PORTAIL, PASSAGE_DUREE_DU_PORTAIL)
	heros.combat().bonus_prochain_geste = PASSAGE_BONUS_DE_DEGATS
	pouvoirs.allumer_la_lueur(true)
	Sons.jouer("portail_entree", null, -8.0)


# --- A : Ancre --------------------------------------------------------------

func lancer_competence() -> bool:
	if _ancre == null:
		_poser_l_ancre()
		return false   # Poser l'ancre ne coûte rien : c'est le retour qui compte.
	var depart: Vector3 = heros.global_position
	var arrivee: Vector3 = _ancre.global_position
	heros.combat().annuler_attaque()
	ouvrir_un_portail(depart, PASSAGE_RAYON_DU_PORTAIL, PASSAGE_DUREE_DU_PORTAIL)
	heros.teleporter(arrivee, heros.direction_regard())
	_ancre.pulser()
	_lever_l_ancre()
	Sons.jouer("portail_entree", null, -8.0)
	return true


func _poser_l_ancre() -> void:
	_ancre = ouvrir_un_portail(heros.global_position, ANCRE_RAYON, 0.0)
	_temps_ancre = ANCRE_DUREE_DE_VIE
	Sons.jouer("cibler", null, -4.0)
	Evenements.ancre_posee.emit(true)


func _lever_l_ancre() -> void:
	if _ancre == null:
		return
	refermer_plus_tard(_ancre, 0.05)
	_ancre = null
	Evenements.ancre_posee.emit(false)


# --- V : Effondrement -------------------------------------------------------

func lancer_ultime() -> void:
	heros.jouer_le_geste_du_sort()
	Rythme.secouer(EFFONDREMENT_SECOUSSE)
	Sons.jouer("portail_ouverture", heros.global_position, 2.0)
	OndeAuSol.lancer(monde(), heros.global_position, couleur, EFFONDREMENT_RAYON, 0.8)
	for ennemi: Ennemi in ennemis_autour(heros.global_position, EFFONDREMENT_RAYON):
		_ouvrir_sous(ennemi)


func _ouvrir_sous(ennemi: Ennemi) -> void:
	var sol: Vector3 = ennemi.global_position
	var trou: Portail = ouvrir_un_portail(sol + Vector3.UP * 0.02, EFFONDREMENT_RAYON_DU_TROU,
			EFFONDREMENT_AVANT_LA_CHUTE + 0.6, true, 0.25)
	if not await attendre(EFFONDREMENT_AVANT_LA_CHUTE):
		return
	if not is_instance_valid(ennemi) or ennemi.est_mort:
		return
	trou.pulser()
	if ennemi.est_lourde() or ennemi is Boss:
		# Trop lourde pour tomber : le sol se dérobe, elle chancelle.
		pouvoirs.frapper(ennemi, EFFONDREMENT_DEGATS_LOURDS)
		ennemi.faire_chanceler(Vector3.ZERO)
		return
	var atterrissage: Coup = Coup.new()
	atterrissage.degats = EFFONDREMENT_DEGATS
	atterrissage.etourdissement = EFFONDREMENT_SONNE
	ennemi.tomber_dans_un_portail(EFFONDREMENT_ABSENCE, EFFONDREMENT_HAUTEUR, atterrissage)
	# Le portail du ciel, d'où elle retombe.
	if not await attendre(Ennemi.DUREE_ENFONCEMENT + EFFONDREMENT_ABSENCE - 0.3):
		return
	ouvrir_un_portail(sol + Vector3.UP * EFFONDREMENT_HAUTEUR, EFFONDREMENT_RAYON_DU_TROU,
			0.7, true, 0.25)

extends PouvoirFruit
## Le Fruit d'Écho (or) : les coups du héros résonnent et reviennent.
##
##   - Passif « Réplique » : le dernier coup de chaque combo (le 3e) se répète
##     tout seul une demi-seconde plus tard.
##   - R « Résonance » : pendant quelques secondes, chaque coup du héros est
##     répété un instant plus tard, à moitié de sa force.
##   - A « Double » : un fantôme doré du héros reste sur place et rejoue ses
##     trois derniers coups (mêmes gestes, sur ce qui est devant lui).
##   - V « Glas » : le héros frappe le sol ; une onde fait chanceler tous les
##     ennemis proches, puis tous ses coups récents reviennent d'un seul coup.

## Réplique.
const REPLIQUE_RETARD: float = 0.5
const REPLIQUE_PART_DES_DEGATS: float = 0.7

## Résonance.
const RESONANCE_DUREE: float = 7.0
const RESONANCE_RETARD: float = 0.22
const RESONANCE_PART_DES_DEGATS: float = 0.5

## Double.
const DOUBLE_NOMBRE_DE_COUPS: int = 3

## Glas.
const GLAS_RAYON: float = 8.0
const GLAS_DEGATS: int = 2
const GLAS_RECUL: float = 6.0
const GLAS_ATTENTE_AVANT_LE_RETOUR: float = 0.45
## Les coups « récents » : ceux des dernières secondes, pas plus de tant.
const GLAS_MEMOIRE: float = 10.0
const GLAS_COUPS_MAX: int = 10
const GLAS_ECART_ENTRE_DEUX_COUPS: float = 0.06
const GLAS_SECOUSSE: float = 1.0

var _temps_resonance: float = 0.0
## Les derniers gestes du héros (pour le Double) : animation, durée, moment
## de la touche, dégâts.
var _derniers_gestes: Array[Dictionary] = []
## Les derniers coups qui ont touché (pour le Glas) : fiche, cible, moment.
var _derniers_coups: Array[Dictionary] = []


func _commencer() -> void:
	heros.combat().attaque_commencee.connect(_on_attaque_commencee)


func _finir() -> void:
	heros.combat().attaque_commencee.disconnect(_on_attaque_commencee)
	pouvoirs.allumer_la_lueur(false)


func _physics_process(delta: float) -> void:
	if not est_actif:
		return
	if _temps_resonance > 0.0:
		_temps_resonance -= delta
		if _temps_resonance <= 0.0:
			pouvoirs.allumer_la_lueur(false)


# Chaque coup normal du héros : Réplique, Résonance, et la mémoire du Glas.
func _quand_le_heros_frappe(coup: Coup, cible: Ennemi) -> void:
	_derniers_coups.append({"degats": coup.degats, "direction": coup.direction,
			"cible": cible, "moment": Time.get_ticks_msec() / 1000.0})
	if _derniers_coups.size() > GLAS_COUPS_MAX:
		_derniers_coups.pop_front()
	if heros.combat().numero_coup == CombatHeros.NOMBRE_DE_COUPS:
		_rejouer_plus_tard(coup, cible, REPLIQUE_RETARD, REPLIQUE_PART_DES_DEGATS)
	if _temps_resonance > 0.0:
		_rejouer_plus_tard(coup, cible, RESONANCE_RETARD, RESONANCE_PART_DES_DEGATS)


# On retient chaque geste (pour que le Double puisse le rejouer).
func _on_attaque_commencee(_direction: Vector3) -> void:
	var combat: CombatHeros = heros.combat()
	var geste: CoupArme = combat.coup_en_cours()
	if geste == null:
		return
	_derniers_gestes.append({"animation": geste.animation, "duree": geste.duree,
			"moment_touche": geste.moment_touche,
			"degats": roundi((combat.arme.degats + combat.force - 1) * geste.multiplicateur_degats)})
	if _derniers_gestes.size() > DOUBLE_NOMBRE_DE_COUPS:
		_derniers_gestes.pop_front()


# --- R : Résonance -------------------------------------------------------------

func lancer_pouvoir() -> void:
	_temps_resonance = RESONANCE_DUREE
	pouvoirs.allumer_la_lueur(true)
	Sons.jouer("cibler", null, 4.0)


# --- A : Double -------------------------------------------------------------

func lancer_competence() -> bool:
	var gestes: Array[Dictionary] = _derniers_gestes.duplicate()
	if gestes.is_empty():
		# Pas encore frappé : le fantôme fait le combo de l'arme en main.
		var arme: Arme = heros.combat().arme
		if arme.est_a_distance:
			# L'arc n'a pas de combo : le fantôme se bat à l'épée.
			arme = Armes.creer_toutes()[CombatHeros.NUMERO_EPEE]
		for geste: CoupArme in arme.coups:
			gestes.append({"animation": geste.animation, "duree": geste.duree,
					"moment_touche": geste.moment_touche,
					"degats": roundi(arme.degats * geste.multiplicateur_degats)})
	var modele: Node3D = heros.get_node(^"Modele/Visuel/HerosGlb")
	var joueur: AnimationPlayer = modele.get_node(^"Gestes")
	var epee: Node3D = heros.get_node(^"Modele/Visuel/Armes/MainDroite/Epee")
	var fantome: Fantome = Fantome.creer(heros, modele, joueur, epee)
	fantome.coup_donne.connect(_on_fantome_coup_donne.bind(fantome))
	fantome.rejouer(gestes)
	Sons.jouer("magie_tir", heros.global_position, -2.0)
	return true


func _on_fantome_coup_donne(cibles: Array[Node3D], geste: Dictionary, fantome: Fantome) -> void:
	var avant: Vector3 = fantome.global_basis.z
	avant.y = 0.0
	for corps: Node3D in cibles:
		var ennemi: Ennemi = corps as Ennemi
		if ennemi == null:
			continue
		pouvoirs.frapper(ennemi, geste["degats"], avant.normalized(), 8.0)
	if not cibles.is_empty():
		Sons.jouer("epee", fantome.global_position, -4.0)


# --- V : Glas -----------------------------------------------------------------

func lancer_ultime() -> void:
	heros.jouer_le_geste_du_sort()
	var centre: Vector3 = heros.global_position
	Rythme.secouer(GLAS_SECOUSSE)
	Rythme.zoomer(0.6)
	Sons.jouer("impact_lourd", centre, 3.0)
	Sons.jouer("magie_impact", centre, 2.0)
	OndeAuSol.lancer(monde(), centre, couleur, GLAS_RAYON, 0.9)
	OndeAuSol.lancer(monde(), centre, couleur, GLAS_RAYON * 0.6, 0.6)
	for ennemi: Ennemi in ennemis_autour(centre, GLAS_RAYON):
		var dehors: Vector3 = a_plat(centre, ennemi.global_position)
		pouvoirs.frapper(ennemi, GLAS_DEGATS, dehors, GLAS_RECUL)
		ennemi.faire_chanceler(dehors, GLAS_RECUL)
	_faire_revenir_les_coups()


# Tous les coups récents reviennent, très vite l'un après l'autre.
func _faire_revenir_les_coups() -> void:
	var maintenant: float = Time.get_ticks_msec() / 1000.0
	var coups: Array[Dictionary] = _derniers_coups.filter(
			func(fiche: Dictionary) -> bool: return maintenant - fiche["moment"] <= GLAS_MEMOIRE)
	_derniers_coups.clear()
	if not await attendre(GLAS_ATTENTE_AVANT_LE_RETOUR):
		return
	for fiche: Dictionary in coups:
		var cible: Ennemi = fiche["cible"]
		if is_instance_valid(cible) and not cible.est_mort:
			pouvoirs.frapper(cible, fiche["degats"], fiche["direction"], 4.0)
		if not await attendre(GLAS_ECART_ENTRE_DEUX_COUPS):
			return


# Rejoue un coup sur la même cible, un peu plus tard et moins fort.
func _rejouer_plus_tard(coup: Coup, cible: Ennemi, retard: float, part: float) -> void:
	if not await attendre(retard):
		return
	if not is_instance_valid(cible) or cible.est_mort:
		return
	pouvoirs.frapper(cible, ceili(coup.degats * part), coup.direction, coup.force_recul * part)

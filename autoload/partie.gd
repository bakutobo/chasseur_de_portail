extends Node
## Partie : la mémoire de la partie en cours.
##
## Ce script est un autoload : Godot le charge tout seul au lancement,
## et on peut l'appeler depuis n'importe quel script en écrivant `Partie`.
##
## Il sait dans quelle zone on se trouve et il sait en changer.
## Plus tard, il retiendra aussi le donjon en cours et la difficulté.
##
## Changer de zone depuis n'importe quel script :
##     Partie.changer_zone("res://scenes/zones/qg/qg.tscn")

## La première zone chargée quand on lance le jeu.
const ZONE_DE_DEPART: String = "res://scenes/zones/ville_accueil/ville_accueil.tscn"

## Cahier des charges : passer du niveau N au suivant demande 9 × N^1,45 XP.
const XP_BASE: float = 9.0
const XP_PUISSANCE: float = 1.45
## À chaque niveau : PV max, Force, et un point de compétence en plus (2 tous les 5 niveaux).
const PV_MAX_PAR_NIVEAU: int = 20
const FORCE_PAR_NIVEAU: int = 1
const NIVEAUX_PAR_RANG: int = 4
const RANGS: Array[String] = ["E", "D", "C", "B", "A", "S"]

## L'or et la boutique (cahier des charges V33 : on commence avec 60 pièces et
## une potion ; une potion coûte 35 pièces et rend 40 % des PV ; on en porte 3
## au plus (6 dans la V33 : le héros ne pouvait plus perdre) ; l'épée se renforce en 5 paliers, +15 % de dégâts chacun, pour
## 200 × (palier + 1) pièces).
const OR_DE_DEPART: int = 60
const POTIONS_DE_DEPART: int = 1
const POTIONS_MAX: int = 3
const PRIX_POTION: int = 35
const SOIN_POTION: float = 0.4
const PALIERS_EPEE_MAX: int = 5
const PRIX_PALIER_EPEE: int = 200
const BONUS_PAR_PALIER: float = 0.15
## L'arc et son carquois s'achètent une fois. Le carquois se remplit tout seul,
## gratuitement, quand on revient dans la ville d'accueil.
const PRIX_ARC: int = 120
const FLECHES_MAX: int = 20
const VILLE_QUI_REMPLIT_LE_CARQUOIS: String = "VilleAccueil"
## Le premier fruit que donne le coffre du donjon ; les suivants sont tirés au hasard.
const PREMIER_FRUIT: String = "braise"
## Les fruits qui appartiennent à un autre donjon : le coffre du château ne les
## donne jamais. Chaque donjon a le sien (voir `Coffre.fruit_du_donjon`).
const FRUITS_DES_AUTRES_DONJONS: Array[String] = ["givre", "ronce"]
## Une élite lâche trois fois plus d'or.
const OR_ELITE: int = 3
## Les zones où l'or des créatures est mis de côté, puis donné en une fois à
## la fin, dans le coffre près du portail de sortie (nom du nœud racine).
## Ailleurs (arène de test), il est donné tout de suite.
const DONJONS: Array[String] = ["Chateau", "DonjonVille", "Mine", "Ronciere"]

## Le niveau du héros et l'XP gagnée depuis le début de ce niveau.
var niveau: int = 1
var experience: int = 0
var points_de_competence: int = 0

## L'or, les potions, et le palier de l'épée chez l'armurier.
## (Ce qui est gardé d'une partie à l'autre : voir l'autoload `Sauvegarde`.)
var or_: int = OR_DE_DEPART
var potions: int = POTIONS_DE_DEPART
var palier_epee: int = 0
var possede_l_arc: bool = false
var fleches: int = 0
## L'or gagné dans le donjon en cours, pas encore donné (voir `DONJONS`), et
## combien de créatures y sont tombées (pour le bilan du coffre).
var or_du_donjon: int = 0
var creatures_du_donjon: int = 0

## Les fruits de pouvoir déjà sortis d'un coffre de donjon, dans l'ordre (les
## clés de `PouvoirsHeros.FRUITS`). Un fruit compte dès qu'il sort du coffre,
## même si le héros ne le mange pas : son autel en ville le garde pour lui.
var fruits_trouves: Array[String] = []
## Les donjons dont le boss a été vaincu (des noms de `DONJONS`).
var donjons_liberes: Array[String] = []
## Où l'on en est dans chaque donjon commencé : { son nom : le numéro de la
## salle à faire }. Un héros qui tombe, ou qui rentre en ville, reprend à la
## porte de cette salle ; celles d'avant restent nettoyées. Chaque donjon numérote
## ses étapes et les note (`noter_l_etape`) ; il disparaît d'ici une fois fini.
var etapes_des_donjons: Dictionary = {}
## Ce que le héros portait en passant la dernière porte : il le retrouve s'il tombe.
var potions_a_la_porte: int = POTIONS_DE_DEPART
var fleches_a_la_porte: int = 0
## Vrai pendant qu'on recharge le donjon pour recommencer une salle : on n'a
## pris aucun portail.
var est_une_reprise: bool = false

## Vrai une fois que le portail a surgi sur la place de la ville : la
## séquence ne se joue qu'une fois par partie (voir `sequence_portail.gd`).
var portail_de_la_ville_a_surgi: bool = false
## Vrai une fois qu'on a vu l'entrée du boss du château en entier : on peut
## alors la passer (voir `entree_du_boss.gd`).
var cinematique_du_boss_vue: bool = false

## La zone dans laquelle on joue en ce moment (null avant le premier chargement).
var zone_actuelle: Node3D = null

# Le nœud de la scène principale dans lequel on accroche la zone.
# Le « _ » au début du nom veut dire : privé, les autres scripts n'y touchent pas.
var _conteneur_zone: Node3D = null
# Les zones lues en arrière-plan (`precharger`), et le numéro du dernier
# changement de zone demandé.
var _prechargements: Array[String] = []
# Celles qui attendent que la lecture en cours soit finie.
var _a_precharger: Array[String] = []
var _derniere_demande: int = 0


func _ready() -> void:
	Evenements.ennemi_tue.connect(_on_ennemi_tue)
	Evenements.boss_vaincu.connect(_on_boss_vaincu)
	Evenements.coffre_ouvert.connect(oublier_l_etape)
	# Un instant plus tard, pour que la barre d'XP soit déjà là pour écouter.
	_annoncer_xp.call_deferred()
	_annoncer_la_bourse.call_deferred()


## L'XP qu'il faut pour passer du niveau N au suivant.
func xp_pour_niveau_suivant(pour_niveau: int = -1) -> int:
	if pour_niveau < 0:
		pour_niveau = niveau
	return roundi(XP_BASE * pow(pour_niveau, XP_PUISSANCE))


## La lettre du rang de chasseur (E pour les niveaux 1 à 4, D pour 5 à 8...).
func rang_du_chasseur() -> String:
	return RANGS[mini((niveau - 1) / NIVEAUX_PAR_RANG, RANGS.size() - 1)]


## Donne de l'XP au héros. Un gros gain peut faire monter de plusieurs niveaux.
func gagner_experience(quantite: int) -> void:
	experience += quantite
	while experience >= xp_pour_niveau_suivant():
		experience -= xp_pour_niveau_suivant()
		_monter_de_niveau()
	_annoncer_xp()


## Appelée une seule fois par la scène principale, au lancement du jeu.
func demarrer(conteneur_zone: Node3D) -> void:
	_conteneur_zone = conteneur_zone
	# Partie reprise : le héros et ses barres sont remis avant l'arrivée.
	Sauvegarde.preparer_le_heros()
	_annoncer_xp()
	_annoncer_la_bourse()
	changer_zone(Sauvegarde.zone_de_depart())


## Remplace la zone actuelle par une autre.
## `chemin_scene` est le chemin du fichier .tscn de la nouvelle zone.
func changer_zone(chemin_scene: String) -> void:
	# call_deferred = « fais-le à la fin de l'image en cours ».
	# Godot n'aime pas qu'on supprime des objets pendant qu'il calcule les
	# collisions, par exemple quand le héros vient de toucher un portail.
	_changer_zone_maintenant.call_deferred(chemin_scene)


## Le héros est tombé et recommence : le même lieu est refait à neuf. L'or déjà
## mis de côté le reste, les potions et les flèches sont celles de la porte.
## C'est le donjon qui choisit d'où l'on repart (voir `etapes_des_donjons`).
func recommencer() -> void:
	rendre_ce_qu_il_avait_a_la_porte()
	_changer_zone_maintenant.call_deferred(zone_actuelle.scene_file_path, true)


## Commence à lire le fichier d'une zone en arrière-plan (sur un autre fil
## du processeur), pour qu'il soit prêt quand on y entrera : le jeu ne se
## fige pas pendant la lecture. Par exemple dès que le portail de sortie
## apparaît. Si une autre zone se lit déjà, celle-ci attend son tour : deux
## lectures à la fois peuvent figer Godot (voir `_changer_zone_maintenant`).
func precharger(chemin_scene: String) -> void:
	if not _a_precharger.has(chemin_scene):
		_a_precharger.append(chemin_scene)
	_lire_la_zone_suivante()


func _process(_delta: float) -> void:
	if not _a_precharger.is_empty():
		_lire_la_zone_suivante()


func _lire_la_zone_suivante() -> void:
	if _a_precharger.is_empty() or _une_zone_se_lit():
		return
	var chemin_scene: String = _a_precharger.pop_front()
	if ResourceLoader.load_threaded_get_status(chemin_scene) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		ResourceLoader.load_threaded_request(chemin_scene)
		if not _prechargements.has(chemin_scene):
			_prechargements.append(chemin_scene)


# Vrai tant qu'une zone se lit encore en arrière-plan.
func _une_zone_se_lit() -> bool:
	return _prechargements.any(func(chemin: String) -> bool:
		return ResourceLoader.load_threaded_get_status(chemin) == ResourceLoader.THREAD_LOAD_IN_PROGRESS)


func _changer_zone_maintenant(chemin_scene: String, pour_recommencer: bool = false) -> void:
	if _conteneur_zone == null:
		push_error("Partie.demarrer() doit être appelée avant de changer de zone.")
		return

	# Jamais deux lectures à la fois : le bourg lit le château en arrière-plan, et
	# lire Brumefer au même moment peut figer Godot (les deux partagent des
	# scripts, chacune attend l'autre). On laisse finir la première.
	_derniere_demande += 1
	var demande: int = _derniere_demande
	_a_precharger.clear()   # les portails de la zone qu'on quitte ne servent plus
	while _une_zone_se_lit():
		await get_tree().process_frame
	if demande != _derniere_demande or not is_instance_valid(_conteneur_zone):
		return   # Entre-temps, on a demandé une autre zone, ou quitté la partie.

	var scene: PackedScene = null
	if ResourceLoader.load_threaded_get_status(chemin_scene) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		scene = ResourceLoader.load_threaded_get(chemin_scene) as PackedScene   # préchargée
	else:
		scene = load(chemin_scene)
	if scene == null:
		push_error("Zone introuvable : " + chemin_scene)
		return

	# L'or du donjon qu'on quitte sans avoir ouvert le coffre n'est pas perdu.
	est_une_reprise = pour_recommencer
	if not pour_recommencer:
		if or_du_donjon > 0:
			donner_l_or_du_donjon()
		creatures_du_donjon = 0

	# 1. On enlève l'ancienne zone, s'il y en a une.
	if zone_actuelle != null:
		_conteneur_zone.remove_child(zone_actuelle)
		zone_actuelle.queue_free()

	# 2. On fabrique la nouvelle zone et on l'accroche.
	zone_actuelle = scene.instantiate()
	_conteneur_zone.add_child(zone_actuelle)

	if possede_l_arc and String(zone_actuelle.name) == VILLE_QUI_REMPLIT_LE_CARQUOIS:
		remplir_le_carquois()
	_retenir_ce_qu_il_porte()

	# 3. On prévient tout le monde.
	Evenements.zone_changee.emit(zone_actuelle)
	est_une_reprise = false


func _monter_de_niveau() -> void:
	niveau += 1
	points_de_competence += 2 if niveau % 5 == 0 else 1
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if heros != null:
		heros.points_de_vie_max += PV_MAX_PAR_NIVEAU
		heros.soigner(heros.points_de_vie_max)   # tous les PV sont rendus
		var combat: CombatHeros = heros.get_node_or_null("Modele/Combat") as CombatHeros
		if combat != null:
			combat.force += FORCE_PAR_NIVEAU
	Evenements.niveau_gagne.emit(niveau)


func _annoncer_xp() -> void:
	Evenements.xp_changee.emit(niveau, experience, xp_pour_niveau_suivant())


func _on_ennemi_tue(ennemi: Ennemi) -> void:
	var gain: Variant = ennemi.get("experience")
	if gain != null:
		gagner_experience(int(gain))
	var piece: Variant = ennemi.get("or_lache")
	if piece != null and int(piece) > 0:
		var total: int = int(piece) * (OR_ELITE if ennemi.get("est_elite") == true else 1)
		if est_dans_un_donjon():
			# Mis de côté : pas de « +5 or » à chaque mort, tout arrive à la fin.
			or_du_donjon += total
			creatures_du_donjon += 1
		else:
			gagner_or(total)
			Evenements.or_lache.emit(total, ennemi.global_position)


func _on_boss_vaincu() -> void:
	if est_dans_un_donjon() and not donjons_liberes.has(String(zone_actuelle.name)):
		donjons_liberes.append(String(zone_actuelle.name))


## Vrai si l'on est dans un donjon (l'or y est mis de côté jusqu'au coffre).
func est_dans_un_donjon() -> bool:
	return zone_actuelle != null and String(zone_actuelle.name) in DONJONS


## L'étape où l'on en est dans ce donjon. 0 = pas commencé, ou déjà fini.
func etape_du_donjon(donjon: String) -> int:
	return etapes_des_donjons.get(donjon, 0)


## Le héros passe la porte de l'étape `numero` du donjon où il est : c'est là
## qu'il reprendra, avec ce qu'il porte maintenant.
func noter_l_etape(numero: int) -> void:
	_retenir_ce_qu_il_porte()
	if not est_dans_un_donjon() or etape_du_donjon(zone_actuelle.name) == numero:
		return
	etapes_des_donjons[String(zone_actuelle.name)] = numero
	Evenements.donjon_avance.emit(numero)


## Le donjon où l'on est est fini : la prochaine fois, il recommence au début.
func oublier_l_etape() -> void:
	if zone_actuelle != null:
		etapes_des_donjons.erase(String(zone_actuelle.name))


func _retenir_ce_qu_il_porte() -> void:
	potions_a_la_porte = potions
	fleches_a_la_porte = fleches


## Le héros est tombé : il retrouve les potions et les flèches de la porte.
func rendre_ce_qu_il_avait_a_la_porte() -> void:
	potions = potions_a_la_porte
	fleches = fleches_a_la_porte
	Evenements.potions_changees.emit(potions, POTIONS_MAX)
	Evenements.fleches_changees.emit(fleches, FLECHES_MAX)


## Donne d'un coup l'or mis de côté dans le donjon. Répond combien.
func donner_l_or_du_donjon() -> int:
	var total: int = or_du_donjon
	or_du_donjon = 0
	if total > 0:
		gagner_or(total)
	return total


## Le fruit que le coffre donne cette fois : le premier est toujours le même,
## les suivants sont tirés parmi ceux qui manquent. Il est aussitôt compté
## comme trouvé. Répond "" quand on les a tous.
func trouver_un_fruit() -> String:
	var manquants: Array[String] = []
	for nom: String in PouvoirsHeros.FRUITS:
		if not fruits_trouves.has(nom) and not FRUITS_DES_AUTRES_DONJONS.has(nom):
			manquants.append(nom)
	if manquants.is_empty():
		return ""
	var fruit: String = manquants.pick_random()
	if manquants.has(PREMIER_FRUIT):
		fruit = PREMIER_FRUIT
	fruits_trouves.append(fruit)
	return fruit


## Le fruit propre à un donjon (« givre » pour la mine). Renvoie son nom la
## première fois, puis "" : on ne le trouve qu'une fois.
func trouver_ce_fruit(nom: String) -> String:
	if fruits_trouves.has(nom):
		return ""
	fruits_trouves.append(nom)
	return nom


## Ajoute de l'or (ou en retire, si `quantite` est négative).
func gagner_or(quantite: int) -> void:
	or_ = maxi(0, or_ + quantite)
	Evenements.or_change.emit(or_, quantite)


## Dépense `prix` pièces. Répond faux (et ne prend rien) s'il n'y en a pas assez.
func depenser(prix: int) -> bool:
	if or_ < prix:
		return false
	gagner_or(-prix)
	return true


## Le prix du prochain palier de l'épée (0 si elle est au maximum).
func prix_du_prochain_palier() -> int:
	if palier_epee >= PALIERS_EPEE_MAX:
		return 0
	return PRIX_PALIER_EPEE * (palier_epee + 1)


## Le multiplicateur de dégâts de l'épée (1 = pas renforcée).
func bonus_de_l_epee() -> float:
	return 1.0 + BONUS_PAR_PALIER * palier_epee


## Achète le palier suivant de l'épée. Répond vrai si c'est fait.
func renforcer_l_epee() -> bool:
	var prix: int = prix_du_prochain_palier()
	if prix == 0 or not depenser(prix):
		return false
	palier_epee += 1
	return true


## Achète l'arc et son carquois plein. Répond vrai si c'est fait.
func acheter_l_arc() -> bool:
	if possede_l_arc or not depenser(PRIX_ARC):
		return false
	donner_l_arc()
	return true


## Le héros reçoit l'arc et un carquois plein.
func donner_l_arc() -> void:
	possede_l_arc = true
	remplir_le_carquois()


func remplir_le_carquois() -> void:
	fleches = FLECHES_MAX
	Evenements.fleches_changees.emit(fleches, FLECHES_MAX)


## Une flèche de moins (elle vient d'être tirée).
func utiliser_une_fleche() -> void:
	fleches = maxi(0, fleches - 1)
	Evenements.fleches_changees.emit(fleches, FLECHES_MAX)


## Une flèche ramassée. Répond faux si le carquois est plein.
func ramasser_une_fleche() -> bool:
	if fleches >= FLECHES_MAX:
		return false
	fleches += 1
	Evenements.fleches_changees.emit(fleches, FLECHES_MAX)
	return true


## Achète une potion. Répond vrai si c'est fait.
func acheter_une_potion() -> bool:
	if potions >= POTIONS_MAX or not depenser(PRIX_POTION):
		return false
	potions += 1
	Evenements.potions_changees.emit(potions, POTIONS_MAX)
	return true


## Vrai si le héros a une potion et en a besoin.
func peut_boire_une_potion() -> bool:
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	return potions > 0 and heros != null and not heros.est_mort \
			and heros.points_de_vie < heros.points_de_vie_max


## Boit une potion : le héros récupère 40 % de ses PV max. Répond vrai si c'est fait.
func boire_une_potion() -> bool:
	if not peut_boire_une_potion():
		return false
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	potions -= 1
	heros.soigner(roundi(heros.points_de_vie_max * SOIN_POTION))
	Evenements.potions_changees.emit(potions, POTIONS_MAX)
	return true


func _annoncer_la_bourse() -> void:
	Evenements.or_change.emit(or_, 0)
	Evenements.potions_changees.emit(potions, POTIONS_MAX)

extends Node3D
class_name CombatHeros
## CombatHeros : les coups, les combos et le contre du héros.
##
## Ce nœud est accroché sous `Heros/Modele`. Comme `Modele` tourne avec le
## héros, « devant ce nœud » veut toujours dire « devant le héros ».
##
## Comment se passe UN coup :
##   1. Le joueur appuie sur `attaquer`. Si l'attente est finie, le coup part.
##      Le héros se tourne tout seul vers la créature la plus proche.
##   2. Le geste dure un moment (`duree`). Le corps avance comme dans le geste
##      de l'animateur (voir « L'AVANCÉE » dans `animation_heros.gd`).
##   3. Autour du `moment_touche`, la frappe est « active » : à chaque image,
##      on regarde ce que la LAME de l'arme traverse (voir `Lame`). Chaque
##      créature traversée reçoit une fiche `Coup`, une seule fois par geste.
##      Si la lame ne passe pas dans la créature, elle n'a rien.
##   4. Si quelque chose est touché : étincelles, arrêt sur image, tremblement.
##
## Coup par coup : UN appui = UN coup. Garder le bouton enfoncé ne fait rien
## de plus. Un coup lancé va jusqu'au bout de sa frappe : on ne peut pas le
## couper par le suivant (seule l'esquive l'annule).
##
## Le combo : si on appuie de nouveau pendant le coup, ou moins de 0,5 seconde
## après sa fin, on passe au coup suivant (1, 2, puis 3, le final). Sinon on
## repart au coup 1.
##
## Le contre : `contrer` lève une garde de 0,3 seconde. Si un coup arrive
## pendant la garde, c'est l'attaquant qui le paie (voir `reussir_contre`).
## Si le joueur garde le bouton enfoncé, le héros sort son bouclier de son
## dos et le tient levé (`leve_le_bouclier`) : les coups de face sont arrêtés, sans riposte.
## Chaque coup arrêté fatigue son bras, qui finit par céder (voir `FatigueBouclier`).
##
## Ce nœud ne déplace jamais le héros lui-même. Il annonce ce qu'il veut
## (signaux, valeurs à lire) et le script du héros décide : c'est la règle
## « on signale vers le haut » d'ARCHITECTURE.md.
##
## Les chiffres des armes sont dans `scripts/combat/armes.gd`.

## Un coup part. Le héros doit se tourner vers `direction`.
signal attaque_commencee(direction: Vector3)
## L'arme en main vient de changer.
signal arme_changee(arme: Arme)

const SCENE_IMPACT: PackedScene = preload("res://scenes/effets/impact/impact.tscn")
const SCENE_ONDE_LAME: PackedScene = preload("res://scenes/effets/onde_lame/onde_lame.tscn")

## Combo (cahier des charges, « Les combos »).
const NOMBRE_DE_COUPS: int = 3
## L'arme que l'armurier sait renforcer (voir `Partie.bonus_de_l_epee`).
const NOM_DE_L_EPEE: String = "Epee"
## La place des armes dans `Armes.creer_toutes()`.
const NUMERO_EPEE: int = 1
const NUMERO_ARC: int = 2
## Le combo continue si on refrappe moins de ce temps après la FIN du geste.
const DELAI_COMBO: float = 0.5
const MULTIPLICATEUR_ATTENTE_FINAL: float = 1.6
## Un appui un tout petit peu trop tôt est gardé en mémoire ce temps-là.
## (Un appui donné PENDANT un coup est gardé jusqu'à la fin de ce coup.)
const DELAI_MEMOIRE_APPUI: float = 0.3
## Le coup suivant peut partir quand le geste en cours est fait à 75 % :
## la frappe est finie, il ne reste que le retour en garde. Le coup final,
## lui, doit se finir en entier.
const PART_DU_GESTE_AVANT_LE_SUIVANT: float = 0.92
## Le héros se tourne vers une créature si elle est à portée + cette marge.
const MARGE_VISEE: float = 1.5
## Le héros ne fait pas son pas en avant s'il est déjà collé à une créature.
const DISTANCE_SANS_PAS: float = 0.95

## Dégâts (« Les dégâts d'un coup du héros »).
const CHANCE_CRITIQUE: float = 0.15
const MULTIPLICATEUR_CRITIQUE: float = 2.0
## Une créature nous tourne le dos si elle regarde assez à l'opposé de nous.
const SEUIL_DOS: float = -0.15

## Vitesse du héros pendant un coup et pendant la garde (« Les déplacements »).
## (Le cahier des charges disait 45 % pendant un coup. Réglage après essai :
## 30 %, pour que le héros soit bien campé quand il frappe.)
const VITESSE_EN_ATTAQUE: float = 0.0
## (En garde, il garde toute sa vitesse : lever le bouclier en courant ne
## le ralentit pas. Mettre moins de 1.0 pour le ralentir de nouveau.)
const VITESSE_EN_GARDE: float = 1.0
## Le héros s'arrête de marcher vers une créature à cette distance d'elle :
## c'est la bonne distance pour un coup de poing.
const DISTANCE_DE_FRAPPE: float = 1.0
## Bouclier levé, pareil : il avance à sa vitesse normale.
const VITESSE_BOUCLIER_LEVE: float = 1.0

## Contre (« Le contre »).
const DUREE_GARDE: float = 0.3
const RECHARGE_GARDE: float = 0.7
const DEGATS_CONTRE: int = 5
const RECUL_CONTRE: float = 25.0
const ETOURDISSEMENT_CONTRE: float = 1.5
const RALENTI_CONTRE: float = 0.4
const SECOUSSE_CONTRE: float = 0.8
const ZOOM_CONTRE: float = 0.7

## Poings, final : l'onde de choc autour du héros.
const RAYON_ONDE_DE_CHOC: float = 3.2
const DEGATS_ONDE_DE_CHOC: float = 0.8
const RECUL_ONDE_DE_CHOC: float = 18.0
const ETOURDISSEMENT_ONDE_DE_CHOC: float = 0.5
## Dague, final : la traversée.
const DISTANCE_PAS_DE_L_OMBRE: float = 4.8
const MARGE_PAS_DE_L_OMBRE: float = 0.8
## Katana, final : l'onde de lame.
const DEGATS_ONDE_DE_LAME: float = 1.2
const RECUL_ONDE_DE_LAME: float = 16.0

## Effets de rythme (« Les effets de rythme »).
## Seuls le héros et la créature touchée se figent (voir `GelDeCoup`) : le
## reste du jeu continue. Plus le coup est fort, plus le gel est long.
const ARRET_IMAGE_NORMAL: float = 0.05
const ARRET_IMAGE_CRITIQUE: float = 0.12
const ARRET_IMAGE_MORT_EN_PLUS: float = 0.035
const PAS_D_ARRET_IMAGE: float = -1.0
## Quand le héros est touché, lui et celui qui frappe se figent aussi un
## instant : on sent le coup reçu, et on voit qui l'a donné.
const ARRET_IMAGE_BLESSE: float = 0.06
## Un coup d'au moins DEGATS_D_UN_COUP_LOURD (le Colosse) fige plus longtemps.
## (Ce n'est pas le seuil qui jette le héros à terre : voir `heros.gd`.)
const ARRET_IMAGE_BLESSE_LOURD: float = 0.1
const DEGATS_D_UN_COUP_LOURD: int = 20
const SECOUSSE_COUP: float = 0.25
const SECOUSSE_CRITIQUE: float = 0.5
const SECOUSSE_MORT_EN_PLUS: float = 0.15
const SECOUSSE_FINAL: float = 0.45
const ZOOM_CRITIQUE: float = 0.3
const ZOOM_FINAL: float = 0.5
## Rendu réaliste (demande après essai en jeu) : les coups du héros n'ont plus
## de traînée colorée, d'anneau ni d'étoile. Il reste quelques petites
## étincelles claires, comme du métal qui cogne.
const ETINCELLES_COUP: int = 4
const ETINCELLES_CRITIQUE: int = 8
const ETINCELLES_CONTRE: int = 8
const COULEUR_ETINCELLES: Color = Color("fff1cc")
const HAUTEUR_IMPACT: float = 1.2

## La statistique Force du héros : elle s'ajoute aux dégâts de chaque coup.
@export var force: int = 1

## L'arme en main.
var arme: Arme = null
## Vrai pendant le geste d'un coup.
var est_en_attaque: bool = false
## Le héros met ça à faux quand il ne peut pas frapper (pendant une esquive).
var peut_attaquer: bool = true
## L'ennemi que le héros cible (voir `ciblage.gd`), ou `null`. Les coups partent vers lui.
var cible_verrouillee: Node3D = null
## Vrai pendant la garde.
var est_en_garde: bool:
	get:
		return _temps_garde > 0.0
## Vrai tant que le joueur garde le bouton `contrer` enfoncé : le héros sort
## son bouclier de son dos et le tient devant lui, quelle que soit son arme.
## Un coup qui arrive de face est arrêté (voir `recevoir_coup` dans
## heros.gd). Les tout premiers instants sont la garde ci-dessus : là, c'est
## un contre. Quand le joueur relâche, ou quand le bras cède, le bouclier
## retourne dans le dos.
var leve_le_bouclier: bool:
	get:
		return bouclier_impose or (not est_en_attaque and not fatigue_bouclier.est_ouvert
				and Input.is_action_pressed("contrer"))
## La fatigue du bras qui tient le bouclier.
var fatigue_bouclier := FatigueBouclier.new()
## Vrai pendant la Charge du Fruit du Serment : le bouclier est levé sans que
## le joueur ait à garder le bouton enfoncé, et sans fatiguer son bras.
var bouclier_impose: bool = false
## Le numéro du coup en cours dans le combo : 1, 2 ou 3 (0 = pas encore de combo).
## L'animation s'en sert pour choisir le bon geste.
var numero_coup: int = 0
## Le prochain geste fait ce multiple de ses dégâts (2 = double), puis on
## revient à 1. Le Passage du Fruit du Seuil et la Riposte du Serment s'en servent.
var bonus_prochain_geste: float = 1.0
## Tous les coups font ce multiple de leurs dégâts (la Lame ardente du Fruit de Braise).
var multiplicateur_degats: float = 1.0

var _armes: Array[Arme] = []
var _numero_arme: int = 0
var _coup: CoupArme = null          # Le coup en train d'être donné.
var _temps_coup: float = 0.0        # Depuis combien de temps le geste a commencé.
var _est_touche_faite: bool = false
var _pas_fait: float = 0.0          # Part du pas en avant déjà faite (de 0 à 1).
var _attente: float = 0.0           # Temps avant de pouvoir refrapper.
var _temps_depuis_fin_du_coup: float = 999.0
var _temps_depuis_appui: float = 999.0
var _temps_garde: float = 0.0
var _recharge_garde: float = 0.0
var _deplacement_demande: Vector3 = Vector3.ZERO
var _pas_demande: Vector3 = Vector3.ZERO
var _longueur_du_pas: float = 0.0
var _lames: Array[Lame] = []                # Les lames de l'arme en main.
var _deja_touches: Array[Node3D] = []       # Ceux que ce geste a déjà touchés.
var _bonus_du_geste: float = 1.0
# Ce que l'interface sait déjà du bouclier (voir `_faire_vivre_la_fatigue`).
var _etat_annonce: Array = []

# Le nœud qui porte les modèles des armes, dans les mains du héros.
@onready var _modeles_armes: Node3D = $"../Visuel/Armes"
# Le tir à l'arc a son propre nœud (voir `arc_heros.gd`).
@onready var _arc: ArcHeros = $"../Arc"


func _ready() -> void:
	_armes = Armes.creer_toutes()
	arme = _armes[0]
	Evenements.heros_blesse.connect(_on_heros_blesse)
	# On annonce l'arme de départ une fois que tout le jeu est prêt à écouter.
	equiper.call_deferred(0)


func _input(evenement: InputEvent) -> void:
	# Un clic qui sert à reprendre la souris ne doit pas donner un coup.
	if evenement is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return

	if evenement.is_action_pressed("attaquer"):
		_temps_depuis_appui = 0.0
	elif evenement.is_action_pressed("contrer"):
		_essayer_contrer()
	elif evenement.is_action_pressed("equiper_poings"):
		equiper(0)
	elif evenement.is_action_pressed("equiper_dague"):
		equiper(NUMERO_EPEE)  # Touche 2 : l'épée.
	elif evenement.is_action_pressed("equiper_katana"):
		# Touche 3 : l'arc, une fois acheté chez l'armurier.
		if Partie.possede_l_arc:
			equiper(NUMERO_ARC)
		else:
			Sons.jouer("refus")
	elif evenement.is_action_pressed("rengainer"):
		# Touche X : range l'épée au fourreau, ou la ressort.
		equiper(1 if _numero_arme == 0 else 0)
	elif evenement.is_action_pressed("equiper_arme_suivante"):
		_passer_a_l_arme_voisine(1)
	elif evenement.is_action_pressed("equiper_arme_precedente"):
		_passer_a_l_arme_voisine(-1)


func _physics_process(delta: float) -> void:
	# Pendant l'arrêt sur image d'un coup, le geste s'arrête. Un clic donné
	# pendant ce temps reste en mémoire (voir `_input`).
	if GelDeCoup.est_fige(owner):
		return
	_mettre_a_jour_chronos(delta)
	if _veut_attaquer() and not arme.est_a_distance:
		_essayer_attaquer()
	if est_en_attaque:
		_avancer_coup(delta)


# Avec la manette, on fait le tour des armes. On saute l'arc s'il n'est pas acheté.
func _passer_a_l_arme_voisine(sens: int) -> void:
	var numero: int = posmod(_numero_arme + sens, _armes.size())
	if numero == NUMERO_ARC and not Partie.possede_l_arc:
		numero = posmod(numero + sens, _armes.size())
	equiper(numero)


## Prend l'arme numéro `numero` (0 = poings, 1 = épée, 2 = arc).
func equiper(numero: int) -> void:
	_numero_arme = posmod(numero, _armes.size())
	arme = _armes[_numero_arme]
	_preparer_lames()
	annuler_attaque()
	numero_coup = 0
	arme_changee.emit(arme)
	Evenements.arme_changee.emit(arme)


## Arrête le coup en cours (une esquive annule le coup).
func annuler_attaque() -> void:
	est_en_attaque = false
	_coup = null
	_arc.annuler()
	_bonus_du_geste = 1.0
	_deplacement_demande = Vector3.ZERO
	for lame: Lame in _lames:
		lame.oublier_la_pose()


## Par combien multiplier la vitesse de marche du héros en ce moment.
func facteur_vitesse() -> float:
	if est_en_garde:
		return VITESSE_EN_GARDE
	if leve_le_bouclier:
		return VITESSE_BOUCLIER_LEVE
	if est_en_attaque:
		return VITESSE_EN_ATTAQUE
	if _arc.vise:
		return ArcHeros.VITESSE_EN_VISANT
	return 1.0


## Le coup en train d'être donné (null si le héros ne frappe pas).
func coup_en_cours() -> CoupArme:
	return _coup


## Combien de secondes de garde il reste (0 = pas en garde).
func temps_de_garde_restant() -> float:
	return _temps_garde


## Le déplacement que le coup demande au héros (pas en avant, traversée).
## Le héros l'applique lui-même, puis la demande est effacée.
func prendre_deplacement() -> Vector3:
	var deplacement: Vector3 = _deplacement_demande
	_deplacement_demande = Vector3.ZERO
	return deplacement


## La longueur du pas que fait le coup en cours, en mètres (0 = pas de pas).
func longueur_du_pas() -> float:
	return _longueur_du_pas


# Le pas est décidé au début du coup : la longueur prévue dans la fiche du
# coup, ou moins si une créature est déjà proche (on ne lui marche pas dessus).
func _choisir_la_longueur_du_pas() -> float:
	if _coup.pas <= 0.0:
		return 0.0
	var cible: Node3D = ZonesTouche.plus_proche(get_world_3d(), global_position,
			_coup.pas + DISTANCE_DE_FRAPPE, ZonesTouche.MASQUE_ENNEMIS)
	if cible == null:
		return _coup.pas
	var distance: float = (cible.global_position - global_position).length()
	return clampf(distance - DISTANCE_DE_FRAPPE, 0.0, _coup.pas)


## Le pas en avant du coup en cours (voir `pas` dans `coup_arme.gd`).
## Le héros l'applique lui-même.
func prendre_pas() -> Vector3:
	var deplacement: Vector3 = _pas_demande
	_pas_demande = Vector3.ZERO
	return deplacement


# Le pas se fait petit à petit, entre le début du geste et le moment où le
# coup touche : `_pas_fait` va de 0 (rien de fait) à 1 (pas terminé).
func _faire_le_pas() -> void:
	if _coup == null or _longueur_du_pas <= 0.0:
		return
	var part_voulue: float = clampf(_temps_coup / _coup.moment_touche, 0.0, 1.0)
	_pas_demande += _avant() * _longueur_du_pas * (part_voulue - _pas_fait)
	_pas_fait = part_voulue


## Un coup vient d'arriver sur la garde : c'est un contre réussi.
## L'attaquant perd des PV, recule fort et reste sonné. Le temps ralentit.
## (Le contre sur un boss aura ses propres chiffres : étape des boss.)
func reussir_contre(coup_recu: Coup) -> void:
	_temps_garde = 0.0

	var attaquant: Ennemi = coup_recu.attaquant as Ennemi
	if attaquant != null:
		var riposte: Coup = Coup.new()
		riposte.degats = DEGATS_CONTRE
		riposte.est_contre = true
		riposte.direction = _a_plat(attaquant.global_position - global_position, _avant())
		riposte.force_recul = RECUL_CONTRE
		riposte.etourdissement = ETOURDISSEMENT_CONTRE
		riposte.attaquant = self
		attaquant.recevoir_coup(riposte)
		# La riposte compte comme un coup porté : chiffres, compteur de coups...
		Evenements.coup_porte.emit(riposte, attaquant)

	Rythme.ralentir(RALENTI_CONTRE)
	Rythme.secouer(SECOUSSE_CONTRE)
	Rythme.zoomer(ZOOM_CONTRE)
	_creer_impact(global_position + Vector3.UP * HAUTEUR_IMPACT, ETINCELLES_CONTRE)
	Evenements.contre_reussi.emit(coup_recu.attaquant)


# --- Lancer un coup --------------------------------------------------------

func _veut_attaquer() -> bool:
	# Seulement un appui récent : garder le bouton enfoncé ne frappe pas.
	return _temps_depuis_appui <= DELAI_MEMOIRE_APPUI


func _essayer_attaquer() -> void:
	if not peut_attaquer or _attente > 0.0:
		return
	# Le coup en cours doit finir sa frappe avant qu'on lance le suivant.
	if est_en_attaque and _temps_coup < _coup.duree * _part_avant_le_suivant():
		return

	# Assez vite après le coup précédent : on continue le combo. Sinon : coup 1.
	if _temps_depuis_fin_du_coup < DELAI_COMBO and numero_coup < NOMBRE_DE_COUPS:
		numero_coup += 1
	else:
		numero_coup = 1
	_coup = arme.coups[numero_coup - 1]

	_attente = arme.attente
	if numero_coup == NOMBRE_DE_COUPS:
		_attente *= MULTIPLICATEUR_ATTENTE_FINAL
	_temps_depuis_fin_du_coup = 0.0
	_temps_depuis_appui = 999.0
	_temps_coup = 0.0
	_pas_fait = 0.0
	_longueur_du_pas = _choisir_la_longueur_du_pas()
	_est_touche_faite = false
	_deja_touches.clear()
	_bonus_du_geste = bonus_prochain_geste
	bonus_prochain_geste = 1.0
	est_en_attaque = true

	attaque_commencee.emit(_direction_de_visee())


# Quelle part du geste en cours doit être faite avant le coup suivant.
func _part_avant_le_suivant() -> float:
	if numero_coup == NOMBRE_DE_COUPS:
		return 1.0
	return PART_DU_GESTE_AVANT_LE_SUIVANT


# L'aide à la visée : vers l'ennemi ciblé s'il y en a un, sinon vers la
# créature la plus proche, sinon droit devant.
func _direction_de_visee() -> Vector3:
	if cible_verrouillee != null and is_instance_valid(cible_verrouillee):
		return _a_plat(cible_verrouillee.global_position - global_position, _avant())
	var cible: Node3D = ZonesTouche.plus_proche(
			get_world_3d(), global_position, arme.portee + MARGE_VISEE, ZonesTouche.MASQUE_ENNEMIS)
	if cible == null:
		return _avant()
	return _a_plat(cible.global_position - global_position, _avant())


func _avancer_coup(delta: float) -> void:
	_temps_coup += delta
	_faire_le_pas()
	_faire_toucher_les_lames()

	if not _est_touche_faite and _temps_coup >= _coup.moment_touche:
		_est_touche_faite = true
		_porter_coup()

	# `_coup` peut avoir disparu si le coup a été annulé pendant la touche.
	if _coup != null and _temps_coup >= _coup.duree:
		annuler_attaque()


# --- Le moment où le coup touche -------------------------------------------

func _porter_coup() -> void:
	# Les touches elles-mêmes sont faites par les lames (voir plus bas).
	# Ici, il ne reste que ce que certains coups font EN PLUS.
	var avant: Vector3 = _avant()
	var est_final: bool = numero_coup == NOMBRE_DE_COUPS
	var touches: Array[Node3D] = _deja_touches.duplicate()

	match _coup.special:
		CoupArme.Special.ONDE_DE_CHOC:
			_lancer_onde_de_choc(touches)
		CoupArme.Special.PAS_DE_L_OMBRE:
			_deplacement_demande += avant * DISTANCE_PAS_DE_L_OMBRE
		CoupArme.Special.ONDE_DE_LAME:
			_lancer_onde_de_lame(avant)

	if est_final:
		Rythme.secouer(SECOUSSE_FINAL)
		Rythme.zoomer(ZOOM_FINAL)


# --- La lame touche --------------------------------------------------------

# On cherche les modèles de l'arme en main (deux pour les poings) et on
# mesure leur lame.
func _preparer_lames() -> void:
	_lames.clear()
	if arme.est_a_distance:
		return
	for modele: Node in _modeles_armes.find_children(arme.nom, "Node3D", true, false):
		_lames.append(Lame.creer(modele as Node3D, arme.part_du_manche, arme.rayon_lame))


# Pendant la partie active du geste, tout ce que la lame traverse est frappé.
func _faire_toucher_les_lames() -> void:
	var est_active: bool = _temps_coup >= _coup.debut_frappe \
			and _temps_coup <= _coup.fin_frappe
	if not est_active:
		for lame: Lame in _lames:
			lame.oublier_la_pose()
		return

	var avant: Vector3 = _avant()
	var droite: Vector3 = avant.cross(Vector3.UP)
	for lame: Lame in _lames:
		# La lame touche les créatures, et les objets qu'on peut casser (`ObjetPhysique`).
		for cible: Node3D in lame.balayer(get_world_3d(), ZonesTouche.MASQUE_ENNEMIS | ObjetPhysique.COUCHE):
			if _coup == null:
				return  # Le coup a été annulé par une touche précédente.
			if _deja_touches.has(cible):
				continue  # Un geste ne touche qu'une fois la même créature.
			_deja_touches.append(cible)
			# La créature est poussée loin du héros (et un peu de côté selon le coup).
			var vers_cible: Vector3 = _a_plat(cible.global_position - global_position, avant)
			var direction: Vector3 = _a_plat(
					vers_cible * _coup.poussee_avant + droite * _coup.poussee_cote, avant)
			if cible is ObjetPhysique:
				(cible as ObjetPhysique).casser(direction)
				continue
			# Les étincelles partent de l'endroit où la lame a touché.
			var point: Vector3 = cible.global_position
			point.y = lame.pointe().y
			_frapper(cible, _coup.multiplicateur_degats, direction, _coup.force_recul,
					_coup.etourdissement, _coup.arret_image,
					_coup.hauteur_projection, _coup.duree_projection, point)


## Donne un coup à `cible` : calcule les dégâts, remplit la fiche `Coup`,
## l'envoie, puis joue les effets.
func _frapper(cible: Node3D, multiplicateur: float, direction: Vector3, force_recul: float,
		etourdissement: float, arret_image: float,
		hauteur_projection: float = 0.0, duree_projection: float = 0.0,
		point_d_impact: Vector3 = Vector3.INF) -> void:
	var ennemi: Ennemi = cible as Ennemi
	if ennemi == null or ennemi.est_mort:
		return

	# 1. Les dégâts, dans l'ordre du cahier des charges.
	var degats: float = (arme.degats + force - 1) * multiplicateur * _bonus_du_geste * multiplicateur_degats
	if arme.nom == NOM_DE_L_EPEE:
		degats *= Partie.bonus_de_l_epee()   # les paliers achetés chez l'armurier
	if arme.multiplicateur_dos > 1.0 and _est_dans_le_dos(ennemi):
		degats *= arme.multiplicateur_dos
	var chance: float = CHANCE_CRITIQUE + arme.bonus_critique
	if numero_coup == NOMBRE_DE_COUPS:
		chance = CHANCE_CRITIQUE + arme.bonus_critique_final
	var est_critique: bool = randf() < chance
	if est_critique:
		degats *= MULTIPLICATEUR_CRITIQUE

	# 2. La fiche du coup.
	var fiche: Coup = Coup.new()
	fiche.degats = maxi(1, roundi(degats))
	fiche.direction = direction
	fiche.force_recul = force_recul
	fiche.est_critique = est_critique
	fiche.etourdissement = etourdissement
	fiche.hauteur_projection = hauteur_projection
	fiche.duree_projection = duree_projection
	fiche.attaquant = self

	# 3. La créature encaisse. Elle répond vrai si ce coup l'a achevée.
	var est_achevee: bool = ennemi.recevoir_coup(fiche)

	# 4. Les effets : étincelles, tremblement, arrêt sur image.
	var etincelles: int = ETINCELLES_CRITIQUE if est_critique else ETINCELLES_COUP
	if point_d_impact == Vector3.INF:
		point_d_impact = ennemi.global_position + Vector3.UP * HAUTEUR_IMPACT
	_creer_impact(point_d_impact, etincelles)

	var secousse: float = SECOUSSE_CRITIQUE if est_critique else SECOUSSE_COUP
	if est_achevee:
		secousse += SECOUSSE_MORT_EN_PLUS
	Rythme.secouer(secousse)
	if est_critique:
		Rythme.zoomer(ZOOM_CRITIQUE)

	if arret_image >= 0.0:
		var arret: float = maxf(ARRET_IMAGE_CRITIQUE, arret_image) if est_critique else arret_image
		if est_achevee:
			arret += ARRET_IMAGE_MORT_EN_PLUS
		GelDeCoup.figer([owner, ennemi], arret)

	Evenements.coup_porte.emit(fiche, ennemi)


func _est_dans_le_dos(ennemi: Ennemi) -> bool:
	var vers_heros: Vector3 = _a_plat(global_position - ennemi.global_position, _avant())
	return ennemi.direction_regard().dot(vers_heros) < SEUIL_DOS


# Poings, final : tout ce qui est autour du héros (et pas déjà touché par
# l'uppercut) est repoussé et étourdi.
func _lancer_onde_de_choc(deja_touches: Array[Node3D]) -> void:
	for cible: Node3D in ZonesTouche.cercle(
			get_world_3d(), global_position, RAYON_ONDE_DE_CHOC, ZonesTouche.MASQUE_ENNEMIS):
		if deja_touches.has(cible):
			continue
		var direction: Vector3 = _a_plat(cible.global_position - global_position, _avant())
		_frapper(cible, DEGATS_ONDE_DE_CHOC, direction, RECUL_ONDE_DE_CHOC,
				ETOURDISSEMENT_ONDE_DE_CHOC, PAS_D_ARRET_IMAGE)


# Katana, final : un croissant part devant et frappe tout ce qu'il traverse.
func _lancer_onde_de_lame(direction: Vector3) -> void:
	var onde: OndeLame = SCENE_ONDE_LAME.instantiate()
	add_child(onde)
	onde.global_position = global_position
	onde.lancer(direction, arme.couleur)
	# `bind` ajoute la direction à la fin des paramètres du signal.
	onde.cible_touchee.connect(_on_onde_lame_cible_touchee.bind(direction))


func _on_onde_lame_cible_touchee(cible: Node3D, direction: Vector3) -> void:
	_frapper(cible, DEGATS_ONDE_DE_LAME, direction, RECUL_ONDE_DE_LAME, 0.0, ARRET_IMAGE_NORMAL)


# --- Le contre -------------------------------------------------------------

func _essayer_contrer() -> void:
	if _recharge_garde > 0.0 or fatigue_bouclier.est_ouvert:
		return
	_temps_garde = DUREE_GARDE
	_recharge_garde = RECHARGE_GARDE


# Le héros vient d'être touché : lui et celui qui l'a frappé se figent un instant.
func _on_heros_blesse(coup: Coup) -> void:
	var duree: float = ARRET_IMAGE_BLESSE_LOURD if coup.degats >= DEGATS_D_UN_COUP_LOURD \
			else ARRET_IMAGE_BLESSE
	var figes: Array = [owner]
	if coup.attaquant is Ennemi:
		figes.append(coup.attaquant)
	GelDeCoup.figer(figes, duree)


# --- Petits outils ---------------------------------------------------------

func _mettre_a_jour_chronos(delta: float) -> void:
	_attente = maxf(0.0, _attente - delta)
	_temps_garde = maxf(0.0, _temps_garde - delta)
	_recharge_garde = maxf(0.0, _recharge_garde - delta)
	_faire_vivre_la_fatigue(delta)
	# Un appui s'oublie vite, même pendant un coup : pour enchaîner, il faut
	# cliquer vers la fin du coup en cours. Si le joueur arrête de cliquer,
	# le héros arrête donc de frapper tout de suite après ce coup.
	_temps_depuis_appui += delta
	# Le délai du combo ne commence qu'à la fin du coup.
	if not est_en_attaque:
		_temps_depuis_fin_du_coup += delta


# Le bras se repose ou reste chargé, et l'interface est prévenue si ça change.
func _faire_vivre_la_fatigue(delta: float) -> void:
	fatigue_bouclier.avancer(delta, leve_le_bouclier)
	var etat: Array = [snappedf(fatigue_bouclier.fatigue, 0.01), leve_le_bouclier, fatigue_bouclier.est_ouvert]
	if etat != _etat_annonce:
		_etat_annonce = etat
		Evenements.fatigue_bouclier_changee.emit(fatigue_bouclier.fatigue, leve_le_bouclier,
				fatigue_bouclier.est_ouvert)


func _avant() -> Vector3:
	return _a_plat(-global_basis.z, Vector3.FORWARD)


# Couche une flèche sur le sol et lui donne la longueur 1.
# Si la flèche est trop petite pour avoir un sens, on rend `secours`.
func _a_plat(fleche: Vector3, secours: Vector3) -> Vector3:
	fleche.y = 0.0
	if fleche.length_squared() < 0.0001:
		return secours
	return fleche.normalized()


func _creer_impact(position_cible: Vector3, nombre: int) -> void:
	var impact: Impact = SCENE_IMPACT.instantiate()
	add_child(impact)
	impact.global_position = position_cible
	impact.lancer(COULEUR_ETINCELLES, nombre, false)

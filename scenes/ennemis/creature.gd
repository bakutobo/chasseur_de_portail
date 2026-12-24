extends Ennemi
class_name Creature
## Creature : le « cerveau » commun des créatures (Rôdeur, Ombre rapide, Colosse, Mage).
##
## `Ennemi` (ennemi.gd) sait ENCAISSER : perdre des PV, reculer, être sonné.
## Ce script ajoute tout ce qu'il faut pour ATTAQUER : choisir une cible, la
## rejoindre en contournant les obstacles, prévenir, frapper, mourir.
##
## Le cerveau est une « machine à états ». La créature est toujours dans UN
## seul état, et chaque état a sa propre petite fonction :
##
##     APPARITION    elle sort du portail (0,7 s)
##          ↓
##     POURSUITE     elle marche vers sa cible  ←──────────────┐
##          ↓  (la cible est à portée)                         │
##     PREPARATION   elle s'arrête, devient rouge, affiche « ! » │
##          ↓  (fin de l'avertissement)                        │
##     ATTAQUE       le coup part, puis elle se replace ───────┘
##
##     ETOURDIE      de n'importe où, si elle est sonnée ; puis retour à POURSUITE
##     MORTE         de n'importe où, à 0 PV ; elle tombe puis disparaît
##
## Pour changer d'état, on appelle toujours `_changer_etat` : c'est le seul
## endroit qui lance les animations et remet le chrono de l'état à zéro.
##
## La PREPARATION est le moment de contrer ou d'esquiver. La créature ne
## tourne plus pendant ce temps : on peut passer dans son dos, ou s'éloigner
## pour que le coup rate. On peut aussi la frapper avant qu'elle frappe : une
## créature légère (ou moyenne, au deuxième coup) voit son attaque coupée.
## Voir `coups_pour_l_interrompre`.
##
## CHACUNE SON TOUR. Avant de préparer un coup, elle prend un jeton (voir
## `JetonsDAttaque`) : une seule créature à la fois prépare un coup au corps à
## corps contre le héros, et un seul tireur. Les autres attendent juste hors
## de leur portée, face au héros.
##
## Chaque créature a sa scène et un petit script qui commence par
## `extends Creature`. Elle règle ses chiffres dans l'inspecteur (PV, dégâts,
## vitesse...) et peut réécrire trois fonctions : `_frapper`,
## `_vitesse_de_poursuite` et `_pendant_attaque`. Le Rôdeur est l'exemple le
## plus court.
##
## La scène d'une créature doit contenir : `Collision`, `Modele/Glb` (le
## modèle .glb avec son AnimationPlayer), `Navigation` (un NavigationAgent3D)
## et `Alerte` (un Label3D « ! »).

enum Etat { APPARITION, POURSUITE, PREPARATION, ATTAQUE, ETOURDIE, MORTE }

const SCENE_TRACE: PackedScene = preload("res://scenes/effets/trace_coup/trace_coup.tscn")
const SCENE_IMPACT: PackedScene = preload("res://scenes/effets/impact/impact.tscn")

## Le choix de la cible (cahier des charges, « Le comportement des créatures »).
const DELAI_CHOIX_CIBLE: float = 0.6
## Le héros est « un peu prioritaire » : sa distance compte pour 80 %.
const PRIORITE_HEROS: float = 0.8
## Après un coup, elle attend entre 1,5 et 2,5 secondes avant d'en préparer un autre.
const PAUSE_MIN: float = 1.5
const PAUSE_MAX: float = 2.5

## Le coup touche à cet instant de l'animation `attaque` (voir animations_monstres.py).
## Elle prépare son coup quand la cible est à cette part de sa portée.
const PART_PORTEE_POUR_PREPARER: float = 0.85
## Elle s'arrête d'avancer quand la cible est à cette part de sa portée.
const PART_PORTEE_POUR_S_ARRETER: float = 0.7
## Largeur du coup de base (même sens que dans `ZonesTouche.cone`).
const OUVERTURE_COUP: float = 0.2

## La sortie du portail.
const DUREE_APPARITION: float = 0.7
const VITESSE_SORTIE: float = 3.5
const TAILLE_AU_DEPART: float = 0.2

## Déplacement.
const VITESSE_ROTATION: float = 8.0
## On redemande le chemin toutes les 0,25 s (pas à chaque image : inutile).
const DELAI_CHEMIN: float = 0.25
## Au-delà de sa portée + cette marge, elle regarde son chemin ; en dessous, sa cible.
const MARGE_REGARD: float = 3.0
## La force avec laquelle deux créatures trop proches se repoussent.
const FORCE_ECART: float = 4.0
## Sous cette vitesse, elle joue l'animation de repos.
const VITESSE_MINIMALE: float = 0.3

## La carte des chemins flotte à cette hauteur au-dessus du sol. Sans en tenir
## compte, une créature croit ne jamais atteindre une étape un peu plus haute
## que les autres, et reste plantée devant.
const HAUTEUR_DE_LA_CARTE: float = 0.5
## Une étape du chemin est atteinte à cette distance. Plus loin, elle couperait
## les virages et frotterait contre les coins.
const DISTANCE_D_UNE_ETAPE: float = 0.33
## Chacune son tour (voir `JetonsDAttaque`). Sans jeton, elle attend juste
## hors de sa portée, à `portee_attaque` + MARGE_D_ATTENTE, à un pas près
## (ECART_D_ATTENTE). Elle demande un jeton dès qu'elle est à moins de cette
## distance d'attente + MARGE_D_ENGAGEMENT. Trop près, elle recule à cette
## part de sa vitesse.
const MARGE_D_ATTENTE: float = 1.2
const ECART_D_ATTENTE: float = 0.4
const MARGE_D_ENGAGEMENT: float = 2.0
const PART_VITESSE_RECUL: float = 0.55
## Elle rend son jeton si elle n'a pas réussi à attaquer en ce temps (sa cible
## s'est enfuie, un mur la gêne...).
const DUREE_MAX_D_UN_JETON: float = 3.0

## Quand elle garde ses distances face à une cible qui bouge, elle avance une
## image, s'arrête une image, repart... Ses gestes suivent donc sa vitesse
## moyenne (sur DUREE_DE_LA_MOYENNE) : elle marche au pas de sa cible, au lieu
## d'hésiter vingt fois par seconde entre marcher et s'arrêter. Elle se met à
## marcher au-dessus de VITESSE_DE_DEPART, et s'arrête sous VITESSE_D_ARRET ou
## après DUREE_D_ARRET sans bouger. Ses déplacements, eux, ne changent pas.
const DUREE_DE_LA_MOYENNE: float = 0.15
const VITESSE_DE_DEPART: float = 0.5
const VITESSE_D_ARRET: float = 0.2
const DUREE_D_ARRET: float = 0.2

## Ce qui se voit.
const FONDU_ANIMATION: float = 0.12
const DUREE_FLASH: float = 0.12
const DUREE_SURSAUT: float = 0.25
## Une attaque coupée par un coup : elle sursaute plus longtemps, puis attend
## un peu avant de retenter sa chance.
const DUREE_INTERRUPTION: float = 0.45
const PAUSE_APRES_INTERRUPTION_MIN: float = 0.6
const PAUSE_APRES_INTERRUPTION_MAX: float = 1.1
## Touchée, elle penche du côté où le coup la pousse, puis se redresse.
## L'angle pour un coup d'épée normal, le plus grand angle, la vitesse du retour.
const ANGLE_PENCHE: float = 0.3
const ANGLE_PENCHE_MAX: float = 0.5
const FORCE_D_UN_COUP_NORMAL: float = 4.0
const VITESSE_REDRESSEMENT: float = 5.0
## Même une créature qui ne recule jamais (un boss) penche un peu.
const PART_PENCHE_SANS_RECUL: float = 0.25
## Figée par un coup (voir `GelDeCoup`), elle tremble un peu sur place.
const TREMBLEMENT_GEL: float = 0.035
const COULEUR_FLASH: Color = Color(1.0, 1.0, 1.0, 0.85)
const COULEUR_ALERTE: Color = Color("ff3020")
const OPACITE_ALERTE: float = 0.55
## Pendant la préparation d'un coup, le corps rougit à peine (le signe, c'est
## l'éclat sur l'arme : voir `EclatArme`, à la place de l'ancien « ! »).
const OPACITE_PREPARATION: float = 0.04
## L'éclat brille quand ce morceau de la préparation est passé (0,3 = au tiers).
const MOMENT_DE_L_ECLAT: float = 0.3
const VITESSE_PULSATION: float = 26.0
const DEBUT_ANNEAU: float = 0.8
const HAUTEUR_IMPACT: float = 1.0

## La mort : elle reste au sol un moment, puis rétrécit et disparaît.
const DELAI_DISPARITION: float = 1.4
const DUREE_DISPARITION: float = 0.45
const ETINCELLES_DISPARITION: int = 14
const COULEUR_DISPARITION: Color = Color("8a5cff")

## Les élites (cahier des charges, « Les créatures »).
const ELITE_TAILLE: float = 1.3
const ELITE_VIE: float = 2.6
const ELITE_DEGATS: float = 1.5
const ELITE_EXPERIENCE: int = 4
const ELITE_OPACITE: float = 0.22

@export_group("Chiffres du cahier des charges")
## Les PV retirés au héros par un coup.
@export var degats: int = 15
## Vitesse de marche, en mètres par seconde.
@export var vitesse: float = 3.0
## À quelle distance son coup touche.
@export var portee_attaque: float = 2.0
## Combien de temps elle prévient avant de frapper (rouge + « ! »).
@export var duree_avertissement: float = 0.6
## L'expérience donnée au héros quand elle meurt (servira à l'étape de la progression).
@export var experience: int = 1
## L'or qu'elle lâche en mourant (cahier des charges V33 : Rôdeur et Ombre 3,
## Mage 5, Colosse 12, un boss 150). Une élite en lâche trois fois plus.
@export var or_lache: int = 3

@export_group("Réglages")
## La vitesse à laquelle le héros est repoussé par son coup.
@export var recul_du_coup: float = 6.0
## Combien de temps dure le geste du coup, après l'avertissement.
@export var duree_attaque: float = 0.5
## Combien de temps après le début de l'attaque le coup touche. Il doit tomber
## pile quand l'arme arrive sur le héros dans l'animation « attaque ».
@export var moment_de_la_touche: float = 0.07
## Combien de coups il faut lui porter pendant qu'elle prévient pour couper
## son attaque (comme les petits ennemis d'Elden Ring, qui sursautent quand
## on les touche) :
##   1 = légère : le premier coup l'arrête (Rôdeur, Ombre, Mage) ;
##   2 = moyenne : son armure ne se met en place qu'à la fin de son
##       avertissement (voir `debut_de_l_armure`) : un coup avant l'arrête,
##       après elle encaisse le premier et le deuxième l'arrête (Garde) ;
##   0 = lourde : jamais. Seul son équilibre qui casse l'arrête (Colosse).
## Une fois son coup parti (état ATTAQUE), il va au bout. Mais juste après la
## touche, une créature légère ou moyenne sursaute de nouveau si on la
## frappe : c'est le moment de la punir.
@export var coups_pour_l_interrompre: int = 1
## Pour une créature moyenne : à partir de quelle part de son avertissement
## son armure tient (0,9 = les derniers 10 %). Avant, un seul coup l'arrête :
## un joueur qui réagit à son signal a le temps de la couper (mesuré : un
## joueur qui frappe 0,25 s après le début du signal touche 0,55 s après). 1 = pas d'armure
## avant la fin (rien ne change pour une créature légère ou lourde).
@export_range(0.0, 1.0) var debut_de_l_armure: float = 1.0
## Vrai : elle continue de viser sa cible pendant l'avertissement (le Mage).
@export var vise_pendant_preparation: bool = false
## Sa demi-largeur : deux créatures ne s'approchent pas plus que la somme de leurs rayons.
@export var rayon: float = 0.5
## À cette vitesse de marche, l'animation de marche est jouée à sa vitesse normale.
## (Ne sert plus qu'au geste « marche » d'une mise en scène : pour se déplacer,
## elle prend les allures de `DeplacementAnime`.)
@export var vitesse_de_l_animation: float = 3.0
## Les bras qui tiennent une arme (« R » = droit, « L » = gauche). En courant,
## ils gardent la pose de `geste_de_tenue`, pour que l'arme reste loin des jambes.
@export var bras_armes: Array[String] = ["R"]
## Le geste dont la première image donne la pose de ces bras.
@export var geste_de_tenue: StringName = &"repos"
## Ses propres gestes pour se déplacer, avec leur vitesse en m/s (voir
## `DeplacementAnime`). Vide : elle prend les allures communes, et ses bras
## armés gardent la pose de `geste_de_tenue`.
@export var gestes_propres: Dictionary[String, float] = {}

## L'état en cours de la machine à états.
var etat: Etat = Etat.POURSUITE
## Celui qu'elle poursuit (le héros, plus tard une ombre). `null` = personne.
var cible: Node3D = null
var est_elite: bool = false

var _temps_etat: float = 0.0          # Depuis combien de temps elle est dans cet état.
var _temps_avant_choix: float = 0.0   # Avant de rechoisir sa cible.
var _temps_avant_chemin: float = 0.0  # Avant de redemander son chemin.
var _pause_attaque: float = 0.0       # Avant de pouvoir préparer un nouveau coup.
var _a_frappe: bool = false           # Le coup de cette attaque est-il déjà parti ?
var _coups_pendant_preparation: int = 0  # Les coups reçus pendant qu'elle prévient.
var _attend_son_tour: bool = false    # Prête à frapper, mais une autre a le jeton.
var _temps_d_attente: float = 0.0     # Depuis combien de temps elle attend son tour.
var _temps_avec_jeton: float = 0.0    # Depuis combien de temps elle a son jeton.
var _temps_flash: float = 0.0
# Pour trouver la pointe de son arme (l'éclat qui prévient d'un coup).
var _garde_de_lame: GardeDeLame = null
var _a_brille: bool = false
var _temps_sursaut: float = 0.0       # Elle sursaute un instant quand elle est touchée.
var _angle_penche: float = 0.0        # De combien elle penche après un coup.
var _axe_penche: Vector3 = Vector3.RIGHT  # Autour de quoi elle penche (dans le monde).
var _direction_sortie: Vector3 = Vector3.ZERO
var _est_en_disparition: bool = false
var _taille: float = 1.0
# Un voile de couleur posé par-dessus le modèle : blanc quand elle est touchée,
# rouge quand elle va frapper.
var _voile: StandardMaterial3D = null
# Marcher, trotter, courir avec les bons gestes (voir `deplacement_anime.gd`).
var _deplacement: DeplacementAnime = null
var _vitesse_moyenne: float = 0.0     # Celle que montrent ses gestes (négative : elle recule).
var _temps_sans_bouger: float = 0.0
var _marche: bool = false             # Ses gestes la montrent-ils en train de marcher ?
var _position_du_modele: Vector3 = Vector3.ZERO   # Où est son modèle quand elle ne tremble pas.

@onready var _modele: Node3D = $Modele
var _squelette: Skeleton3D
var _corps_inerte: CorpsInerte
var _encaisse: EncaisserCoup
@onready var _animation: AnimationPlayer = $Modele/Glb/AnimationPlayer
@onready var _navigation: NavigationAgent3D = $Navigation
@onready var _alerte: Label3D = $Alerte


func _ready() -> void:
	super()  # Fait d'abord le `_ready` d'Ennemi (remplit les points de vie).
	_position_du_modele = _modele.position
	_voile = StandardMaterial3D.new()
	_voile.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_voile.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_voile.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	for maillage: MeshInstance3D in _modele.find_children("*", "MeshInstance3D", true, false):
		# Les poils et les tissus déchirés sont dessinés sur des rectangles en
		# partie transparents : le voile, lui, montrerait les rectangles entiers.
		if not maillage.name.begins_with("Franges"):
			maillage.material_overlay = _voile
	_alerte.visible = false
	_pause_attaque = randf_range(0.0, PAUSE_MIN)  # Elles ne frappent pas toutes en même temps.
	_deplacement = DeplacementAnime.installer(_animation, bras_armes, geste_de_tenue, false, gestes_propres)
	var squelette: Skeleton3D = _modele.find_children("*", "Skeleton3D", true, false)[0]
	# Ses pieds se posent sur le vrai sol (voir `pieds_au_sol.gd`).
	PiedsAuSol.installer(squelette, self)
	# Le haut de son corps encaisse les coups (voir `encaisser_coup.gd`).
	_encaisse = EncaisserCoup.installer(squelette)
	# Son arme ne rentre jamais dans son propre corps (voir `garde_de_lame.gd`).
	_garde_de_lame = GardeDeLame.installer_sur_une_creature(squelette, bras_armes)
	# Ce qui pend sur elle se balance (la lanterne du porte-lanterne).
	Pendants.installer(squelette)
	# À sa mort, son corps tombe vraiment (voir `corps_inerte.gd`) : préparé
	# dès maintenant pour ne rien fabriquer au moment de la mort.
	_squelette = squelette
	if _tombe_en_corps_inerte():
		_corps_inerte = CorpsInerte.preparer(squelette)
	_jouer(&"repos")
	# Si elle disparaît (fin de zone, fin de mesure...), son jeton est rendu.
	tree_exiting.connect(_rendre_son_jeton)
	_navigation.path_height_offset = HAUTEUR_DE_LA_CARTE
	_navigation.path_desired_distance = DISTANCE_D_UNE_ETAPE


func _process(delta: float) -> void:
	_temps_flash = maxf(0.0, _temps_flash - delta)
	_voile.albedo_color = _couleur_du_voile()
	# Figée par un coup : elle tremble un peu, comme sous le choc.
	if GelDeCoup.est_fige(self):
		_modele.position = _position_du_modele + Vector3(randf_range(-1.0, 1.0), 0.0,
				randf_range(-1.0, 1.0)) * TREMBLEMENT_GEL
	else:
		_modele.position = _position_du_modele
	# Elle se redresse peu à peu après un coup.
	_angle_penche *= exp(-VITESSE_REDRESSEMENT * delta)
	if etat != Etat.MORTE:
		var axe: Vector3 = (global_basis.inverse() * _axe_penche).normalized()
		_modele.quaternion = Quaternion(axe, _angle_penche)


# --- Ce que les autres peuvent demander ------------------------------------

## Fait sortir la créature d'un portail : elle avance vers `direction` en grandissant.
## À appeler juste après l'avoir ajoutée à la scène.
func apparaitre(direction: Vector3) -> void:
	_direction_sortie = _a_plat(direction)
	if not _direction_sortie.is_zero_approx():
		_direction_sortie = _direction_sortie.normalized()
		rotation.y = atan2(-_direction_sortie.x, -_direction_sortie.z)
	_changer_etat(Etat.APPARITION)
	_modele.scale = Vector3.ONE * TAILLE_AU_DEPART * _taille
	var grandir: Tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	grandir.tween_property(_modele, "scale", Vector3.ONE * _taille, DUREE_APPARITION * 0.8)


## Comme `apparaitre`, mais sans sortir d'un portail : elle est déjà là
## (une statue qui s'éveille, un saut depuis un balcon...). Elle joue son
## geste d'apparition à sa vraie taille, puis se bat.
func reveiller(direction: Vector3) -> void:
	_direction_sortie = _a_plat(direction)
	if not _direction_sortie.is_zero_approx():
		_direction_sortie = _direction_sortie.normalized()
		rotation.y = atan2(-_direction_sortie.x, -_direction_sortie.z)
	_changer_etat(Etat.APPARITION)


## Joue un geste du modèle tout de suite (pour une mise en scène).
func jouer_un_geste_de_mise_en_scene(nom: StringName, vitesse_de_lecture: float = 1.0) -> void:
	_jouer(nom, vitesse_de_lecture)


## Fige la créature dans son geste (une statue) ou la remet en mouvement.
func figer(est_figee: bool) -> void:
	_animation.speed_scale = 0.0 if est_figee else 1.0


## Rend la créature plus solide et plus forte (salles suivantes d'un donjon, difficulté).
## À appeler après l'avoir ajoutée à la scène.
func renforcer(facteur_vie: float, facteur_degats: float) -> void:
	points_de_vie_max = maxi(1, roundi(points_de_vie_max * facteur_vie))
	points_de_vie = points_de_vie_max
	degats = maxi(1, roundi(degats * facteur_degats))


## Transforme la créature en élite : plus grosse, voilée de rouge, 2,6 fois plus
## de PV, et elle frappe 1,5 fois plus fort.
func devenir_elite() -> void:
	est_elite = true
	_taille = ELITE_TAILLE
	_modele.scale = Vector3.ONE * _taille
	experience *= ELITE_EXPERIENCE
	renforcer(ELITE_VIE, ELITE_DEGATS)


# --- La machine à états (appelée à chaque image par Ennemi) ----------------

func _agir(delta: float) -> void:
	vitesse_voulue = Vector3.ZERO
	_temps_etat += delta
	_pause_attaque = maxf(0.0, _pause_attaque - delta)

	if etat != Etat.MORTE and etat != Etat.ETOURDIE and est_etourdi:
		_changer_etat(Etat.ETOURDIE)

	match etat:
		Etat.APPARITION:
			_agir_en_apparition()
		Etat.POURSUITE:
			_agir_en_poursuite(delta)
		Etat.PREPARATION:
			_agir_en_preparation(delta)
		Etat.ATTAQUE:
			_agir_en_attaque(delta)
		Etat.ETOURDIE:
			if not est_etourdi:
				_changer_etat(Etat.POURSUITE)
		Etat.MORTE:
			_agir_morte()

	if etat != Etat.MORTE and etat != Etat.APPARITION:
		vitesse_voulue += _ecart_avec_les_autres()


# Le seul endroit où l'état change. Il lance l'animation du nouvel état.
func _changer_etat(nouvel_etat: Etat) -> void:
	etat = nouvel_etat
	_temps_etat = 0.0
	_marche = false
	# Son attaque est finie ou coupée, elle est sonnée, ou morte : elle rend
	# son jeton (voir `JetonsDAttaque`). Elle le prend pendant la poursuite :
	# on ne revient jamais à la poursuite en le gardant.
	if etat != Etat.PREPARATION and etat != Etat.ATTAQUE:
		JetonsDAttaque.rendre(self)
	_alerte.visible = false   # Plus de « ! » : c'est l'éclat sur l'arme qui prévient.
	_a_brille = false
	match etat:
		Etat.APPARITION:
			_jouer(&"apparition")
		Etat.POURSUITE:
			_jouer(&"repos")
		Etat.PREPARATION:
			_coups_pendant_preparation = 0
			# L'animation est accélérée ou ralentie pour durer pile l'avertissement.
			var duree: float = _animation.get_animation(&"preparation").length
			_jouer(&"preparation", duree / maxf(0.05, duree_avertissement))
		Etat.ATTAQUE:
			_a_frappe = false
			_jouer(&"attaque")
			Sons.jouer("creature_attaque", global_position)
		Etat.ETOURDIE:
			_jouer(&"etourdi")
		Etat.MORTE:
			_jouer(&"mort")


func _agir_en_apparition() -> void:
	vitesse_voulue = _direction_sortie * VITESSE_SORTIE
	if _temps_etat >= DUREE_APPARITION:
		_changer_etat(Etat.POURSUITE)


func _agir_en_poursuite(delta: float) -> void:
	if _temps_sursaut > 0.0:
		_temps_sursaut -= delta
		return  # Elle vient d'être touchée : elle marque un temps d'arrêt.

	_temps_avant_choix -= delta
	if _temps_avant_choix <= 0.0 or not is_instance_valid(cible):
		_temps_avant_choix = DELAI_CHOIX_CIBLE
		cible = _choisir_cible()
	if cible == null:
		_jouer(&"repos")
		return

	var vers_cible: Vector3 = _a_plat(cible.global_position - global_position)
	var distance: float = vers_cible.length()

	# Chacune son tour (voir `JetonsDAttaque`) : prête à frapper, elle demande
	# un jeton dès qu'elle arrive près de sa cible. Sans jeton, elle attend à
	# bonne distance (voir `_vitesse_de_poursuite`).
	var a_son_tour: bool = JetonsDAttaque.porte_un_jeton(self)
	var est_prete: bool = _pause_attaque <= 0.0
	if est_prete and not a_son_tour and distance <= _distance_d_attente() + MARGE_D_ENGAGEMENT:
		a_son_tour = JetonsDAttaque.prendre(self, cible, _sorte_d_attaque(), _temps_d_attente, _est_vue())
		_temps_avec_jeton = 0.0
		_temps_d_attente = 0.0 if a_son_tour else _temps_d_attente + delta
	_attend_son_tour = est_prete and not a_son_tour
	if a_son_tour:
		# Elle ne garde pas son jeton si elle n'arrive pas à rejoindre sa cible.
		_temps_avec_jeton += delta
		if _temps_avec_jeton > DUREE_MAX_D_UN_JETON:
			JetonsDAttaque.rendre(self)
			a_son_tour = false
		elif distance <= portee_attaque * PART_PORTEE_POUR_PREPARER:
			_tourner_vers(vers_cible, 1.0)  # Elle fait face d'un coup, puis ne tourne plus.
			_changer_etat(Etat.PREPARATION)
			return

	_temps_avant_chemin -= delta
	vitesse_voulue = _vitesse_de_poursuite(vers_cible, distance)

	# De loin, elle regarde où elle va. De près, elle regarde sa cible.
	var regarde_son_chemin: bool = distance > portee_attaque + MARGE_REGARD \
			and vitesse_voulue.length() > VITESSE_MINIMALE
	_tourner_vers(vitesse_voulue if regarde_son_chemin else vers_cible, VITESSE_ROTATION * delta)

	# Repos, marche, trot ou course : le geste qui va avec sa vitesse. Si elle
	# recule en regardant sa cible (le Mage), le geste est joué à l'envers.
	var recule: bool = vitesse_voulue.dot(direction_regard()) < 0.0
	_animer_le_deplacement(vitesse_voulue.length() * (-1.0 if recule else 1.0), delta)


# Joue la marche ou le repos d'après sa vitesse moyenne (voir DUREE_DE_LA_MOYENNE).
func _animer_le_deplacement(vitesse_du_moment: float, delta: float) -> void:
	if _temps_etat <= delta:
		_vitesse_moyenne = vitesse_du_moment  # Elle vient de changer d'état : rien à moyenner.
	_vitesse_moyenne = lerpf(vitesse_du_moment, _vitesse_moyenne, exp(-delta / DUREE_DE_LA_MOYENNE))
	_temps_sans_bouger = 0.0 if absf(vitesse_du_moment) > VITESSE_MINIMALE else _temps_sans_bouger + delta
	# En plein demi-tour (elle avançait, elle recule), sa vitesse moyenne passe
	# par zéro : elle bouge encore, elle ne s'arrête pas.
	var est_lente: bool = absf(_vitesse_moyenne) < VITESSE_D_ARRET and _temps_sans_bouger > 0.0
	if est_lente or _temps_sans_bouger >= DUREE_D_ARRET:
		_marche = false
	elif absf(_vitesse_moyenne) > VITESSE_DE_DEPART:
		_marche = true
	if not _marche:
		_deplacement.animer(0.0)
		return
	# Au moins la vitesse de la marche la plus lente que `animer` sait montrer.
	var montree: float = maxf(absf(_vitesse_moyenne), DeplacementAnime.VITESSE_MINIMALE)
	_deplacement.animer(montree * signf(_vitesse_moyenne))


func _agir_en_preparation(delta: float) -> void:
	if vise_pendant_preparation and is_instance_valid(cible):
		_tourner_vers(_a_plat(cible.global_position - global_position), VITESSE_ROTATION * delta)
	if not _a_brille and _temps_etat >= duree_avertissement * MOMENT_DE_L_ECLAT:
		_a_brille = true
		faire_briller_l_arme()
	if _temps_etat >= duree_avertissement:
		_changer_etat(Etat.ATTAQUE)


func _agir_en_attaque(delta: float) -> void:
	_pendant_attaque(delta)
	if not _a_frappe and _temps_etat >= moment_de_la_touche:
		_a_frappe = true
		_frapper()
	if _temps_etat >= duree_attaque:
		_pause_attaque = randf_range(PAUSE_MIN, PAUSE_MAX)
		_changer_etat(Etat.POURSUITE)


func _agir_morte() -> void:
	if _temps_etat >= DELAI_DISPARITION and not _est_en_disparition:
		_est_en_disparition = true
		_creer_impact(COULEUR_DISPARITION, ETINCELLES_DISPARITION)
		var retrecir: Tween = create_tween()
		if _corps_inerte != null and _corps_inerte.is_inside_tree():
			# Le corps est tenu par la physique, pas par le modèle : on fait
			# rétrécir ses maillages autour de l'endroit où il est tombé.
			retrecir.tween_method(_retrecir_le_corps.bind(_corps_inerte.centre(), _maillages_au_depart()),
					1.0, 0.01, DUREE_DISPARITION)
		else:
			retrecir.tween_property(_modele, "scale", Vector3.ONE * 0.01, DUREE_DISPARITION)
		retrecir.tween_callback(queue_free)


# --- À réécrire dans une créature si elle fait autrement -------------------

## Le coup. Par défaut : une part de tarte devant elle, de la longueur de sa portée.
func _frapper() -> void:
	_montrer_trace(portee_attaque, OUVERTURE_COUP)
	_blesser(ZonesTouche.cone(get_world_3d(), global_position, direction_regard(),
			portee_attaque, OUVERTURE_COUP, ZonesTouche.MASQUE_HEROS))


## La vitesse qu'elle veut avoir pendant la poursuite. Par défaut : elle suit
## son chemin vers la cible, et s'arrête quand elle est assez près.
## Ce n'est pas son tour (`_attend_son_tour`) : elle reste juste hors de sa
## portée, face à sa cible, et recule si la cible s'approche.
func _vitesse_de_poursuite(vers_cible: Vector3, distance: float) -> Vector3:
	if _attend_son_tour:
		var distance_voulue: float = _distance_d_attente()
		if distance < distance_voulue - ECART_D_ATTENTE:
			return -vers_cible.normalized() * vitesse * PART_VITESSE_RECUL
		if distance <= distance_voulue + ECART_D_ATTENTE:
			return Vector3.ZERO
	if distance <= portee_attaque * PART_PORTEE_POUR_S_ARRETER:
		return Vector3.ZERO
	return _direction_vers(cible.global_position) * vitesse


## La sorte de jeton qu'elle prend pour attaquer (voir `JetonsDAttaque`).
## Le Mage, qui tire de loin, prend un jeton DISTANCE.
func _sorte_d_attaque() -> JetonsDAttaque.Sorte:
	return JetonsDAttaque.Sorte.CORPS_A_CORPS


## Appelé à chaque image pendant l'état ATTAQUE (le bond du Rôdeur, par exemple).
func _pendant_attaque(_delta: float) -> void:
	pass


# --- Réactions aux coups reçus (appelées par Ennemi) -----------------------

func _quand_blesse(coup: Coup) -> void:
	_temps_flash = DUREE_FLASH
	# Son corps part dans le sens du coup : elle bascule autour de l'axe
	# couché en travers de cette direction.
	if not coup.direction.is_zero_approx():
		_axe_penche = Vector3.UP.cross(coup.direction).normalized()
		var force: float = maxf(1.0, coup.force_recul) / FORCE_D_UN_COUP_NORMAL
		_angle_penche = minf(ANGLE_PENCHE_MAX, ANGLE_PENCHE * force) \
				* lerpf(PART_PENCHE_SANS_RECUL, 1.0, clampf(facteur_recul, 0.0, 1.0))
		if _encaisse != null:
			_encaisse.recevoir(coup.direction, force)
	# Ce que le coup fait à ce qu'elle était en train de faire. (Sonnée, elle
	# passe déjà à l'état ETOURDIE : rien de plus à faire ici.)
	if points_de_vie <= 0 or est_etourdi or coup.est_sans_reaction:
		return
	match etat:
		Etat.POURSUITE:
			_sursauter(DUREE_SURSAUT)
		Etat.PREPARATION:
			# Elle prévient : selon sa sorte, ce coup peut couper son attaque.
			_coups_pendant_preparation += 1
			var part: float = _temps_etat / maxf(0.05, duree_avertissement)
			if coups_pour_l_interrompre > 0 and (part < debut_de_l_armure \
					or _coups_pendant_preparation >= coups_pour_l_interrompre):
				_etre_interrompue()
		Etat.ATTAQUE:
			# Son coup est parti : il va au bout. Mais une fois la touche passée,
			# elle se relève de son geste : légère ou moyenne, elle sursaute.
			if _a_frappe and coups_pour_l_interrompre > 0:
				_etre_interrompue()


# Un sursaut : elle marque un temps d'arrêt et joue son geste « touché ».
func _sursauter(duree: float) -> void:
	_temps_sursaut = duree
	_animation.speed_scale = 1.0
	_animation.play(&"touche", DeplacementAnime.duree_du_fondu(_animation.current_animation, &"touche") * 0.5)


# Son attaque est coupée : elle sursaute (le recul du coup la repousse),
# reprend la poursuite, et attend un peu avant de préparer un autre coup.
func _etre_interrompue() -> void:
	_pause_attaque = maxf(_pause_attaque,
			randf_range(PAUSE_APRES_INTERRUPTION_MIN, PAUSE_APRES_INTERRUPTION_MAX))
	_changer_etat(Etat.POURSUITE)
	_sursauter(DUREE_INTERRUPTION)


# Prise dans la glace : elle s'arrête au milieu de son geste, et l'attaque
# qu'elle préparait est perdue. En sortant, elle est encore sonnée un instant.
func _quand_gelee(est_prise: bool) -> void:
	_changer_etat(Etat.ETOURDIE)
	if est_prise:
		_animation.pause()


func _quand_mort(coup: Coup) -> void:
	_changer_etat(Etat.MORTE)
	if _corps_inerte != null:
		var direction: Vector3 = coup.direction if coup != null and not coup.direction.is_zero_approx() \
				else -direction_regard()
		var force: float = (coup.force_recul if coup != null else FORCE_D_UN_COUP_NORMAL) / FORCE_D_UN_COUP_NORMAL
		get_tree().create_timer(CorpsInerte.DEBUT_DU_LACHER).timeout.connect(
				_lacher_le_corps.bind(direction, force))
	# Plus personne ne peut la toucher ni la viser, mais elle reste posée sur le sol.
	collision_layer = 0
	remove_from_group(&"ennemis")
	Evenements.ennemi_tue.emit(self)


## Vrai si son corps tombe vraiment à sa mort (voir `corps_inerte.gd`).
## Un boss, qui a sa propre fin, répond faux.
func _tombe_en_corps_inerte() -> bool:
	return true


func _lacher_le_corps(direction: Vector3, force: float) -> void:
	if not is_inside_tree() or _est_en_disparition:
		return
	if not _corps_inerte.lacher(_squelette, direction, force):
		return
	# Les autres retouches du squelette (pieds, garde de lame, regard)
	# s'arrêtent ; la cape et ce qui pend continuent de flotter, après la
	# chute du corps.
	for retouche: Node in _squelette.get_children():
		if retouche is SpringBoneSimulator3D or retouche is TissuSouple:
			_squelette.move_child(_corps_inerte, retouche.get_index())
		elif retouche is SkeletonModifier3D and retouche != _corps_inerte and retouche != _corps_inerte.taille:
			(retouche as SkeletonModifier3D).active = false
	_squelette.move_child(_corps_inerte.taille, _corps_inerte.get_index() + 1)


func _maillages_au_depart() -> Dictionary:
	var departs: Dictionary = {}
	for maillage: MeshInstance3D in _modele.find_children("*", "MeshInstance3D", true, false):
		departs[maillage] = maillage.transform
	return departs


func _retrecir_le_corps(taille: float, centre: Vector3, departs: Dictionary) -> void:
	for maillage: MeshInstance3D in departs:
		if not is_instance_valid(maillage):
			continue
		var pivot: Vector3 = maillage.get_parent().global_transform.affine_inverse() * centre
		maillage.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * taille),
				pivot - pivot * taille) * departs[maillage]


# --- Outils pour les créatures ---------------------------------------------

## Là où elle attend son tour : juste hors de sa portée.
func _distance_d_attente() -> float:
	return portee_attaque + MARGE_D_ATTENTE


## Vrai si la caméra du joueur la voit (sinon, elle attend plus longtemps
## son tour : on n'est presque jamais frappé par ce qu'on ne voit pas).
func _est_vue() -> bool:
	var camera: Camera3D = get_viewport().get_camera_3d()
	return camera == null or camera.is_position_in_frustum(global_position + Vector3.UP)


func _rendre_son_jeton() -> void:
	JetonsDAttaque.rendre(self)


## Le nom d'un de ses coups, pour la fiche (`Coup.nom`) : « Rodeur », ou
## « MageNeant/pilier » si elle a plusieurs gestes.
func nom_du_coup(geste: StringName = &"") -> StringName:
	var sorte: String = (get_script() as Script).get_global_name()
	return StringName(sorte if geste == &"" else sorte + "/" + geste)


## Envoie la fiche du coup à chaque cible de la liste.
func _blesser(cibles: Array[Node3D], multiplicateur: float = 1.0) -> void:
	for touche: Node3D in cibles:
		if not touche.has_method("recevoir_coup"):
			continue
		var coup: Coup = Coup.new()
		coup.degats = maxi(1, roundi(degats * multiplicateur))
		coup.direction = _a_plat(touche.global_position - global_position).normalized()
		if coup.direction.is_zero_approx():
			coup.direction = direction_regard()
		coup.force_recul = recul_du_coup
		coup.attaquant = self
		coup.nom = nom_du_coup()
		touche.recevoir_coup(coup)


## Dessine au sol la zone du coup (la même forme que celle qui blesse).
func _montrer_trace(portee: float, ouverture: float, debut: float = TraceCoup.DEBUT_CONE) -> void:
	var trace: TraceCoup = SCENE_TRACE.instantiate()
	add_child(trace)
	trace.global_transform = Transform3D(Basis.looking_at(direction_regard(), Vector3.UP), global_position)
	trace.montrer_cone(portee, ouverture, COULEUR_ALERTE, debut)


## La direction à prendre pour aller à `destination` en contournant les
## obstacles. Le nœud `Navigation` calcule le chemin sur le « navmesh » de la
## zone (la carte des endroits où l'on peut marcher). Si la destination est hors
## de la carte (le héros contre un mur, au milieu des chaises), elle suit quand
## même le chemin jusqu'au point le plus proche. Au bout du chemin, ou s'il n'y a
## pas de carte, elle va tout droit.
func _direction_vers(destination: Vector3) -> Vector3:
	if _temps_avant_chemin <= 0.0:
		_temps_avant_chemin = DELAI_CHEMIN
		_navigation.target_position = destination
	var etape: Vector3 = _navigation.get_next_path_position()
	var fleche: Vector3 = _a_plat(etape - global_position)
	# En haut d'une rampe, la carte flotte un peu plus haut qu'ailleurs : la créature
	# est sur cette étape, mais `Navigation` la croit à côté. On vise la suivante,
	# sinon elle s'arrête là pour toujours.
	var chemin: PackedVector3Array = _navigation.get_current_navigation_path()
	var suivante: int = _navigation.get_current_navigation_path_index() + 1
	while fleche.length() < DISTANCE_D_UNE_ETAPE and suivante < chemin.size():
		fleche = _a_plat(chemin[suivante] - global_position)
		suivante += 1
	if _navigation.is_navigation_finished() or fleche.length() < 0.05:
		fleche = _a_plat(destination - global_position)
	if fleche.length() < 0.001:
		return Vector3.ZERO
	return fleche.normalized()


## Se tourne vers `fleche`. `part` : 1 = d'un seul coup, moins = en douceur.
func _tourner_vers(fleche: Vector3, part: float) -> void:
	if fleche.length() < 0.001:
		return
	var angle_voulu: float = atan2(-fleche.x, -fleche.z)
	rotation.y = lerp_angle(rotation.y, angle_voulu, minf(1.0, part))


## Joue une animation, sans la relancer si elle joue déjà.
func _jouer(nom: StringName, vitesse_de_lecture: float = 1.0) -> void:
	_animation.speed_scale = vitesse_de_lecture
	if _animation.current_animation != nom:
		_animation.play(nom, DeplacementAnime.duree_du_fondu(_animation.current_animation, nom))


## Couche une flèche sur le sol (on oublie la hauteur).
func _a_plat(fleche: Vector3) -> Vector3:
	return Vector3(fleche.x, 0.0, fleche.z)


func _creer_impact(couleur: Color, nombre: int) -> void:
	var impact: Impact = SCENE_IMPACT.instantiate()
	add_child(impact)
	impact.global_position = global_position + Vector3.UP * HAUTEUR_IMPACT
	impact.lancer(couleur, nombre)


# --- Privé -----------------------------------------------------------------

# La cible la plus proche parmi le héros et les ombres alliées (le groupe
# `ombres` est encore vide : il servira à l'étape de l'armée d'ombres).
func _choisir_cible() -> Node3D:
	var meilleure: Node3D = null
	var meilleure_distance: float = INF
	var candidats: Array[Node] = get_tree().get_nodes_in_group(&"heros")
	candidats.append_array(get_tree().get_nodes_in_group(&"ombres"))
	for candidat: Node in candidats:
		var corps: Node3D = candidat as Node3D
		if corps == null or corps.get("est_mort") == true:
			continue
		var distance: float = global_position.distance_to(corps.global_position)
		if corps.is_in_group(&"heros"):
			distance *= PRIORITE_HEROS
		if distance < meilleure_distance:
			meilleure = corps
			meilleure_distance = distance
	return meilleure


# Les créatures se poussent entre elles pour ne pas se superposer : chaque
# voisine trop proche ajoute une petite poussée qui l'éloigne.
func _ecart_avec_les_autres() -> Vector3:
	var poussee: Vector3 = Vector3.ZERO
	for voisine: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var autre: Creature = voisine as Creature
		if autre == null or autre == self:
			continue
		var ecart: Vector3 = _a_plat(global_position - autre.global_position)
		var distance_voulue: float = rayon + autre.rayon
		var distance: float = ecart.length()
		if distance < distance_voulue and distance > 0.001:
			poussee += ecart / distance * (distance_voulue - distance) / distance_voulue
	return poussee * FORCE_ECART


func _couleur_du_voile() -> Color:
	if _temps_flash > 0.0:
		return COULEUR_FLASH
	if etat == Etat.PREPARATION:
		# De plus en plus rouge, en clignotant, jusqu'au coup.
		var avancement: float = clampf(_temps_etat / maxf(0.05, duree_avertissement), 0.0, 1.0)
		return Color(COULEUR_ALERTE, OPACITE_PREPARATION * avancement)
	if est_elite and etat != Etat.MORTE:
		return Color(COULEUR_ALERTE, ELITE_OPACITE)
	return Color(1.0, 1.0, 1.0, 0.0)


## Un reflet de lumière sur la pointe de son arme : il va frapper.
## (Sans arme, le reflet brille dans sa main ou devant sa tête.)
func faire_briller_l_arme(taille: float = 1.0) -> void:
	var zone: Node = Partie.zone_actuelle if Partie.zone_actuelle != null else get_parent()
	EclatArme.lancer(zone, _pointe_de_l_arme(), taille)


func _pointe_de_l_arme() -> Vector3:
	if _garde_de_lame != null and _squelette != null and not _garde_de_lame.lames().is_empty():
		var lame: Dictionary = _garde_de_lame.lames()[0]
		var os: Transform3D = _squelette.global_transform * _squelette.get_bone_global_pose(lame["os"])
		return os * (lame["pointe"] as Vector3)
	return global_position + Vector3.UP * 1.6 + direction_regard() * 0.4

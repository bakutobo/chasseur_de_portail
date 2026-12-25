extends Node
class_name AnimationHeros
## AnimationHeros : choisit le geste que le corps du héros joue.
##
## Les gestes ne sont plus fabriqués par script : ils viennent de deux packs
## d'animations faites par un animateur (Quaternius, licence CC0, voir
## `assets/animations/quaternius/`). Le modèle du héros contient déjà le
## premier pack ; ce script y ajoute le second, sous le nom « ual2 ».
##
## Le script du héros dit ce que le héros FAIT (il avance à telle vitesse, il
## est en l'air, il frappe...) et ce script choisit le geste. Il est toujours
## dans un seul de ces quatre états :
##
##     DEPLACEMENT   repos, marche, course, sprint, en l'air : suit la vitesse
##     GESTE         un geste qu'on ne peut pas couper (frappe, roulade, coup reçu)
##     RETOUR        la fin d'un geste : on peut la couper en se déplaçant
##     KO            au sol, jusqu'à la renaissance
##
## L'AVANCÉE : dans certains gestes (les coups d'épée), l'animateur a fait
## avancer le personnage, en déplaçant l'os « Root » (la racine du squelette).
## Si on jouait le geste tel quel, le corps avancerait mais pas le héros (sa
## collision, sa caméra), puis il reviendrait d'un coup en arrière. On demande
## donc à Godot de ne pas bouger cet os et de nous dire à la place de combien
## il aurait bougé (`root_motion_track`). Le script du héros déplace alors le
## héros en entier (`prendre_deplacement`).

enum Etat { DEPLACEMENT, GESTE, RETOUR, KO }

## Les deux packs de gestes. Le premier est rangé sans nom (on écrit `Walk`),
## le second sous le nom « ual2 » (on écrit `ual2/Sword_Block`).
const PACK_1: PackedScene = preload("res://assets/animations/quaternius/ual1_standard.glb")
const PACK_2: PackedScene = preload("res://assets/animations/quaternius/ual2_standard.glb")
const PACK_CHEVALIER: PackedScene = preload("res://assets/animations/chevalier/gestes_chevalier.glb")
const NOM_PACK_1: StringName = &""
const NOM_PACK_2: StringName = &"ual2"
## Les gestes faits pour ce jeu (on écrit `chevalier/Roulade`).
const NOM_PACK_CHEVALIER: StringName = &"chevalier"

## LES ESQUIVES. Vers l'avant, c'est une roulade. Quand le héros cible un
## ennemi, c'est un pas rapide sur le côté ou en arrière, sans le quitter des yeux.
const ROULADE: StringName = &"chevalier/Roulade"
const PAS_GAUCHE: StringName = &"chevalier/Pas_Gauche"
const PAS_DROITE: StringName = &"chevalier/Pas_Droite"
const PAS_ARRIERE: StringName = &"chevalier/Pas_Arriere"
const VITESSE_ROULADE: float = 1.2
## De combien le héros a avancé, en mètres, tous les 0,05 s du geste. Le héros
## suit cette courbe (et pas une vitesse fixe), sinon ses pieds glisseraient.
const PAS_DE_TEMPS_DE_L_AVANCE: float = 0.05
const AVANCE_ROULADE: Array[float] = [
	0.0, 0.108, 0.302, 0.573, 0.895, 1.211, 1.534, 1.868, 2.188, 2.474, 2.752, 3.01,
	3.213, 3.341, 3.443, 3.515, 3.551, 3.576, 3.594, 3.6, 3.6, 3.6,
]
const AVANCE_PAS: Array[float] = [
	0.0, 0.1, 0.497, 0.989, 1.486, 1.829, 2.028, 2.133, 2.193, 2.2, 2.2, 2.2, 2.2,
]

## LA PERCÉE (Fruit de Braise, voir `fruit_braise.gd`). Le geste du pack est une
## fente suivie d'un grand coup vers l'arrière. On ne joue pas ses trois parties
## à la même vitesse : il arme vite, reste en fente la lame tendue droit devant
## pendant tout l'élan, puis laisse partir la fin du geste.
const PERCEE: StringName = &"ual2/Sword_Dash_RM"
const DUREE_POUR_ARMER_LA_PERCEE: float = 0.16
## Les moments du geste, en secondes : le début, la lame tendue, la fin de la tenue.
const PERCEE_DEBUT: float = 0.05
const PERCEE_LAME_TENDUE: float = 0.31
const PERCEE_FIN_DE_LA_TENUE: float = 0.34
const VITESSE_FIN_DE_PERCEE: float = 1.6
## Après l'élan, il ne peut pas couper la fin du geste avant ce temps.
const PERCEE_REPRISE: float = 0.22
const DIRECTION_LAME_TENDUE: Vector3 = Vector3(0.0, -0.05, 1.0)
const VITESSE_LAME_TENDUE: float = 14.0

## LA POTION se boit debout ou en marchant : seuls le dos, la tête et le bras
## gauche suivent le geste. Les moments, en secondes depuis le début du geste :
const POTION: StringName = &"chevalier/Potion"
const OS_DE_LA_POTION: Array[String] = ["Spine", "Chest", "UpperChest", "Neck", "Head", "Left"]
const OS_DES_JAMBES: Array[String] = ["LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "LeftToes"]
const POTION_FIOLE_SORTIE: float = 0.34
const POTION_BOUCHON_SAUTE: float = 0.6
const POTION_FIOLE_VIDE: float = 1.4
const POTION_FIOLE_RANGEE: float = 1.96
const POTION_FONDU: float = 0.15

## Les gestes qui tournent en boucle.
const EN_BOUCLE: Array[StringName] = [
	&"Idle", &"Sword_Idle", &"Walk", &"Jog_Fwd", &"Sprint", &"Jump",
]
## Les os du bras qui tient l'épée, et les gestes pendant lesquels on le
## garde à l'écart du corps (voir `bras_arme.gd`).
const OS_DU_BRAS_ARME: Array[StringName] = [
	&"RightShoulder", &"RightUpperArm", &"RightLowerArm", &"RightHand",
]
## Le bras qui tient le bouclier. Bouclier levé, il prend la pose du geste
## « Idle_Shield » du pack 2, quel que soit le geste du reste du corps.
const OS_DU_BRAS_BOUCLIER: Array[StringName] = [
	&"LeftShoulder", &"LeftUpperArm", &"LeftLowerArm", &"LeftHand",
]
const GESTE_DU_BOUCLIER: StringName = &"ual2/Idle_Shield"
const VITESSE_BRAS_BOUCLIER: float = 5.0
## Quand le bras cède, il chancelle plus lentement que sous un coup reçu.
const VITESSE_BRAS_QUI_CEDE: float = 0.75
## Le bouclier passe du dos au bras quand le bras est levé à ce point (0 à 1).
const BOUCLIER_PRIS: float = 0.3
const GESTES_BRAS_ARME: Array[StringName] = [&"Walk", &"Jog_Fwd", &"Sprint", &"Jump", &"Jump_Land"]
## La vitesse à laquelle le bras passe d'une tenue à l'autre (par seconde).
const VITESSE_BRAS_ARME: float = 6.0
## Debout au repos, épée en main : la lame pointe vers le sol, devant lui et
## un peu à droite, loin des jambes (X = sa gauche, Y = le haut, Z = devant).
const DIRECTION_LAME_BASSE: Vector3 = Vector3(-0.32, -0.62, 0.72)

## LE FOURREAU. Sortir ou ranger l'épée dure ce temps. Le geste est fait par
## calcul : la main droite va chercher la poignée à la hanche gauche, tire
## l'épée le long du fourreau, puis le bras reprend sa place. Les jambes
## continuent leur geste : on peut dégainer en courant.
const DUREE_FOURREAU: float = 0.9
## Les étapes du geste, de 0 (épée rangée) à 1 (épée sortie) :
## avant ce moment la main va vers la poignée, et l'épée est au fourreau...
const MOMENT_MAIN_SUR_LA_POIGNEE: float = 0.42
## ...puis elle tire l'épée jusqu'à ce moment, et enfin le bras se replace.
const MOMENT_EPEE_SORTIE: float = 0.68
## De combien la main tire l'épée le long du fourreau (en mètres).
const LONGUEUR_TIREE: float = 0.5
## Entre sa place de repos et la poignée, la main passe par ce point, devant
## le ventre (X = vers la gauche du héros, Y = vers le haut, Z = devant lui).
const DEVANT_LE_VENTRE: Vector3 = Vector3(-0.2, 1.02, 0.4)
## La part du trajet pendant laquelle la main rejoint ce point (0 à 1).
const PART_POUR_PRENDRE_LA_MAIN: float = 0.45
## Où va le coude pendant le geste (repère du squelette).
const POSITION_DU_COUDE: Vector3 = Vector3(-0.75, 0.75, 0.15)
## Le premier quart de l'épée est le manche (comme dans `armes.gd`).
const PART_DU_MANCHE_EPEE: float = 0.25
## CE QUI PEND SUR LE HÉROS a une vraie physique (voir `tissu_souple.gd`).
## Une ligne par pièce : le début du nom de ses os, à quel point chaque os
## revient à sa place (du haut vers le bas), et le frein de l'air.
const TISSUS: Array[Array] = [
	["Cape", [14.0, 5.0, 1.6, 0.9, 0.6], 3.2],
	["Fourreau", [40.0], 6.0],
	["Tabard", [14.0, 5.0, 1.6], 3.2],
	["Plumet", [60.0, 25.0, 12.0], 3.2],
]
## Le tabard passe devant la jupe de maille, plus large que les cuisses : des
## rayons plus grands, sinon la maille le traverse dès qu'une jambe avance.
const CORPS_SOUS_LE_TABARD: Array = [
	["Hips", "UpperChest", 0.17],
	["LeftUpperLeg", "LeftLowerLeg", 0.20], ["RightUpperLeg", "RightLowerLeg", 0.20],
	["LeftLowerLeg", "LeftFoot", 0.10], ["RightLowerLeg", "RightFoot", 0.10],
]
## L'os que l'animateur déplace pour faire avancer le corps.
const PISTE_RACINE: NodePath = ^"%GeneralSkeleton:Root"

## À quelle vitesse (en m/s) chaque geste de déplacement a été animé. On joue
## le geste plus ou moins vite pour que les pieds suivent le sol sans glisser.
const VITESSE_DU_GESTE_MARCHE: float = 1.1
const VITESSE_DU_GESTE_COURSE: float = 3.2
const VITESSE_DU_GESTE_SPRINT: float = 4.6
## En dessous : repos. Entre les deux : marche. Au-dessus : course.
const VITESSE_MINIMALE: float = 0.25
const VITESSE_DE_COURSE: float = 2.2

## Les fondus : le temps pour passer en douceur d'un geste à l'autre.
const FONDU_DEPLACEMENT: float = 0.22
const FONDU_GESTE: float = 0.1
const FONDU_RETOUR: float = 0.25
## On peut couper un retour en se déplaçant, mais pas avant ce délai.
const DELAI_AVANT_DE_COUPER: float = 0.2
## Après un coup, une parade ou un coup reçu, le héros reste en garde de combat
## pendant ce temps. Ensuite il se redresse : hors combat, il se tient droit.
const DUREE_EN_GARDE_APRES_COMBAT: float = 4.0
const FONDU_GARDE: float = 0.45
## Un saut plus court que ça ne joue pas de geste d'atterrissage.
const DUREE_MINIMALE_EN_L_AIR: float = 0.25

var etat: Etat = Etat.DEPLACEMENT

var _joueur: AnimationPlayer = null
var _squelette: Skeleton3D = null
var _bras_arme: BrasArme = null
var _lame_basse: TenueDeLame = null
var _bras_bouclier: BrasBouclier = null
var _a_le_bras_a_bout: bool = false
## Fait participer tout le corps à un coup de poing (voir `elan_du_corps.gd`).
var _elan: ElanDuCorps = null
# Le geste du fourreau (voir « LE FOURREAU »).
var _bras_vers_le_fourreau: TwoBoneIK3D = null
var _main_sur_le_fourreau: TenueDeLame = null
var _cible_de_la_main: Marker3D = null
# Empêche l'épée d'entrer dans le corps du héros (voir `garde_de_lame.gd`).
var _garde_de_lame: GardeDeLame = null
## Pose le corps quand le héros a un arc (commandé par `arc_heros.gd`).
var geste_de_l_arc: GesteDeLArc = null
## Vrai quand il recule en visant à l'arc : la marche se joue à l'envers.
var marche_a_reculons: bool = false
var _encaisse: EncaisserCoup = null
# Le geste de la potion, et où on en est (moins que 0 : il ne boit pas).
var _geste_potion: GesteDuHaut = null
var _temps_potion: float = -1.0
# La percée : le temps depuis son début (moins que 0 : il n'en fait pas), la
# durée de son élan, et ce qui tient la lame droit devant.
var _temps_percee: float = -1.0
var _duree_elan_percee: float = 0.0
var _lame_tendue: TenueDeLame = null
var _fourreau: float = 0.0           # 0 = épée rangée, 1 = épée sortie.
var _fourreau_voulu: float = 0.0  # Pour remarquer le moment où le héros change d'avis.
var _epee_en_main: bool = false
var _modele: Node3D = null
var _temps_bloque: float = 0.0       # Temps avant la fin de la partie qu'on ne coupe pas.
var _temps_dans_le_retour: float = 0.0
var _geste_de_retour: StringName = &""
var _duree_du_vol: float = 0.0
var _est_arme: bool = false
var _temps_depuis_le_combat: float = 100.0   # Grand = le héros n'est pas en combat.
# L'avancée du geste pas encore donnée au héros (voir « L'AVANCÉE »).
var _deplacement_local: Vector3 = Vector3.ZERO

## Le modèle 3D du héros (il contient l'AnimationPlayer et le squelette).
@export var chemin_du_modele: NodePath = ^"../Visuel/HerosGlb"
## Les deux épées qu'on voit : celle dans la main, celle dans le fourreau.
## Une seule est visible à la fois.
@export var chemin_epee_en_main: NodePath = ^"../Visuel/Armes/MainDroite/Epee"
@export var chemin_epee_au_fourreau: NodePath = ^"../Visuel/Armes/Hanche/EpeeAuFourreau"

@onready var _epee: Node3D = get_node(chemin_epee_en_main)
@onready var _epee_rangee: Node3D = get_node(chemin_epee_au_fourreau)
## La fiole de potion dans la main gauche, avec son bouchon et son liquide.
@onready var _fiole: Node3D = get_node(^"../Visuel/Armes/MainGauche/Fiole")
@onready var _bouchon: Node3D = _fiole.find_child("Bouchon")
@onready var _liquide: Node3D = _fiole.find_child("Liquide")
## Le bouclier, lui aussi en deux exemplaires : dans le dos, ou au bras quand
## le joueur tient la garde (clic droit).
@onready var _bouclier_au_bras: Node3D = get_node(^"../Visuel/Armes/AvantBrasGauche/BouclierAuBras")
@onready var _bouclier_au_dos: Node3D = get_node(^"../Visuel/Armes/Dos/BouclierAuDos")


func _ready() -> void:
	_modele = get_node(chemin_du_modele)
	_squelette = _modele.find_children("*", "Skeleton3D", true, false)[0]
	_ajouter_l_os_racine()
	# Le modèle du héros n'a pas de gestes à lui : on lui ajoute un lecteur
	# de gestes, et on y range ceux des deux packs.
	_joueur = AnimationPlayer.new()
	_joueur.name = "Gestes"
	_modele.add_child(_joueur)
	# Les gestes avancent au même rythme que la physique : la lame de l'arme
	# est ainsi toujours là où on la voit quand on regarde ce qu'elle touche.
	_joueur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	_joueur.root_motion_track = PISTE_RACINE
	_ajouter_un_pack(PACK_1, NOM_PACK_1)
	_ajouter_un_pack(PACK_2, NOM_PACK_2)
	_ajouter_un_pack(PACK_CHEVALIER, NOM_PACK_CHEVALIER)
	_preparer_les_gestes()
	_preparer_le_bras_arme()
	_preparer_la_potion()
	_preparer_le_fourreau()
	geste_de_l_arc = GesteDeLArc.new()
	geste_de_l_arc.name = "GesteDeLArc"
	_squelette.add_child(geste_de_l_arc)
	geste_de_l_arc.installer()
	# Les pieds se posent sur le vrai sol (marches, pentes : voir `pieds_au_sol.gd`).
	SolDesPieds.ecouter()
	# Les effets de combat sont dessinés une fois au chargement de chaque zone.
	Prechauffage.ecouter()
	PiedsAuSol.installer(_squelette, owner as Node3D)
	# Le haut du corps encaisse les coups (voir `encaisser_coup.gd`).
	_encaisse = EncaisserCoup.installer(_squelette)
	# La garde de lame passe en dernier, après toutes les corrections du bras.
	_garde_de_lame = GardeDeLame.installer_sur_le_heros(_squelette, _epee, PART_DU_MANCHE_EPEE)
	_preparer_les_tissus()
	_montrer_la_bonne_epee()
	_joueur.play(&"Idle")


## Le haut du corps encaisse un coup qui pousse dans `direction` (voir
## `encaisser_coup.gd`). `force` vaut 1 pour un coup normal.
func encaisser(direction: Vector3, force: float = 1.0) -> void:
	if _encaisse != null:
		_encaisse.recevoir(direction, force)


## À appeler à chaque image de physique par le script du héros.
func mettre_a_jour(vitesse_sol: float, est_au_sol: bool, est_en_sprint: bool,
		bouclier_leve: bool, est_arme: bool) -> void:
	var delta: float = get_physics_process_delta_time()
	_est_arme = est_arme
	_avancer_le_fourreau(delta)
	_avancer_la_potion(delta)
	_elan.avancer(delta)
	_temps_depuis_le_combat += delta
	_deplacement_local += _joueur.get_root_motion_position()
	_avancer_la_percee(delta)

	# Bouclier levé : le bras gauche le tient devant lui, et il reste en garde.
	# Quand le bras vient de céder, le bouclier y pend encore.
	var tient_le_bouclier: bool = (bouclier_leve or _a_le_bras_a_bout) and etat != Etat.KO
	if tient_le_bouclier:
		_temps_depuis_le_combat = 0.0
	_bras_bouclier.influence = move_toward(_bras_bouclier.influence,
			1.0 if tient_le_bouclier else 0.0, VITESSE_BRAS_BOUCLIER * delta)
	_bras_bouclier.avancer(delta)
	# Le bouclier quitte le dos dès que le bras a commencé à se lever, et y
	# retourne quand le bras est presque retombé.
	var est_au_bras: bool = _bras_bouclier.influence > BOUCLIER_PRIS
	_bouclier_au_bras.visible = est_au_bras
	_bouclier_au_dos.visible = not est_au_bras

	var vient_d_atterrir: bool = est_au_sol and _duree_du_vol > DUREE_MINIMALE_EN_L_AIR
	_duree_du_vol = 0.0 if est_au_sol else _duree_du_vol + delta

	match etat:
		Etat.KO:
			return
		Etat.GESTE:
			_temps_bloque -= delta
			if _temps_bloque <= 0.0:
				etat = Etat.RETOUR
				_temps_dans_le_retour = 0.0
		Etat.RETOUR:
			_temps_dans_le_retour += delta
			var veut_bouger: bool = vitesse_sol > VITESSE_MINIMALE or not est_au_sol
			if veut_bouger and _temps_dans_le_retour >= DELAI_AVANT_DE_COUPER:
				etat = Etat.DEPLACEMENT
			elif not _joueur.is_playing():
				# Le geste est fini : on joue son retour s'il en a un, sinon repos.
				if _geste_de_retour != &"":
					_joueur.play(_geste_de_retour, FONDU_GESTE)
					_joueur.speed_scale = 1.0
					_geste_de_retour = &""
				else:
					etat = Etat.DEPLACEMENT
		Etat.DEPLACEMENT:
			if vient_d_atterrir:
				_lancer_geste(&"Jump_Land", 1.8, 0.0, &"", 0.15)

	if etat == Etat.DEPLACEMENT:
		_choisir_le_deplacement(vitesse_sol, est_au_sol, est_en_sprint)

	# Épée en main et en déplacement : le bras droit reste en garde basse,
	# pour que la lame ne traverse pas le corps.
	var geste: StringName = StringName(_joueur.current_animation)
	var tient_le_bras: bool = _epee_en_main and etat != Etat.KO and GESTES_BRAS_ARME.has(geste)
	_bras_arme.influence = move_toward(_bras_arme.influence,
			1.0 if tient_le_bras else 0.0, VITESSE_BRAS_ARME * delta)
	# Épée en main et debout au repos : la lame pointe vers le sol, loin du corps.
	var tient_la_lame_basse: bool = _epee_en_main and etat == Etat.DEPLACEMENT and geste == &"Idle"
	_lame_basse.influence = move_toward(_lame_basse.influence,
			1.0 if tient_la_lame_basse else 0.0, VITESSE_BRAS_ARME * delta)


## Le déplacement que le geste en cours demande au héros (voir « L'AVANCÉE »).
## Le héros l'applique lui-même, puis la demande est effacée.
func prendre_deplacement() -> Vector3:
	var deplacement: Vector3 = _modele.global_basis * _deplacement_local
	_deplacement_local = Vector3.ZERO
	deplacement.y = 0.0
	return deplacement


## Un coup part : on joue son geste, puis son retour en garde.
## `longueur_du_pas` : le pas en avant que fait ce coup, en mètres (0 = aucun).
func jouer_attaque(coup: CoupArme, longueur_du_pas: float = 0.0) -> void:
	_temps_depuis_le_combat = 0.0
	_finir_le_fourreau()  # Un coup n'attend pas la fin du geste du fourreau.
	_lancer_geste(coup.animation, 1.0, coup.duree, coup.animation_retour)
	if longueur_du_pas > 0.0 or coup.rotation_du_corps != 0.0 or coup.est_un_uppercut:
		_elan.commencer(coup, longueur_du_pas)


## Le héros esquive : `geste` est `ROULADE` ou un des trois pas.
func jouer_esquive(geste: StringName, duree: float) -> void:
	arreter_la_potion()
	if geste != ROULADE:
		_temps_depuis_le_combat = 0.0  # Face à un ennemi, il finit en garde.
	_lancer_geste(geste, _vitesse_de_l_esquive(geste), duree)


## Le héros fonce, l'épée tendue devant lui, pendant `duree_elan` secondes
## (après `DUREE_POUR_ARMER_LA_PERCEE`). C'est le fruit qui le fait avancer.
func jouer_percee(duree_elan: float) -> void:
	_temps_depuis_le_combat = 0.0
	_finir_le_fourreau()
	_lancer_geste(PERCEE, (PERCEE_LAME_TENDUE - PERCEE_DEBUT) / DUREE_POUR_ARMER_LA_PERCEE,
			DUREE_POUR_ARMER_LA_PERCEE + duree_elan + PERCEE_REPRISE, &"", 0.06)
	_joueur.seek(PERCEE_DEBUT)
	_temps_percee = 0.0
	_duree_elan_percee = duree_elan


## Vrai du début de la percée à la fin de son élan : il garde sa direction.
func est_en_percee() -> bool:
	return _temps_percee >= 0.0


func _avancer_la_percee(delta: float) -> void:
	# Un autre geste l'a coupée (il est tombé, une cinématique...).
	if _temps_percee >= 0.0 and _joueur.current_animation != PERCEE:
		_temps_percee = -1.0
	if _joueur.current_animation == PERCEE:
		_deplacement_local = Vector3.ZERO  # Le fruit s'occupe de l'avancée.
	var tend_la_lame: bool = false
	if _temps_percee >= 0.0:
		_temps_percee += delta
		tend_la_lame = _temps_percee > DUREE_POUR_ARMER_LA_PERCEE * 0.6
		if _temps_percee >= DUREE_POUR_ARMER_LA_PERCEE + _duree_elan_percee:
			_temps_percee = -1.0
			_joueur.speed_scale = VITESSE_FIN_DE_PERCEE
		elif _temps_percee >= DUREE_POUR_ARMER_LA_PERCEE:
			_joueur.speed_scale = (PERCEE_FIN_DE_LA_TENUE - PERCEE_LAME_TENDUE) / _duree_elan_percee
	_lame_tendue.influence = move_toward(_lame_tendue.influence,
			1.0 if tend_la_lame else 0.0, VITESSE_LAME_TENDUE * delta)


## De combien de mètres l'esquive fait avancer le héros entre deux moments,
## en secondes depuis son début.
static func avance_de_l_esquive(geste: StringName, debut: float, fin: float) -> float:
	var vitesse: float = _vitesse_de_l_esquive(geste)
	var courbe: Array[float] = AVANCE_ROULADE if geste == ROULADE else AVANCE_PAS
	return _lire_l_avance(courbe, fin * vitesse) - _lire_l_avance(courbe, debut * vitesse)


static func _vitesse_de_l_esquive(geste: StringName) -> float:
	return VITESSE_ROULADE if geste == ROULADE else 1.0


static func _lire_l_avance(courbe: Array[float], temps: float) -> float:
	var place: float = clampf(temps / PAS_DE_TEMPS_DE_L_AVANCE, 0.0, courbe.size() - 1.0)
	var avant: int = floori(place)
	return lerpf(courbe[avant], courbe[mini(avant + 1, courbe.size() - 1)], place - avant)


## Il sort une fiole et la boit. Le héros dit quand la vie remonte (`heros.gd`).
func jouer_potion() -> void:
	_temps_potion = 0.0
	_bouchon.visible = true
	_liquide.visible = true
	_liquide.scale.y = 1.0


## Il lâche tout de suite la fiole (esquive, coup reçu...).
func arreter_la_potion() -> void:
	_temps_potion = -1.0
	_fiole.visible = false


## Le héros prend un coup. `a_la_tete` : un coup plus sec, la tête part en arrière.
func jouer_touche(a_la_tete: bool = false) -> void:
	arreter_la_potion()
	_temps_depuis_le_combat = 0.0
	_lancer_geste(&"Hit_Head" if a_la_tete else &"Hit_Chest", 1.0, 0.3)


## Un coup très lourd : le héros est jeté sur le dos, puis il se relève.
## C'est le geste lui-même qui le fait reculer (voir « L'AVANCÉE » en haut
## du fichier). La chute dure 0,8 s ; le héros se relève ensuite tout seul.
func jouer_projete() -> void:
	arreter_la_potion()
	_temps_depuis_le_combat = 0.0
	_lancer_geste(&"ual2/Hit_Knockback_RM", 1.0, 0.8, &"ual2/LayToIdle")


## Un coup vient de taper sur le bouclier : le héros reste en garde, mais son bras
## est repoussé. `force` : 1 pour un gros coup.
func jouer_choc_sur_le_bouclier(force: float = 1.0) -> void:
	_temps_depuis_le_combat = 0.0
	_bras_bouclier.recevoir_un_choc(force)


## Son bras a cédé (voir `FatigueBouclier`) : il chancelle, la garde ouverte.
func jouer_bras_qui_cede() -> void:
	arreter_la_potion()
	_temps_depuis_le_combat = 0.0
	_lancer_geste(&"Hit_Head", VITESSE_BRAS_QUI_CEDE, FatigueBouclier.OUVERT_AVANT_D_ESQUIVER)


## Le bras du bouclier descend, puis tremble, quand il fatigue.
func montrer_la_fatigue(bras: FatigueBouclier) -> void:
	_bras_bouclier.montrer_la_fatigue(bras)
	_a_le_bras_a_bout = bras.est_ouvert


## Il porte un fruit à sa bouche.
func jouer_manger() -> void:
	_lancer_geste(&"ual2/Consume", 1.6, 0.5)


## Il lance un pouvoir d'un geste de la main.
func jouer_sort() -> void:
	_temps_depuis_le_combat = 0.0
	_lancer_geste(&"Spell_Simple_Shoot", 1.0, 0.3)


func jouer_ko() -> void:
	etat = Etat.KO
	arreter_la_potion()
	_finir_le_fourreau()
	_joueur.play(&"Death01", FONDU_GESTE)
	_joueur.speed_scale = 1.0


func jouer_releve() -> void:
	etat = Etat.DEPLACEMENT
	_lancer_geste(&"ual2/LayToIdle", 1.0, 1.2)


## Une force l'emporte (le portail l'aspire) : il n'a plus pied, bras et
## jambes ballants. Il reste ainsi jusqu'à `reprendre()`.
func jouer_emporte() -> void:
	etat = Etat.KO
	arreter_la_potion()
	_finir_le_fourreau()
	_joueur.play(&"Jump", 0.25)
	_joueur.speed_scale = 0.5


## Une force le tire en arrière : penché en avant, il pousse contre elle.
## Il reste ainsi jusqu'à `reprendre()` ou `jouer_emporte()`.
func jouer_resiste() -> void:
	etat = Etat.KO
	arreter_la_potion()
	_finir_le_fourreau()
	_joueur.get_animation(&"Push").loop_mode = Animation.LOOP_LINEAR
	_joueur.play(&"Push", 0.2)
	_joueur.speed_scale = 1.5


## Après une cinématique : il reprend ses gestes normaux.
func reprendre() -> void:
	etat = Etat.DEPLACEMENT
	_joueur.speed_scale = 1.0
	_deplacement_local = Vector3.ZERO


## Pour une cinématique : le héros s'arrête net, debout (plus de course).
func jouer_immobile() -> void:
	if _joueur == null:
		return
	arreter_la_potion()
	etat = Etat.DEPLACEMENT
	_deplacement_local = Vector3.ZERO
	_joueur.play(&"Idle", FONDU_DEPLACEMENT)
	_joueur.speed_scale = 1.0


func jouer_repos() -> void:
	if _joueur == null or etat == Etat.KO:
		return
	arreter_la_potion()
	etat = Etat.DEPLACEMENT
	_deplacement_local = Vector3.ZERO


# --- Choisir le geste ------------------------------------------------------

# Lance un geste qu'on ne peut pas couper pendant `duree_bloquee` secondes.
# Ensuite, le reste du geste (et `retour`, s'il y en a un) peut être coupé.
func _lancer_geste(nom: StringName, vitesse: float, duree_bloquee: float,
		retour: StringName = &"", fondu: float = FONDU_GESTE) -> void:
	if etat == Etat.KO:
		return
	etat = Etat.GESTE
	_elan.arreter()
	_temps_bloque = duree_bloquee
	_geste_de_retour = retour
	_joueur.play(nom, fondu)
	_joueur.seek(0.0)
	_joueur.speed_scale = vitesse


func _choisir_le_deplacement(vitesse_sol: float, est_au_sol: bool, est_en_sprint: bool) -> void:
	# À l'arrêt : en garde s'il vient de se battre, sinon debout et droit.
	var est_en_combat: bool = _temps_depuis_le_combat < DUREE_EN_GARDE_APRES_COMBAT
	var nom: StringName = &"Sword_Idle" if (_epee_en_main and est_en_combat) else &"Idle"
	var vitesse_du_geste: float = 1.0
	if not est_au_sol and _duree_du_vol > 0.1:
		nom = &"Jump"
	elif vitesse_sol > VITESSE_MINIMALE:
		if est_en_sprint:
			nom = &"Sprint"
			vitesse_du_geste = vitesse_sol / VITESSE_DU_GESTE_SPRINT
		elif vitesse_sol > VITESSE_DE_COURSE:
			nom = &"Jog_Fwd"
			vitesse_du_geste = vitesse_sol / VITESSE_DU_GESTE_COURSE
		else:
			nom = &"Walk"
			vitesse_du_geste = vitesse_sol / VITESSE_DU_GESTE_MARCHE
	if _joueur.current_animation != nom:
		var vient_d_un_geste: bool = not EN_BOUCLE.has(StringName(_joueur.current_animation))
		var fondu: float = FONDU_RETOUR if vient_d_un_geste else FONDU_DEPLACEMENT
		if nom == &"Idle" and _joueur.current_animation == &"Sword_Idle":
			fondu = FONDU_GARDE  # Il se redresse doucement.
		_joueur.play(nom, fondu)
	_joueur.speed_scale = clampf(vitesse_du_geste, 0.6, 1.7)
	if marche_a_reculons and nom == &"Walk":
		_joueur.speed_scale *= -1.0


# --- La potion -------------------------------------------------------------

func _avancer_la_potion(delta: float) -> void:
	var boit: bool = _temps_potion >= 0.0
	_geste_potion.influence = move_toward(_geste_potion.influence, 1.0 if boit else 0.0, delta / POTION_FONDU)
	if not boit:
		return
	var avant: float = _temps_potion
	_temps_potion += delta
	_geste_potion.temps = _temps_potion
	_fiole.visible = _temps_potion >= POTION_FIOLE_SORTIE and _temps_potion < POTION_FIOLE_RANGEE
	if avant < POTION_BOUCHON_SAUTE and _temps_potion >= POTION_BOUCHON_SAUTE:
		_faire_sauter_le_bouchon()
	# Le niveau baisse pendant qu'il boit.
	var bu: float = smoothstep(Heros.POTION_MOMENT_DU_SOIN, POTION_FIOLE_VIDE, _temps_potion)
	_liquide.scale.y = maxf(0.02, 1.0 - bu)
	_liquide.visible = bu < 0.95
	if _temps_potion >= Heros.DUREE_POTION - POTION_FONDU:
		arreter_la_potion()


# Le bouchon quitte la fiole, retombe, et disparaît.
func _faire_sauter_le_bouchon() -> void:
	_bouchon.visible = false
	var chute: Node3D = _bouchon.duplicate()
	chute.visible = true
	(owner as Node3D).get_parent().add_child(chute)
	chute.global_transform = _bouchon.global_transform
	var depart: Vector3 = chute.global_position
	var elan: Vector3 = _modele.global_basis.z * 0.9 + _modele.global_basis.x * 0.5 + Vector3.UP * 1.6
	var vol: Tween = chute.create_tween()
	vol.tween_method(func(t: float) -> void:
			chute.global_position = depart + elan * t + Vector3.DOWN * 4.9 * t * t
			chute.rotate_object_local(Vector3.RIGHT, 0.3), 0.0, 0.72, 0.72)
	vol.tween_callback(chute.queue_free)


# --- Le fourreau -----------------------------------------------------------

# Fait avancer le geste du fourreau : vers 1 si le héros veut son épée, vers 0 sinon.
func _avancer_le_fourreau(delta: float) -> void:
	var voulu: float = 1.0 if _est_arme else 0.0
	# Le bruit de la lame, au moment où le geste commence.
	if voulu != _fourreau_voulu:
		_fourreau_voulu = voulu
		Sons.jouer("degainer" if _est_arme else "rengainer")
	if _fourreau != voulu:
		_fourreau = move_toward(_fourreau, voulu, delta / DUREE_FOURREAU)
	_montrer_la_bonne_epee()

	# La force du geste : elle monte pendant que la main va à la poignée, reste
	# entière pendant qu'elle tire l'épée, puis redescend.
	# `approche` va de 0 (main au repos) à 1 (main sur la poignée).
	var approche: float = clampf(_fourreau / MOMENT_MAIN_SUR_LA_POIGNEE, 0.0, 1.0)
	var force: float = 1.0
	if _fourreau < MOMENT_MAIN_SUR_LA_POIGNEE:
		# La main est guidée dès le début de son trajet (voir plus bas).
		force = approche / PART_POUR_PRENDRE_LA_MAIN
	elif _fourreau > MOMENT_EPEE_SORTIE:
		force = (1.0 - _fourreau) / (1.0 - MOMENT_EPEE_SORTIE)
	force = smoothstep(0.0, 1.0, clampf(force, 0.0, 1.0))
	_bras_vers_le_fourreau.influence = force
	_main_sur_le_fourreau.influence = force
	if force <= 0.0:
		return

	# Où doit être la main pour que l'épée qu'elle tient soit pile dans le fourreau.
	var main_sur_la_poignee: Transform3D = _epee_rangee.global_transform * _epee.transform.affine_inverse()
	# Puis elle recule le long du fourreau (l'axe Y de l'épée va vers la pointe).
	var tiree: float = smoothstep(MOMENT_MAIN_SUR_LA_POIGNEE, MOMENT_EPEE_SORTIE, _fourreau)
	var axe: Vector3 = _epee_rangee.global_basis.y.normalized()
	main_sur_la_poignee.origin -= axe * LONGUEUR_TIREE * tiree
	_cible_de_la_main.global_transform = main_sur_la_poignee
	# Entre le repos et la poignée, la main passe DEVANT le ventre. Sans ce
	# détour, elle irait tout droit d'une hanche à l'autre, à travers le corps.
	if approche < 1.0:
		var devant: Vector3 = _squelette.global_transform * DEVANT_LE_VENTRE
		_cible_de_la_main.global_position = devant.lerp(main_sur_la_poignee.origin,
				smoothstep(PART_POUR_PRENDRE_LA_MAIN, 1.0, approche))
	_main_sur_le_fourreau.orientation_complete = \
			(_squelette.global_basis.inverse() * main_sur_la_poignee.basis).orthonormalized()


# Termine le geste du fourreau d'un coup.
func _finir_le_fourreau() -> void:
	_fourreau = 1.0 if _est_arme else 0.0
	_fourreau_voulu = _fourreau
	_montrer_la_bonne_epee()
	_bras_vers_le_fourreau.influence = 0.0
	_main_sur_le_fourreau.influence = 0.0


# L'épée est dans la main dès que la main a saisi la poignée.
func _montrer_la_bonne_epee() -> void:
	_epee_en_main = _fourreau >= MOMENT_MAIN_SUR_LA_POIGNEE
	_epee.visible = _epee_en_main
	if _garde_de_lame != null:
		_garde_de_lame.active = _epee_en_main
	_epee_rangee.visible = not _epee_en_main


# --- Préparation, une fois au lancement ------------------------------------

func _ajouter_un_pack(pack: PackedScene, nom: StringName) -> void:
	var scene: Node = pack.instantiate()
	var joueur_du_pack: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	_joueur.add_animation_library(nom, joueur_du_pack.get_animation_library(&""))
	scene.free()


# Les gestes déplacent un os « Root » placé sous le bassin (voir « L'AVANCÉE »).
# Le modèle du héros n'en a pas : on l'ajoute, et on y accroche le bassin.
func _ajouter_l_os_racine() -> void:
	if _squelette.find_bone(&"Root") >= 0:
		return
	var racine: int = _squelette.add_bone(&"Root")
	_squelette.set_bone_parent(_squelette.find_bone(&"Hips"), racine)


func _preparer_les_gestes() -> void:
	for nom: StringName in EN_BOUCLE:
		_joueur.get_animation(nom).loop_mode = Animation.LOOP_LINEAR


func _preparer_le_bras_arme() -> void:
	var squelette: Skeleton3D = _squelette
	# Le squelette fait ses corrections au même rythme que les gestes.
	squelette.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_PHYSICS
	_elan = ElanDuCorps.new()
	_elan.name = "ElanDuCorps"
	squelette.add_child(_elan)
	_elan.installer()
	_bras_arme = BrasArme.new()
	_bras_arme.name = "BrasArme"
	_bras_arme.influence = 0.0
	squelette.add_child(_bras_arme)
	_bras_arme.apprendre_la_pose(_joueur.get_animation(&"Sword_Idle"), OS_DU_BRAS_ARME)
	_bras_bouclier = BrasBouclier.new()
	_bras_bouclier.name = "BrasBouclier"
	_bras_bouclier.influence = 0.0
	squelette.add_child(_bras_bouclier)
	_bras_bouclier.apprendre_la_pose(_joueur.get_animation(GESTE_DU_BOUCLIER), OS_DU_BRAS_BOUCLIER)


func _preparer_la_potion() -> void:
	_geste_potion = GesteDuHaut.new()
	_geste_potion.name = "GesteDeLaPotion"
	_geste_potion.influence = 0.0
	_squelette.add_child(_geste_potion)
	_geste_potion.apprendre(_joueur.get_animation(POTION), OS_DE_LA_POTION, OS_DES_JAMBES)
	_fiole.visible = false


# À faire en dernier : le tissu suit le corps une fois toutes les corrections faites.
func _preparer_les_tissus() -> void:
	for piece: Array in TISSUS:
		var tissu := TissuSouple.new()
		tissu.name = "Tissu" + (piece[0] as String)
		tissu.prefixe = piece[0]
		tissu.raideur = PackedFloat32Array(piece[1])
		tissu.frein = piece[2]
		if piece[0] == "Cape":
			tissu.bouclier = _bouclier_au_dos
		elif piece[0] == "Tabard":
			tissu.corps = CORPS_SOUS_LE_TABARD
		_squelette.add_child(tissu)


func _preparer_le_fourreau() -> void:
	var main: int = _squelette.find_bone(&"RightHand")
	# Dans quelle direction part la lame, vue depuis la main.
	var lame: Vector3 = _epee.transform.basis.y.normalized()

	_lame_basse = TenueDeLame.new()
	_lame_basse.name = "LameBasse"
	_lame_basse.os_de_la_main = main
	_lame_basse.lame_dans_la_main = lame
	_lame_basse.direction = DIRECTION_LAME_BASSE
	_lame_basse.influence = 0.0
	_squelette.add_child(_lame_basse)

	_lame_tendue = TenueDeLame.new()
	_lame_tendue.name = "LameTendue"
	_lame_tendue.os_de_la_main = main
	_lame_tendue.lame_dans_la_main = lame
	_lame_tendue.direction = DIRECTION_LAME_TENDUE
	_lame_tendue.influence = 0.0
	_squelette.add_child(_lame_tendue)

	# La cible que la main doit atteindre, et un repère pour le coude.
	_cible_de_la_main = Marker3D.new()
	_cible_de_la_main.name = "CibleDeLaMain"
	_squelette.add_child(_cible_de_la_main)
	var coude: Marker3D = Marker3D.new()
	coude.name = "Coude"
	coude.position = POSITION_DU_COUDE
	_squelette.add_child(coude)

	# Godot sait plier un bras pour que la main atteigne une cible (TwoBoneIK3D).
	_bras_vers_le_fourreau = TwoBoneIK3D.new()
	_bras_vers_le_fourreau.name = "BrasVersLeFourreau"
	_bras_vers_le_fourreau.influence = 0.0
	_squelette.add_child(_bras_vers_le_fourreau)
	_bras_vers_le_fourreau.setting_count = 1
	_bras_vers_le_fourreau.set_root_bone_name(0, "RightUpperArm")
	_bras_vers_le_fourreau.set_middle_bone_name(0, "RightLowerArm")
	_bras_vers_le_fourreau.set_end_bone_name(0, "RightHand")
	_bras_vers_le_fourreau.set_target_node(0, _bras_vers_le_fourreau.get_path_to(_cible_de_la_main))
	_bras_vers_le_fourreau.set_pole_node(0, _bras_vers_le_fourreau.get_path_to(coude))

	_main_sur_le_fourreau = TenueDeLame.new()
	_main_sur_le_fourreau.name = "MainSurLeFourreau"
	_main_sur_le_fourreau.os_de_la_main = main
	_main_sur_le_fourreau.utilise_l_orientation_complete = true
	_main_sur_le_fourreau.influence = 0.0
	_squelette.add_child(_main_sur_le_fourreau)

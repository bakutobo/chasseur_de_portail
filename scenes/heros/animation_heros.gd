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
const NOM_PACK_1: StringName = &""
const NOM_PACK_2: StringName = &"ual2"

## Les gestes qui tournent en boucle.
const EN_BOUCLE: Array[StringName] = [
	&"Idle", &"Sword_Idle", &"Walk", &"Jog_Fwd", &"Sprint", &"Jump",
]
## Les os du bras qui tient l'épée, et les gestes pendant lesquels on le
## garde à l'écart du corps (voir `bras_arme.gd`).
const OS_DU_BRAS_ARME: Array[StringName] = [
	&"RightShoulder", &"RightUpperArm", &"RightLowerArm", &"RightHand",
]
const GESTES_BRAS_ARME: Array[StringName] = [&"Walk", &"Jog_Fwd", &"Sprint", &"Jump", &"Jump_Land"]
## La vitesse à laquelle le bras passe d'une tenue à l'autre (par seconde).
const VITESSE_BRAS_ARME: float = 6.0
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
var _modele: Node3D = null
var _temps_bloque: float = 0.0       # Temps avant la fin de la partie qu'on ne coupe pas.
var _temps_dans_le_retour: float = 0.0
var _geste_de_retour: StringName = &""
var _duree_du_vol: float = 0.0
var _etait_en_garde: bool = false
var _est_arme: bool = false
var _temps_depuis_le_combat: float = 100.0   # Grand = le héros n'est pas en combat.
# L'avancée du geste pas encore donnée au héros (voir « L'AVANCÉE »).
var _deplacement_local: Vector3 = Vector3.ZERO

## Le modèle 3D du héros (il contient l'AnimationPlayer et le squelette).
@export var chemin_du_modele: NodePath = ^"../Visuel/HerosGlb"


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
	_preparer_les_gestes()
	_preparer_le_bras_arme()
	_joueur.play(&"Idle")


## À appeler à chaque image de physique par le script du héros.
func mettre_a_jour(vitesse_sol: float, est_au_sol: bool, est_en_sprint: bool,
		est_en_garde: bool, est_arme: bool) -> void:
	var delta: float = get_physics_process_delta_time()
	_est_arme = est_arme
	_temps_depuis_le_combat += delta
	_deplacement_local += _joueur.get_root_motion_position()

	if est_en_garde:
		_temps_depuis_le_combat = 0.0
	if est_en_garde and not _etait_en_garde and etat != Etat.KO:
		_lancer_geste(&"ual2/Sword_Block", 1.6, 0.3)
	_etait_en_garde = est_en_garde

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
	var tient_le_bras: bool = _est_arme and etat != Etat.KO \
			and GESTES_BRAS_ARME.has(StringName(_joueur.current_animation))
	_bras_arme.influence = move_toward(_bras_arme.influence,
			1.0 if tient_le_bras else 0.0, VITESSE_BRAS_ARME * delta)


## Le déplacement que le geste en cours demande au héros (voir « L'AVANCÉE »).
## Le héros l'applique lui-même, puis la demande est effacée.
func prendre_deplacement() -> Vector3:
	var deplacement: Vector3 = _modele.global_basis * _deplacement_local
	_deplacement_local = Vector3.ZERO
	deplacement.y = 0.0
	return deplacement


## Un coup part : on joue son geste, puis son retour en garde.
func jouer_attaque(coup: CoupArme) -> void:
	_temps_depuis_le_combat = 0.0
	_lancer_geste(coup.animation, 1.0, coup.duree, coup.animation_retour)


func jouer_esquive(duree: float) -> void:
	_lancer_geste(&"Roll", 1.7, duree)


func jouer_touche() -> void:
	_temps_depuis_le_combat = 0.0
	_lancer_geste(&"Hit_Chest", 1.0, 0.3)


func jouer_ko() -> void:
	etat = Etat.KO
	_joueur.play(&"Death01", FONDU_GESTE)
	_joueur.speed_scale = 1.0


func jouer_releve() -> void:
	etat = Etat.DEPLACEMENT
	_lancer_geste(&"ual2/LayToIdle", 1.0, 1.2)


func jouer_repos() -> void:
	if _joueur == null or etat == Etat.KO:
		return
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
	_temps_bloque = duree_bloquee
	_geste_de_retour = retour
	_joueur.play(nom, fondu)
	_joueur.seek(0.0)
	_joueur.speed_scale = vitesse


func _choisir_le_deplacement(vitesse_sol: float, est_au_sol: bool, est_en_sprint: bool) -> void:
	# À l'arrêt : en garde s'il vient de se battre, sinon debout et droit.
	var est_en_combat: bool = _temps_depuis_le_combat < DUREE_EN_GARDE_APRES_COMBAT
	var nom: StringName = &"Sword_Idle" if (_est_arme and est_en_combat) else &"Idle"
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
	_bras_arme = BrasArme.new()
	_bras_arme.name = "BrasArme"
	_bras_arme.influence = 0.0
	squelette.add_child(_bras_arme)
	_bras_arme.apprendre_la_pose(_joueur.get_animation(&"Sword_Idle"), OS_DU_BRAS_ARME)

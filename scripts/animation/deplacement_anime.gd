extends RefCounted
class_name DeplacementAnime
## DeplacementAnime : fait marcher, trotter et courir une créature avec de
## vrais gestes, sans que ses pieds glissent sur le sol.
##
## LE PROBLÈME D'AVANT. Une créature n'avait qu'un geste « marche ». Pour aller
## plus vite, on le jouait plus vite (`speed_scale`) : les jambes moulinaient
## comme dans un dessin animé accéléré, et les pieds glissaient.
##
## L'IDÉE. Un vrai coureur ne fait pas « la marche, en plus vite » : quand il
## accélère, ses pas deviennent plus longs ET plus rapides, et à un moment il
## change de façon de bouger (il se met à trotter, puis à courir). On prend
## donc trois gestes faits par un animateur (Quaternius, les mêmes packs que
## le héros) : Walk (marcher), Jog_Fwd (trotter), Sprint (courir).
##
## LES ALLURES. Entre ces trois gestes, on fabrique des gestes intermédiaires
## en les mélangeant (« 60 % marche + 40 % trot »). Chaque geste obtenu
## s'appelle une allure. On en fabrique assez pour que deux allures voisines
## n'aient pas plus de 25 % d'écart de vitesse : il suffit alors de jouer une
## allure un tout petit peu plus vite ou moins vite (entre 0,89 et 1,12 fois)
## pour coller pile à la vitesse de la créature.
##
## LA FOULÉE. Les gestes de Quaternius courent « sur place » (comme sur un
## tapis roulant). Pour connaître leur vitesse, on regarde le pied posé au
## sol : il recule exactement à la vitesse où le corps avance. C'est cette
## vitesse qu'on compare à celle de la créature.
##
## LE BRAS QUI TIENT L'ARME. Les gestes de Quaternius balancent les deux bras.
## Avec une épée dans la main, la lame irait dans les jambes. Le bras armé
## garde donc la pose qu'il a dans le geste « repos » de la créature (comme
## `BrasArme` pour le héros).
##
## LE RECIBLAGE. Les créatures n'ont pas le même squelette que le héros : leurs
## os s'appellent « DEF-thigh.L » et non « LeftUpperLeg », et ils ne sont pas
## tournés pareil au repos. Pour chaque os, on calcule de combien il a tourné
## par rapport à sa pose de repos dans le geste de Quaternius, et on fait
## tourner l'os de la créature d'autant. Les corps ont les mêmes proportions :
## c'est le même mannequin de départ.
##
## LES GESTES À ELLE. Une créature peut aussi avoir ses propres gestes de
## déplacement, faits pour son corps et ses armes (le Colosse : « marche » et
## « recul »). On les donne avec leur vitesse (`gestes_propres`) et ils
## remplacent tout ce qui précède : ni mélange, ni bras figé. Un geste à
## vitesse négative sert à reculer.
##
## Les allures sont fabriquées une seule fois par sorte de créature, au
## premier besoin (quelques dixièmes de seconde), puis partagées.

const PACK: PackedScene = preload("res://assets/animations/quaternius/ual1_standard.glb")
## Les gestes de départ, du plus lent au plus rapide.
const GESTES_SOURCES: Array[StringName] = [&"Walk", &"Jog_Fwd", &"Sprint"]
## Le nom sous lequel les allures sont rangées dans l'AnimationPlayer de la
## créature (on écrit alors « deplacement/allure_3 »).
const BIBLIOTHEQUE: StringName = &"deplacement"
## Les bibliothèques d'allures déjà fabriquées, une par sorte de créature.
const DOSSIER_DES_ALLURES: String = "res://scripts/animation/allures"
## Certaines créatures ont leurs propres allures, posées à la main dans leur
## modèle : « allure_0 », « allure_1 »... Ici, la vitesse de chacune (en m/s, à
## la taille du modèle : celle à laquelle ses pieds ne glissent pas). Le boss
## avance penché, d'un pas lourd, sa lame qui traîne derrière lui.
const ALLURES_A_ELLES: Dictionary = {
	"chevalier_neant": [0.85, 1.2, 1.6, 2.05, 2.6, 3.3],
}
## Deux allures voisines ont au plus cet écart de vitesse (1.25 = 25 %).
const ECART_ENTRE_ALLURES: float = 1.25
const IMAGES_PAR_SECONDE: float = 30.0

## Quel os de Quaternius correspond à quel os des créatures.
const CARTE_DES_OS: Dictionary = {
	&"Hips": &"DEF-hips", &"Spine": &"DEF-spine.001", &"Chest": &"DEF-spine.002",
	&"UpperChest": &"DEF-spine.003", &"Neck": &"DEF-neck", &"Head": &"DEF-head",
	&"LeftShoulder": &"DEF-shoulder.L", &"LeftUpperArm": &"DEF-upper_arm.L",
	&"LeftLowerArm": &"DEF-forearm.L", &"LeftHand": &"DEF-hand.L",
	&"RightShoulder": &"DEF-shoulder.R", &"RightUpperArm": &"DEF-upper_arm.R",
	&"RightLowerArm": &"DEF-forearm.R", &"RightHand": &"DEF-hand.R",
	&"LeftUpperLeg": &"DEF-thigh.L", &"LeftLowerLeg": &"DEF-shin.L",
	&"LeftFoot": &"DEF-foot.L", &"LeftToes": &"DEF-toe.L",
	&"RightUpperLeg": &"DEF-thigh.R", &"RightLowerLeg": &"DEF-shin.R",
	&"RightFoot": &"DEF-foot.R", &"RightToes": &"DEF-toe.R",
}
## Les os d'un bras qui tient une arme (« R » = droit, « L » = gauche).
const OS_DU_BRAS: Dictionary = {
	"R": [&"DEF-shoulder.R", &"DEF-upper_arm.R", &"DEF-forearm.R", &"DEF-hand.R"],
	"L": [&"DEF-shoulder.L", &"DEF-upper_arm.L", &"DEF-forearm.L", &"DEF-hand.L"],
}

## Sous cette vitesse (en m/s), la créature est au repos.
const VITESSE_MINIMALE: float = 0.3
## Les fondus : du repos au déplacement, et d'une allure à l'autre.
const FONDU_DEPART: float = 0.25
const FONDU_ALLURE: float = 0.35
## On ne change d'allure que si l'allure actuelle doit être jouée hors de ces
## bornes (sinon elle changerait sans arrêt autour d'une vitesse limite).
const LECTURE_MIN: float = 0.85
const LECTURE_MAX: float = 1.18
## Jamais plus lent ou plus rapide que ça, même pour une créature hors normes
## (l'Ombre rapide court à 7,5 m/s, plus vite que le sprint de Quaternius).
const LECTURE_LIMITE_MIN: float = 0.5
const LECTURE_LIMITE_MAX: float = 1.8

## LA CONDUITE (pour le boss) : il accélère, freine et tourne comme un corps
## lourd, au lieu de partir et de s'arrêter d'un coup en pivotant sur place.
## En m/s², en m/s², puis en radians par seconde (à l'arrêt, puis en courant).
const ACCELERATION: float = 5.0
const FREINAGE: float = 8.0
const VIRAGE_A_L_ARRET: float = 4.0
const VIRAGE_EN_COURSE: float = 1.6
## Il ralentit pour tourner : face au mauvais côté, il n'avance presque plus.
const VITESSE_DANS_UN_VIRAGE_SERRE: float = 0.25

# Les allures de Quaternius, mesurées une seule fois pour tout le jeu :
# { source_a, source_b, part_de_b, duree, vitesse }.
static var _allures: Array[Dictionary] = []
# Le pack de Quaternius : son squelette et ses gestes, préparés une fois.
static var _pack: Dictionary = {}
# Les bibliothèques déjà fabriquées, par sorte de créature.
static var _bibliotheques: Dictionary = {}

var _animation: AnimationPlayer = null
var _squelette: Skeleton3D = null
var _noms: Array[StringName] = []
var _allure: int = -1
# La vitesse et la durée de chaque allure (rangées avec la bibliothèque). Une
# vitesse négative : un geste fait pour reculer (voir `gestes_propres`).
var _vitesses: Array[float] = []
var _durees: Array[float] = []
var _vitesse_actuelle: float = 0.0


## Prépare le déplacement d'une créature. `bras_armes` : les bras qui tiennent
## une arme, par exemple ["R"]. `geste_de_tenue` : le geste où ces bras ont
## la bonne pose (sa première image est prise). `gestes_propres` : les gestes de
## déplacement de la créature elle-même, { nom du geste : vitesse en m/s }.
static func installer(animation: AnimationPlayer, bras_armes: Array, geste_de_tenue: StringName = &"repos",
		sauver: bool = false, gestes_propres: Dictionary = {}) -> DeplacementAnime:
	var deplacement: DeplacementAnime = DeplacementAnime.new()
	deplacement._animation = animation
	deplacement._squelette = animation.get_node(animation.root_node).find_children("*", "Skeleton3D", true, false)[0]
	var fichier: String = _fichier_de_la_bibliotheque(animation, bras_armes, geste_de_tenue)
	if not _bibliotheques.has(fichier):
		var modele: String = animation.get_parent().scene_file_path.get_file().get_basename()
		if ALLURES_A_ELLES.has(modele):
			_bibliotheques[fichier] = _ranger_ses_allures(animation, ALLURES_A_ELLES[modele])
		elif not gestes_propres.is_empty():
			_bibliotheques[fichier] = _ranger_les_gestes_propres(animation, gestes_propres)
		elif not sauver and ResourceLoader.exists(fichier):
			# Déjà fabriquée et rangée : on la charge (presque instantané).
			_bibliotheques[fichier] = load(fichier)
		else:
			# Pas encore rangée : on la fabrique (un quart de seconde la
			# première fois, assez pour que le jeu se fige : voir l'outil
			# `scenes/outils/allures/`, qui les range toutes à l'avance).
			var bibliotheque: AnimationLibrary = _fabriquer_la_bibliotheque(
					animation, deplacement._squelette, bras_armes, geste_de_tenue)
			bibliotheque.set_meta(&"vitesses", _allures.map(func(a: Dictionary) -> float: return a["vitesse"]))
			bibliotheque.set_meta(&"durees", _allures.map(func(a: Dictionary) -> float: return a["duree"]))
			_bibliotheques[fichier] = bibliotheque
			if sauver:
				ResourceSaver.save(bibliotheque, fichier)
	var rangee: AnimationLibrary = _bibliotheques[fichier]
	if not animation.has_animation_library(BIBLIOTHEQUE):
		animation.add_animation_library(BIBLIOTHEQUE, rangee)
	deplacement._vitesses.assign(rangee.get_meta(&"vitesses"))
	deplacement._durees.assign(rangee.get_meta(&"durees"))
	for numero: int in deplacement._vitesses.size():
		deplacement._noms.append(StringName("%s/allure_%d" % [BIBLIOTHEQUE, numero]))
	return deplacement


# Les allures que la créature a déjà dans son modèle : rien à fabriquer.
static func _ranger_ses_allures(animation: AnimationPlayer, vitesses: Array) -> AnimationLibrary:
	var bibliotheque: AnimationLibrary = AnimationLibrary.new()
	var durees: Array[float] = []
	for numero: int in vitesses.size():
		var nom: StringName = StringName("allure_%d" % numero)
		bibliotheque.add_animation(nom, animation.get_animation(nom))
		durees.append(animation.get_animation(nom).length)
	bibliotheque.set_meta(&"vitesses", vitesses)
	bibliotheque.set_meta(&"durees", durees)
	return bibliotheque


# Range les gestes de déplacement de la créature comme des allures.
static func _ranger_les_gestes_propres(animation: AnimationPlayer, gestes_propres: Dictionary) -> AnimationLibrary:
	var bibliotheque: AnimationLibrary = AnimationLibrary.new()
	var vitesses: Array[float] = []
	var durees: Array[float] = []
	for nom: String in gestes_propres:
		var geste: Animation = animation.get_animation(nom)
		bibliotheque.add_animation(StringName("allure_%d" % vitesses.size()), geste)
		vitesses.append(gestes_propres[nom])
		durees.append(geste.length)
	bibliotheque.set_meta(&"vitesses", vitesses)
	bibliotheque.set_meta(&"durees", durees)
	return bibliotheque


## Où est rangée la bibliothèque d'allures d'une sorte de créature.
static func _fichier_de_la_bibliotheque(animation: AnimationPlayer, bras_armes: Array, geste_de_tenue: StringName) -> String:
	var modele: String = animation.get_parent().scene_file_path.get_file().get_basename()
	return "%s/%s_%s_%s.res" % [DOSSIER_DES_ALLURES, modele, "".join(bras_armes), geste_de_tenue]


## Les noms des gestes d'allure (pour le contrôle des traversées).
func noms_des_allures() -> Array[StringName]:
	return _noms


## Vrai si le geste en cours est une allure (ou le repos qu'on a lancé).
func se_deplace() -> bool:
	return _allure >= 0 and _animation.current_animation == _noms[_allure]


## Choisit et joue le bon geste pour avancer à `vitesse_sol` (en m/s), ou
## « repos » si la créature est presque arrêtée. Une vitesse négative : elle
## recule (avec son geste de recul si elle en a un, sinon à l'envers).
func animer(vitesse_sol: float, geste_de_repos: StringName = &"repos") -> void:
	var sens: float = -1.0 if vitesse_sol < 0.0 else 1.0
	vitesse_sol = absf(vitesse_sol)
	# Elle a un geste fait pour reculer : il se joue à l'endroit.
	var a_un_recul: bool = sens < 0.0 and _vitesses.any(func(v: float) -> bool: return v < 0.0)
	var taille: float = absf(_squelette.global_basis.get_scale().x)
	var vitesse_du_modele: float = vitesse_sol / maxf(0.01, taille)
	if vitesse_sol < VITESSE_MINIMALE:
		if _animation.current_animation != geste_de_repos:
			_animation.speed_scale = 1.0
			_animation.play(geste_de_repos, duree_du_fondu(_animation.current_animation, geste_de_repos))
		_allure = -1
		return

	var vient_de_partir: bool = not se_deplace()
	var lecture: float = 0.0 if vient_de_partir else vitesse_du_modele / absf(_vitesses[_allure])
	if not vient_de_partir and a_un_recul != (_vitesses[_allure] < 0.0):
		lecture = 0.0  # Elle avançait et se met à reculer (ou l'inverse).
	if vient_de_partir or lecture < LECTURE_MIN or lecture > LECTURE_MAX:
		var ancienne_part: float = 0.0
		if not vient_de_partir:
			ancienne_part = _animation.current_animation_position / _animation.current_animation_length
		_allure = _allure_la_plus_proche(vitesse_du_modele, a_un_recul)
		_animation.play(_noms[_allure], duree_du_fondu(_animation.current_animation, _noms[_allure]))
		# Les allures commencent toutes pied gauche en avant : on garde le même
		# moment du pas, pour que les jambes ne sautent pas.
		_animation.seek(ancienne_part * _durees[_allure])
	_animation.speed_scale = (1.0 if a_un_recul else sens) * clampf(vitesse_du_modele / absf(_vitesses[_allure]),
			LECTURE_LIMITE_MIN, LECTURE_LIMITE_MAX)


## Conduit un corps lourd vers `direction`, à `vitesse_voulue` au plus : il
## accélère, freine et tourne progressivement. Tourne `corps` et joue le bon
## geste. Répond la vitesse à donner au corps (en m/s, dans le monde).
func conduire(corps: Node3D, direction: Vector3, vitesse_voulue: float, delta: float) -> Vector3:
	var a_plat: Vector3 = Vector3(direction.x, 0.0, direction.z)
	var devant: Vector3 = -corps.global_basis.z
	devant.y = 0.0
	devant = devant.normalized()
	if a_plat.length() > 0.001:
		a_plat = a_plat.normalized()
		# Il tourne d'autant moins vite qu'il court vite.
		var part_de_course: float = clampf(_vitesse_actuelle / maxf(0.1, vitesse_voulue), 0.0, 1.0)
		var virage_max: float = lerpf(VIRAGE_A_L_ARRET, VIRAGE_EN_COURSE, part_de_course) * delta
		var angle: float = devant.signed_angle_to(a_plat, Vector3.UP)
		corps.rotate_y(clampf(angle, -virage_max, virage_max))
		# Face au mauvais côté, il ralentit pour tourner.
		var alignement: float = clampf(devant.dot(a_plat), 0.0, 1.0)
		vitesse_voulue *= lerpf(VITESSE_DANS_UN_VIRAGE_SERRE, 1.0, alignement)
	else:
		vitesse_voulue = 0.0
	var pente: float = ACCELERATION if vitesse_voulue > _vitesse_actuelle else FREINAGE
	_vitesse_actuelle = move_toward(_vitesse_actuelle, vitesse_voulue, pente * delta)
	animer(_vitesse_actuelle)
	var nouveau_devant: Vector3 = -corps.global_basis.z
	nouveau_devant.y = 0.0
	return nouveau_devant.normalized() * _vitesse_actuelle


## La durée du fondu pour passer du geste `depart` au geste `arrivee`.
## Entre deux allures, ou entre une allure et le repos, un fondu plus long
## (les jambes changent de rythme en douceur). Sinon, le fondu habituel des
## créatures. (À l'étape 2, certains passages étaient enchaînés sans fondu :
## le bras armé balayait le corps. La garde de lame, `garde_de_lame.gd`,
## corrige aussi ces images-là : le fondu doux est revenu.)
static func duree_du_fondu(depart: StringName, arrivee: StringName) -> float:
	var depart_est_une_allure: bool = String(depart).begins_with(String(BIBLIOTHEQUE) + "/")
	var arrivee_est_une_allure: bool = String(arrivee).begins_with(String(BIBLIOTHEQUE) + "/")
	if depart_est_une_allure and arrivee_est_une_allure:
		return FONDU_ALLURE
	if depart_est_une_allure or arrivee_est_une_allure:
		var autre: StringName = arrivee if depart_est_une_allure else depart
		if autre == &"repos" or autre == &"":
			return FONDU_DEPART
	return Creature.FONDU_ANIMATION


## La vitesse qu'il a en ce moment (pour freiner avant d'arriver).
func vitesse_actuelle() -> float:
	return _vitesse_actuelle


## À appeler quand une attaque l'a fait s'arrêter : il repartira de zéro.
func arreter() -> void:
	_vitesse_actuelle = 0.0
	_allure = -1


## La vitesse la plus grande qui laisse le temps de freiner avant `distance`.
static func vitesse_pour_s_arreter_dans(distance: float) -> float:
	return sqrt(2.0 * FREINAGE * maxf(0.0, distance))


# --- Fabrication des allures --------------------------------------------------

func _allure_la_plus_proche(vitesse_du_modele: float, pour_reculer: bool = false) -> int:
	var meilleure: int = 0
	var meilleur_ecart: float = INF
	for numero: int in _vitesses.size():
		if (_vitesses[numero] < 0.0) != pour_reculer:
			continue
		var ecart: float = absf(log(vitesse_du_modele / absf(_vitesses[numero])))
		if ecart < meilleur_ecart:
			meilleur_ecart = ecart
			meilleure = numero
	return meilleure


static func _preparer_le_pack() -> void:
	if not _pack.is_empty():
		return
	var scene: Node = PACK.instantiate()
	var squelette: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	var joueur: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var parents: PackedInt32Array = PackedInt32Array()
	var repos: Array[Transform3D] = []
	var repos_global: Array[Transform3D] = []
	for os: int in squelette.get_bone_count():
		parents.append(squelette.get_bone_parent(os))
		repos.append(squelette.get_bone_rest(os))
		repos_global.append(squelette.get_bone_global_rest(os))
	var gestes: Dictionary = {}
	var debuts: Dictionary = {}
	for nom: StringName in GESTES_SOURCES:
		gestes[nom] = joueur.get_animation(nom)
	_pack = {
		"noms": Array(Array(range(squelette.get_bone_count())).map(
				func(os: int) -> StringName: return StringName(squelette.get_bone_name(os)))),
		"parents": parents, "repos": repos, "repos_global": repos_global,
		"gestes": gestes, "debuts": debuts, "pistes": {},
		"pied_gauche": squelette.find_bone(&"LeftFoot"),
		"pied_droit": squelette.find_bone(&"RightFoot"),
	}
	scene.free()
	# Le début de chaque geste : le moment où le pied gauche est le plus en avant.
	for nom: StringName in GESTES_SOURCES:
		debuts[nom] = _moment_du_pied_gauche_devant(gestes[nom])
	_mesurer_les_allures()


# Les poses locales des os du pack, au moment `temps` d'un geste.
static func _pose_du_pack(geste: Animation, temps: float) -> Array[Transform3D]:
	var repos: Array[Transform3D] = _pack["repos"]
	var pistes: Array = _pistes_du_geste(geste)
	var pose: Array[Transform3D] = []
	for os: int in repos.size():
		var locale: Transform3D = repos[os]
		var piste_rotation: int = pistes[os].x
		var piste_position: int = pistes[os].y
		if piste_rotation >= 0:
			locale.basis = Basis(geste.rotation_track_interpolate(piste_rotation, temps))
		if piste_position >= 0:
			locale.origin = geste.position_track_interpolate(piste_position, temps)
		pose.append(locale)
	return pose


# Pour chaque os : le numéro de sa piste de rotation et de position dans le
# geste (-1 = pas de piste). Cherché une fois par geste, puis gardé.
static func _pistes_du_geste(geste: Animation) -> Array:
	var memoire: Dictionary = _pack["pistes"]
	if not memoire.has(geste):
		var pistes: Array = []
		for nom: StringName in _pack["noms"]:
			var chemin: NodePath = NodePath("%GeneralSkeleton:" + String(nom))
			pistes.append(Vector2i(geste.find_track(chemin, Animation.TYPE_ROTATION_3D),
					geste.find_track(chemin, Animation.TYPE_POSITION_3D)))
		memoire[geste] = pistes
	return memoire[geste]


# Le mélange de deux allures sources, au même moment du pas (`part` de 0 à 1).
static func _pose_melangee(allure: Dictionary, part: float) -> Array[Transform3D]:
	var a: Animation = _pack["gestes"][allure["source_a"]]
	var b: Animation = _pack["gestes"][allure["source_b"]]
	var pose_a: Array[Transform3D] = _pose_du_pack(a, fposmod(_pack["debuts"][allure["source_a"]] + part * a.length, a.length))
	if allure["part_de_b"] <= 0.0:
		return pose_a
	var pose_b: Array[Transform3D] = _pose_du_pack(b, fposmod(_pack["debuts"][allure["source_b"]] + part * b.length, b.length))
	var melange: Array[Transform3D] = []
	for os: int in pose_a.size():
		melange.append(pose_a[os].interpolate_with(pose_b[os], allure["part_de_b"]))
	return melange


# Les poses globales (dans le repère du squelette) à partir des poses locales.
static func _en_global(pose: Array[Transform3D], parents: PackedInt32Array) -> Array[Transform3D]:
	var globale: Array[Transform3D] = []
	globale.resize(pose.size())
	for os: int in pose.size():
		globale[os] = pose[os] if parents[os] < 0 else globale[parents[os]] * pose[os]
	return globale


static func _moment_du_pied_gauche_devant(geste: Animation) -> float:
	var meilleur_moment: float = 0.0
	var meilleure_avance: float = -INF
	var images: int = roundi(geste.length * IMAGES_PAR_SECONDE)
	for image: int in images:
		var temps: float = image / IMAGES_PAR_SECONDE
		var globale: Array[Transform3D] = _en_global(_pose_du_pack(geste, temps), _pack["parents"])
		var avance: float = globale[_pack["pied_gauche"]].origin.z - globale[_pack["pied_droit"]].origin.z
		if avance > meilleure_avance:
			meilleure_avance = avance
			meilleur_moment = temps
	return meilleur_moment


# La vitesse d'une allure : à quelle vitesse les pieds reculent, en moyenne,
# pendant qu'ils reculent (un pied qui recule, c'est un pied qui pousse le sol).
# Cette mesure donne la bonne proportion entre les allures ; on l'étalonne
# ensuite sur la marche du héros, déjà réglée à l'œil dans le jeu
# (`AnimationHeros.VITESSE_DU_GESTE_MARCHE`).
static func _vitesse_d_une_allure(allure: Dictionary) -> float:
	return _recul_des_pieds(allure) * _pack["etalonnage"]


static func _recul_des_pieds(allure: Dictionary) -> float:
	var images: int = maxi(40, roundi(allure["duree"] * IMAGES_PAR_SECONDE * 2.0))
	var pas_de_temps: float = allure["duree"] / images
	var recul: float = 0.0
	var temps_de_recul: float = 0.0
	var avant: Array[Transform3D] = _en_global(_pose_melangee(allure, 0.0), _pack["parents"])
	for image: int in range(1, images + 1):
		var apres: Array[Transform3D] = _en_global(_pose_melangee(allure, fposmod(float(image) / images, 1.0)), _pack["parents"])
		for pied: int in [_pack["pied_gauche"], _pack["pied_droit"]]:
			var deplacement: float = avant[pied].origin.z - apres[pied].origin.z
			if deplacement > 0.0:
				recul += deplacement
				temps_de_recul += pas_de_temps
		avant = apres
	return recul / maxf(0.001, temps_de_recul)


static func _mesurer_les_allures() -> void:
	var gestes: Dictionary = _pack["gestes"]
	_pack["etalonnage"] = 1.0
	var marche: Dictionary = {"source_a": GESTES_SOURCES[0], "source_b": GESTES_SOURCES[0],
			"part_de_b": 0.0, "duree": (gestes[GESTES_SOURCES[0]] as Animation).length}
	_pack["etalonnage"] = AnimationHeros.VITESSE_DU_GESTE_MARCHE / _recul_des_pieds(marche)
	var sources: Array[Dictionary] = []
	for nom: StringName in GESTES_SOURCES:
		var allure: Dictionary = {"source_a": nom, "source_b": nom, "part_de_b": 0.0,
				"duree": (gestes[nom] as Animation).length}
		allure["vitesse"] = _vitesse_d_une_allure(allure)
		sources.append(allure)
	var lente: float = sources[0]["vitesse"]
	var rapide: float = sources[-1]["vitesse"]
	var nombre: int = ceili(log(rapide / lente) / log(ECART_ENTRE_ALLURES))
	for numero: int in nombre + 1:
		var voulue: float = lente * pow(rapide / lente, float(numero) / nombre)
		# Entre quelles deux sources tombe cette vitesse ?
		var segment: int = 0
		while segment < sources.size() - 2 and voulue > sources[segment + 1]["vitesse"]:
			segment += 1
		var allure: Dictionary = {"source_a": sources[segment]["source_a"],
				"source_b": sources[segment + 1]["source_a"]}
		# On cherche la part du mélange qui donne la vitesse voulue (en coupant
		# l'intervalle en deux, encore et encore).
		var bas: float = 0.0
		var haut: float = 1.0
		for _tour: int in 7:
			var milieu: float = (bas + haut) * 0.5
			_regler(allure, milieu, sources[segment]["duree"], sources[segment + 1]["duree"])
			if _vitesse_d_une_allure(allure) < voulue:
				bas = milieu
			else:
				haut = milieu
		_regler(allure, (bas + haut) * 0.5, sources[segment]["duree"], sources[segment + 1]["duree"])
		allure["vitesse"] = _vitesse_d_une_allure(allure)
		_allures.append(allure)


static func _regler(allure: Dictionary, part_de_b: float, duree_a: float, duree_b: float) -> void:
	allure["part_de_b"] = part_de_b
	allure["duree"] = lerpf(duree_a, duree_b, part_de_b)


# Fabrique les gestes d'allure pour le squelette d'une créature.
static func _fabriquer_la_bibliotheque(animation: AnimationPlayer, squelette: Skeleton3D,
		bras_armes: Array, geste_de_tenue: StringName) -> AnimationLibrary:
	_preparer_le_pack()
	var pack_noms: Array = _pack["noms"]
	var pack_repos_global: Array[Transform3D] = _pack["repos_global"]

	# Le chemin des pistes, copié sur un geste de la créature (« Rig/Skeleton3D »).
	var geste_de_reference: Animation = animation.get_animation(geste_de_tenue)
	var prefixe: String = String(geste_de_reference.track_get_path(0)).get_slice(":", 0)

	var parents: PackedInt32Array = PackedInt32Array()
	var repos: Array[Transform3D] = []
	for os: int in squelette.get_bone_count():
		parents.append(squelette.get_bone_parent(os))
		repos.append(squelette.get_bone_rest(os))
	var repos_global: Array[Transform3D] = _en_global(repos, parents)

	# Quel os du pack pilote quel os de la créature.
	var source_de: Dictionary = {}
	for nom_pack: StringName in CARTE_DES_OS:
		var os_pack: int = pack_noms.find(nom_pack)
		var os_creature: int = squelette.find_bone(CARTE_DES_OS[nom_pack])
		if os_pack >= 0 and os_creature >= 0:
			source_de[os_creature] = os_pack

	# La pose des bras armés, prise dans le geste de tenue.
	var tenue: Dictionary = {}
	for cote: String in bras_armes:
		for nom: StringName in OS_DU_BRAS[cote]:
			var os: int = squelette.find_bone(nom)
			var piste: int = geste_de_reference.find_track(NodePath(prefixe + ":" + nom), Animation.TYPE_ROTATION_3D)
			if os >= 0:
				tenue[os] = geste_de_reference.rotation_track_interpolate(piste, 0.0) if piste >= 0 \
						else repos[os].basis.get_rotation_quaternion()

	var hanches: int = squelette.find_bone(CARTE_DES_OS[&"Hips"])
	var bibliotheque: AnimationLibrary = AnimationLibrary.new()
	for numero: int in _allures.size():
		var allure: Dictionary = _allures[numero]
		var geste: Animation = Animation.new()
		geste.length = allure["duree"]
		geste.loop_mode = Animation.LOOP_LINEAR
		var pistes: Dictionary = {}
		for os: int in source_de.keys() + tenue.keys():
			if pistes.has(os):
				continue
			var piste: int = geste.add_track(Animation.TYPE_ROTATION_3D)
			geste.track_set_path(piste, NodePath(prefixe + ":" + squelette.get_bone_name(os)))
			pistes[os] = piste
		var piste_hanches: int = geste.add_track(Animation.TYPE_POSITION_3D)
		geste.track_set_path(piste_hanches, NodePath(prefixe + ":" + squelette.get_bone_name(hanches)))

		var images: int = roundi(allure["duree"] * IMAGES_PAR_SECONDE)
		for image: int in images + 1:
			var part: float = float(image) / images
			var temps: float = part * allure["duree"]
			var pose_pack: Array[Transform3D] = _en_global(_pose_melangee(allure, fposmod(part, 1.0)), _pack["parents"])
			# Les poses globales de la créature, os par os, des parents aux enfants.
			var globale: Array[Transform3D] = []
			globale.resize(repos.size())
			for os: int in repos.size():
				var parent_global: Transform3D = Transform3D.IDENTITY if parents[os] < 0 else globale[parents[os]]
				var locale: Transform3D = repos[os]
				if tenue.has(os):
					locale.basis = Basis(tenue[os] as Quaternion)
				elif source_de.has(os):
					var os_pack: int = source_de[os]
					# De combien l'os du pack a tourné depuis son repos, appliqué à l'os de la créature.
					var rotation_voulue: Basis = (pose_pack[os_pack].basis.orthonormalized()
							* pack_repos_global[os_pack].basis.orthonormalized().inverse()
							* repos_global[os].basis.orthonormalized())
					locale.basis = (parent_global.basis.orthonormalized().inverse() * rotation_voulue).orthonormalized()
					if os == hanches:
						locale.origin = parent_global.affine_inverse() * pose_pack[os_pack].origin
				globale[os] = parent_global * locale
				if pistes.has(os):
					geste.rotation_track_insert_key(pistes[os], temps, locale.basis.get_rotation_quaternion())
				if os == hanches:
					geste.position_track_insert_key(piste_hanches, temps, locale.origin)
		bibliotheque.add_animation(StringName("allure_%d" % numero), geste)
	return bibliotheque

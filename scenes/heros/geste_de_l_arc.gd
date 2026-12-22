extends SkeletonModifier3D
class_name GesteDeLArc
## GesteDeLArc : pose le corps du héros quand il a un arc.
##
## Aucun des packs d'animations n'a de geste de tir à l'arc. Le geste est donc
## fait par le calcul, comme celui du fourreau : le geste normal se joue (repos,
## marche...), puis ce nœud replace les os qu'il faut.
##
## Il sait faire quatre choses, qui se mélangent en douceur :
##   - PORTER l'arc le long du corps, dans la main gauche (`sortie`) ;
##   - VISER : le corps se met de profil, le bras gauche se tend (`visee`) ;
##   - ENCOCHER : la main droite prend une flèche au carquois et la pose sur
##     la corde (`main_droite` et `a_la_corde`) ;
##   - BANDER : la main droite tire la corde jusqu'à la joue (`tension`).
##
## Ce nœud ne décide de rien : `arc_heros.gd` change ces nombres, qui vont tous
## de 0 à 1, et ce nœud en déduit la pose. Il range aussi l'endroit où doivent
## être l'arc et la flèche (`pose_de_l_arc`, `pose_de_la_fleche`).
##
## Repère du squelette : X = la gauche du héros, Y = le haut, Z = devant lui.

## L'arc est sorti : 0 = dans le dos, 1 = dans la main gauche.
var sortie: float = 0.0
## Le corps est en position de tir.
var visee: float = 0.0
## La corde est tirée : 0 = au repos, 1 = jusqu'à la joue.
var tension: float = 0.0
## Le buste s'ouvre pendant qu'il tire la corde : 0 = l'épaule droite est encore
## en avant (la main attrape la corde), 1 = de profil. Sans ça, le bras droit
## traverserait la poitrine pour atteindre la corde.
var ouverture: float = 0.0
## Le geste commande la main droite (0 = elle suit le geste normal).
var main_droite: float = 0.0
## Le trajet de la main droite : 0 = au carquois, 1 = sur la corde.
var a_la_corde: float = 0.0
## Juste après le tir, la main droite part en arrière.
var lacher: float = 0.0
## Où la main droite a tiré la corde. Après le tir, la corde revient d'un coup,
## mais la main reste près de la joue, puis redescend.
var tension_de_la_main: float = 0.0
## Quand il enchaîne deux tirs, la main part d'où elle était : 1 = encore à
## l'ancienne place, 0 = elle suit le nouveau geste (voir `repartir_de_la_main`).
var ancienne_main: float = 0.0
## Le choc du tir dans le corps et dans l'arc : monte d'un coup, puis s'éteint.
var secousse: float = 0.0
## Le bras gauche fatigue : 0 = solide, 1 = il tremble à fond.
var fatigue: float = 0.0
## Le carquois se balance (radians) : d'avant en arrière, et de côté.
var balancement_du_carquois: Vector2 = Vector2.ZERO
## L'angle de tir vers le haut, en radians.
var hauteur_de_tir: float = 0.0
## Vers où vont les jambes (radians, 0 = devant), et si elles marchent.
var angle_des_jambes: float = ANGLE_DES_JAMBES_A_L_ARRET
var marche: float = 0.0

## Où sont l'arc et la flèche, dans le repère du squelette.
var pose_de_l_arc: Transform3D = Transform3D.IDENTITY
var pose_de_la_fleche: Transform3D = Transform3D.IDENTITY

## L'arc au repos, la corde est à cette distance de la poignée ; bandé, à
## l'autre (les mesures du modèle, voir `arc.py`).
const CORDE_AU_REPOS: float = 0.17
const CORDE_BANDEE: float = 0.64
## À l'arrêt, les hanches sont un peu de profil, un pied devant l'autre.
const ANGLE_DES_JAMBES_A_L_ARRET: float = deg_to_rad(-40.0)
## Bien campé pour tirer : le pied gauche devant, le droit derrière en travers,
## les genoux un peu pliés. Pour chaque pied (gauche, droit) : sa place au sol
## et vers où il pointe.
const BASSIN_PLUS_BAS: float = 0.045
const PLACES_DES_PIEDS: Array[Vector3] = [Vector3(0.05, 0.0, 0.25), Vector3(-0.07, 0.0, -0.24)]
const ANGLES_DES_PIEDS: Array[float] = [deg_to_rad(-22.0), deg_to_rad(-78.0)]
## Pour se camper, il fait un petit pas : le pied se lève de tant.
const HAUTEUR_DU_PAS: float = 0.05
## La poitrine se met de profil : l'épaule gauche vers la cible.
const ANGLE_DE_LA_POITRINE: float = deg_to_rad(-76.0)
const ANGLE_DE_LA_POITRINE_AU_DEPART: float = deg_to_rad(-26.0)
## Le bas du dos, le milieu, puis le haut : chacun tourne un peu plus.
const PARTS_DU_DOS: Array[float] = [0.3, 0.65, 1.0]
## Le dos ne garde qu'un peu du balancement de la marche : on vise droit.
const FERMETE_DU_DOS: float = 0.88
## La part de l'angle de tir faite par le dos (le reste par les bras).
const PART_DU_DOS_POUR_VISER_HAUT: float = 0.45

## La poignée de l'arc, quand il vise : où elle est depuis l'épaule gauche.
const POIGNEE_X: float = -0.175
const POIGNEE_DEPUIS_L_EPAULE: Vector3 = Vector3(0.0, 0.104, 0.62)
## Le poignet gauche, depuis la poignée.
const POIGNET_GAUCHE: Vector3 = Vector3(0.030, -0.02, -0.085)
## La main droite sur la corde, dans le repère de l'arc.
const POIGNET_DROIT: Vector3 = Vector3(0.022, 0.015, 0.115)
const MAIN_APRES_LE_TIR: Vector3 = Vector3(0.07, -0.03, 0.17)
## Là où la flèche touche l'arc (repère de l'arc) : sur la main, à gauche de la
## poignée. Son encoche, elle, est au milieu de la corde.
const FLECHE_SUR_L_ARC: Vector3 = Vector3(-0.026, 0.022, 0.0)

## Pendant qu'il pose la flèche, l'arc est plus bas et penché vers le sol ; il
## le lève vers la cible en commençant à tirer la corde.
const ARC_BAISSE: float = deg_to_rad(24.0)
const POIGNEE_BAISSEE: Vector3 = Vector3(0.0, -0.10, -0.05)
const TENSION_ARC_LEVE: float = 0.3
## Un archer penche un peu son arc sur le côté : il voit mieux sa cible.
const ARC_INCLINE: float = deg_to_rad(9.0)
## La vie dans la pose : le souffle, le bras qui tremble, le choc du tir.
const SOUFFLES_PAR_SECONDE: float = 0.32
const FORCE_DU_SOUFFLE: float = 0.014
const TREMBLEMENT_DES_MAINS: float = 0.007
const ARC_QUI_BASCULE: float = deg_to_rad(16.0)
const BUSTE_QUI_ENCAISSE: float = deg_to_rad(7.0)

## L'arc porté le long du corps : le poignet depuis l'épaule, les doigts et la
## paume. La branche du haut pointe devant lui, un peu vers le haut.
const PORT_DEPUIS_L_EPAULE: Vector3 = Vector3(0.10, -0.475, 0.07)
const PORT_DOIGTS: Vector3 = Vector3(0.06, -0.9, 0.42)
const PORT_PAUME: Vector3 = Vector3(-1.0, 0.0, 0.12)
const PORT_COUDE: Vector3 = Vector3(0.55, 0.0, -0.8)
## En marchant, le bras se balance encore un peu.
const BALANCEMENT: float = 0.3

## Pour prendre l'arc dans son dos, la main passe par-dessus l'épaule gauche.
const DOS_DEPUIS_L_EPAULE: Vector3 = Vector3(0.05, 0.2, -0.14)
const DOS_DOIGTS: Vector3 = Vector3(-0.2, -0.45, -1.0)
const DOS_PAUME: Vector3 = Vector3(-0.8, -0.6, 0.3)
const DOS_COUDE: Vector3 = Vector3(0.35, 0.6, 0.7)
## Les moments du geste : la main arrive dans le dos, puis l'arc la suit.
const MOMENT_MAIN_AU_DOS: float = 0.45
const MOMENT_ARC_EN_MAIN: float = 0.62

## L'arc rangé : à plat dans le dos, penché, par-dessus le bouclier.
const DOS_DE_L_ARC: Vector3 = Vector3(0.0, -0.03, -0.275)
const PENCHE_DANS_LE_DOS: float = deg_to_rad(-38.0)
## Le carquois, à la hanche droite.
const CARQUOIS: Vector3 = Vector3(-0.245, 1.02, -0.045)
const PENCHE_DU_CARQUOIS: float = deg_to_rad(28.0)
## Où la main attrape la flèche, au-dessus du bord du carquois.
const PRISE_DE_LA_FLECHE: float = 0.24
## La tête se tourne vers le carquois : de côté, puis vers le bas (radians).
const REGARD_VERS_LE_CARQUOIS: Vector2 = Vector2(-0.40, 0.28)
## Entre le carquois et la corde, la main passe par ce point (depuis le bassin).
const DETOUR: Vector3 = Vector3(-0.42, 0.62, 0.22)

## La cuirasse, pour que la main droite passe à côté et jamais dedans : un tube
## ovale, vu depuis l'os du haut du dos. Son milieu recule en montant.
const CUIRASSE: Vector2 = Vector2(0.20, 0.17)
const CUIRASSE_EN_BAS: Vector2 = Vector2(1.10, 0.11)    # hauteur, milieu
const CUIRASSE_EN_HAUT: Vector2 = Vector2(1.47, -0.08)
const EPAISSEUR_DE_LA_MAIN: float = 0.10
## Les endroits de la main qu'on surveille, depuis le poignet vers les doigts.
const POINTS_DE_LA_MAIN: Array[float] = [-0.08, 0.0, 0.08, 0.15]

## Quand la main droite quitte la joue pour pendre le long du corps (ou en part),
## elle passe un peu devant et le coude reste bas.
const MAIN_PASSE_DEVANT: Vector3 = Vector3(-0.08, 0.0, 0.16)
const COUDE_QUI_REDESCEND: Vector3 = Vector3(-0.7, -0.7, -0.3)

## Les doigts repliés, en degrés, phalange par phalange.
const DOIGTS_SUR_L_ARC: Array[float] = [62.0, 70.0, 45.0]
const DOIGTS_SUR_LA_CORDE: Dictionary = {
	"Index": [15.0, 75.0, 50.0], "Middle": [15.0, 75.0, 50.0],
	"Ring": [20.0, 75.0, 50.0], "Little": [55.0, 80.0, 50.0],
}
const PHALANGES: Array[String] = ["Proximal", "Intermediate", "Distal"]
const DOIGTS_OUVERTS: float = 0.25

# Les os d'un bras, et ce qu'il faut savoir d'eux au repos.
class Bras:
	var signe: float = 1.0        # 1 = gauche, -1 = droit.
	var haut: int = -1
	var bas: int = -1
	var main: int = -1
	var longueur_haut: float = 0.0
	var longueur_bas: float = 0.0
	var phalanges: Array[Dictionary] = []   # { os, doigt, rang, repos, axe }

# Les os d'une jambe.
class Jambe:
	var cuisse: int = -1
	var tibia: int = -1
	var pied: int = -1

var _gauche: Bras = null
var _droit: Bras = null
var _hanches: int = -1
var _dos: Array[int] = []
var _cou: int = -1
var _tete: int = -1
var _jambes: Array[Jambe] = []
var _temps: float = 0.0
# Les os du bras droit : comme on les voit, et comme ils étaient avant le changement.
var _bras_montre: Array[Quaternion] = []
var _bras_garde: Array[Quaternion] = []
# Pareil pour l'arc baissé et pour le coup d'œil au carquois.
var _baisse_montre: float = 0.0
var _baisse_garde: float = 0.0
var _coup_d_oeil_montre: float = 0.0
var _coup_d_oeil_garde: float = 0.0
# L'arc vu depuis la main gauche : il y est fixé.
var _arc_dans_la_main: Transform3D = Transform3D.IDENTITY


## À appeler une fois, quand ce nœud est dans le squelette.
func installer() -> void:
	var squelette: Skeleton3D = get_skeleton()
	_gauche = _apprendre_un_bras("Left", 1.0)
	_droit = _apprendre_un_bras("Right", -1.0)
	_hanches = squelette.find_bone(&"Hips")
	for nom: String in ["Spine", "Chest", "UpperChest"]:
		_dos.append(squelette.find_bone(nom))
	_cou = squelette.find_bone(&"Neck")
	_tete = squelette.find_bone(&"Head")
	for cote: String in ["Left", "Right"]:
		var jambe := Jambe.new()
		jambe.cuisse = squelette.find_bone(cote + "UpperLeg")
		jambe.tibia = squelette.find_bone(cote + "LowerLeg")
		jambe.pied = squelette.find_bone(cote + "Foot")
		_jambes.append(jambe)
	var main: Transform3D = Transform3D(
			_orientation_de_la_main(_gauche, Vector3(0, 0, 1), Vector3(-1, 0, 0)), POIGNET_GAUCHE)
	_arc_dans_la_main = main.affine_inverse() * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	squelette.skeleton_updated.connect(_placer_les_objets)


# Godot appelle cette fonction à chaque image, juste après le geste en cours.
func _process_modification() -> void:
	if sortie <= 0.0 and visee <= 0.0 and main_droite <= 0.0:
		return
	var squelette: Skeleton3D = get_skeleton()
	_temps += get_physics_process_delta_time()
	if visee > 0.0:
		_poser_les_jambes(squelette)
		_poser_le_dos(squelette)
	if sortie > 0.0:
		_poser_le_bras_gauche(squelette)
	if main_droite > 0.0:
		_poser_le_bras_droit(squelette)


# Une fois le corps en place, on note où sont l'arc et la flèche.
func _placer_les_objets() -> void:
	var squelette: Skeleton3D = get_skeleton()
	if squelette == null or _gauche == null:
		return
	var poitrine: Transform3D = squelette.get_bone_global_pose(_dos[2])
	var au_dos: Transform3D = poitrine * Transform3D(
			Basis(Vector3.BACK, PENCHE_DANS_LE_DOS) * Basis(Vector3.UP, PI * 0.5), DOS_DE_L_ARC)
	var suivi: float = smoothstep(MOMENT_MAIN_AU_DOS - 0.05, MOMENT_ARC_EN_MAIN, sortie)
	pose_de_l_arc = au_dos.interpolate_with(_arc_en_main(squelette), suivi)
	# La flèche : dans la main droite, puis couchée sur l'arc. Elle va de la
	# corde (au milieu) au côté gauche de la poignée, donc un peu en biais.
	var encoche := Vector3(0.0, FLECHE_SUR_L_ARC.y, distance_de_la_corde())
	var sur_l_arc: Transform3D = pose_de_l_arc * Transform3D(
			Basis.looking_at(FLECHE_SUR_L_ARC - encoche, Vector3.UP), encoche)
	var main: Transform3D = squelette.get_bone_global_pose(_droit.main)
	var doigts: Vector3 = main.basis.y.normalized()
	var carquois: Transform3D = pose_du_carquois()
	var vers_le_bas: Basis = Basis.looking_at(-carquois.basis.y.normalized(), Vector3.RIGHT)
	var en_main := Transform3D(vers_le_bas.slerp(sur_l_arc.basis.orthonormalized(),
			smoothstep(0.15, 0.85, a_la_corde)), main.origin + doigts * POIGNET_DROIT.z)
	pose_de_la_fleche = en_main.interpolate_with(sur_l_arc, smoothstep(0.75, 1.0, a_la_corde))


## La distance entre la poignée et la corde, pour la tension en cours.
func distance_de_la_corde() -> float:
	return lerpf(CORDE_AU_REPOS, CORDE_BANDEE, tension)


func _arc_en_main(squelette: Skeleton3D) -> Transform3D:
	return squelette.get_bone_global_pose(_gauche.main) * _arc_dans_la_main


## Le carquois, pendu à la hanche droite par le haut : il se balance.
func pose_du_carquois() -> Transform3D:
	var squelette: Skeleton3D = get_skeleton()
	var repos: Transform3D = squelette.get_bone_global_rest(_hanches)
	var au_repos := Transform3D(Basis(Vector3.BACK, balancement_du_carquois.y)
			* Basis(Vector3.RIGHT, PENCHE_DU_CARQUOIS + balancement_du_carquois.x)
			* Basis(Vector3.UP, PI * 0.5), CARQUOIS)
	return squelette.get_bone_global_pose(_hanches) * repos.affine_inverse() * au_repos


# --- Le corps ----------------------------------------------------------------

func _poser_les_jambes(squelette: Skeleton3D) -> void:
	var hanches: Transform3D = squelette.get_bone_global_pose(_hanches)
	hanches.basis = Basis(Vector3.UP, angle_des_jambes * visee) * hanches.basis
	var campe: float = visee * (1.0 - marche)
	hanches.origin.y -= BASSIN_PLUS_BAS * campe
	squelette.set_bone_global_pose(_hanches, hanches)
	if campe <= 0.0:
		return
	# À l'arrêt : bien campé. Pendant qu'il s'installe, il lève un peu les pieds.
	var pas: float = sin(campe * PI) * HAUTEUR_DU_PAS
	for i: int in 2:
		var pied: Transform3D = squelette.get_bone_global_pose(_jambes[i].pied)
		var place: Vector3 = PLACES_DES_PIEDS[i]
		place.y = squelette.get_bone_global_rest(_jambes[i].pied).origin.y
		var tourne := Basis(Vector3.UP, ANGLES_DES_PIEDS[i])
		var a_plat: Basis = tourne * squelette.get_bone_global_rest(_jambes[i].pied).basis.orthonormalized()
		_plier_la_jambe(squelette, _jambes[i], pied.origin.lerp(place, campe) + Vector3.UP * pas,
				pied.basis.orthonormalized().slerp(a_plat, campe), tourne * Vector3.BACK, minf(1.0, campe * 3.0))


# Pose une jambe : la cheville à `place`, le genou plié vers `vers_le_genou`.
func _plier_la_jambe(squelette: Skeleton3D, jambe: Jambe, place: Vector3, pied: Basis,
		vers_le_genou: Vector3, force: float) -> void:
	var os: Array[int] = [jambe.cuisse, jambe.tibia, jambe.pied]
	var geste: Array[Quaternion] = []
	var repos: Array[Vector3] = []
	for numero: int in os:
		geste.append(squelette.get_bone_pose_rotation(numero))
		repos.append(squelette.get_bone_global_rest(numero).origin)
	var a: float = repos[0].distance_to(repos[1])
	var b: float = repos[1].distance_to(repos[2])
	var hanche: Vector3 = squelette.get_bone_global_pose(jambe.cuisse).origin
	var vers: Vector3 = place - hanche
	var distance: float = clampf(vers.length(), 0.2, (a + b) * 0.998)
	var axe: Vector3 = vers.normalized()
	var x: float = (a * a - b * b + distance * distance) / (2.0 * distance)
	var devant: Vector3 = (vers_le_genou - axe * vers_le_genou.dot(axe)).normalized()
	var genou: Vector3 = hanche + axe * x + devant * sqrt(maxf(a * a - x * x, 0.0))
	_orienter_depuis_le_repos(squelette, jambe.cuisse, _repere(repos[1] - repos[0], Vector3.BACK),
			_repere(genou - hanche, devant))
	_orienter_depuis_le_repos(squelette, jambe.tibia, _repere(repos[2] - repos[1], Vector3.BACK),
			_repere(hanche + axe * distance - genou, devant))
	_orienter(squelette, jambe.pied, pied)
	for i: int in os.size():
		squelette.set_bone_pose_rotation(os[i],
				geste[i].slerp(squelette.get_bone_pose_rotation(os[i]), force))


func _poser_le_dos(squelette: Skeleton3D) -> void:
	# On lit les os avant d'y toucher : bouger le bas du dos déplace le haut.
	var os: Array[int] = [_dos[0], _dos[1], _dos[2], _cou, _tete]
	var avant: Array[Basis] = []
	for numero: int in os:
		avant.append(squelette.get_bone_global_pose(numero).basis.orthonormalized())
	# Il respire ; arc bandé, il retient presque son souffle. Le tir le secoue.
	var souffle: float = sin(_temps * TAU * SOUFFLES_PAR_SECONDE) * FORCE_DU_SOUFFLE * (1.0 - 0.7 * tension)
	var penche: float = -hauteur_de_tir * PART_DU_DOS_POUR_VISER_HAUT + souffle - 0.35 * BUSTE_QUI_ENCAISSE * secousse
	var poitrine: float = lerpf(ANGLE_DE_LA_POITRINE_AU_DEPART, ANGLE_DE_LA_POITRINE, ouverture) \
			- BUSTE_QUI_ENCAISSE * secousse
	for i: int in 3:
		var voulu: Basis = Basis(Vector3.RIGHT, penche * PARTS_DU_DOS[i]) \
				* Basis(Vector3.UP, lerpf(angle_des_jambes, poitrine, PARTS_DU_DOS[i]))
		_orienter(squelette, os[i], avant[i].slerp(voulu, visee * FERMETE_DU_DOS))
	# Le cou fait la moitié du chemin, la tête regarde la cible.
	var cou: Basis = Basis(Vector3.RIGHT, penche) * Basis(Vector3.UP, poitrine * 0.55)
	var tete: Basis = Basis(Vector3.RIGHT, -hauteur_de_tir * 0.85) * Basis(Vector3.UP, poitrine * 0.05)
	# Un coup d'œil vers le carquois quand la main y prend la flèche.
	var coup_d_oeil: float = lerpf(main_droite * (1.0 - smoothstep(0.0, 0.45, a_la_corde)),
			_coup_d_oeil_garde, smoothstep(0.0, 1.0, ancienne_main))
	_coup_d_oeil_montre = coup_d_oeil
	tete = Basis(Vector3.UP, REGARD_VERS_LE_CARQUOIS.x * coup_d_oeil) \
			* Basis(Vector3.RIGHT, REGARD_VERS_LE_CARQUOIS.y * coup_d_oeil) * tete
	_orienter(squelette, _cou, avant[3].slerp(cou, visee))
	_orienter(squelette, _tete, avant[4].slerp(tete, visee))


# --- Les bras ----------------------------------------------------------------

func _poser_le_bras_gauche(squelette: Skeleton3D) -> void:
	var epaule: Vector3 = squelette.get_bone_global_pose(_gauche.haut).origin
	var poignet_du_geste: Vector3 = squelette.get_bone_global_pose(_gauche.main).origin

	# L'arc le long du corps.
	var place: Vector3 = epaule + PORT_DEPUIS_L_EPAULE
	place.z += (poignet_du_geste.z - epaule.z) * BALANCEMENT
	var main: Basis = _orientation_de_la_main(_gauche, PORT_DOIGTS, PORT_PAUME)
	var coude: Vector3 = PORT_COUDE

	# L'arc levé vers la cible.
	if visee > 0.0:
		var part: float = smoothstep(0.0, 1.0, visee)
		var baisse: float = lerpf(1.0 - smoothstep(0.0, TENSION_ARC_LEVE, maxf(tension, lacher)),
				_baisse_garde, smoothstep(0.0, 1.0, ancienne_main))
		_baisse_montre = baisse
		# L'arc baissé pour encocher, incliné, et qui bascule après le tir.
		var tir: Basis = Basis(Vector3.RIGHT, -hauteur_de_tir + ARC_BAISSE * baisse + ARC_QUI_BASCULE * secousse) \
				* Basis(Vector3.BACK, ARC_INCLINE)
		var poignee: Vector3 = Vector3(POIGNEE_X, epaule.y, epaule.z) + tir * POIGNEE_DEPUIS_L_EPAULE \
				+ POIGNEE_BAISSEE * baisse + _tremblement(0.0)
		place = place.lerp(poignee + tir * POIGNET_GAUCHE, part)
		main = main.slerp(tir * _orientation_de_la_main(_gauche, Vector3(0, 0, 1), Vector3(-1, 0, 0)), part)
		coude = coude.lerp(Vector3(0.6, -0.8, 0.0), part)

	# La main va chercher l'arc dans le dos, puis revient avec.
	var au_dos: float = 1.0 - smoothstep(MOMENT_MAIN_AU_DOS, 1.0, sortie)
	if au_dos > 0.0:
		place = place.lerp(epaule + DOS_DEPUIS_L_EPAULE, au_dos)
		# Entre les deux, la main passe loin du corps, pas à travers l'épaule.
		place += Vector3(0.16, 0.0, 0.2) * sin(au_dos * PI)
		main = main.slerp(_orientation_de_la_main(_gauche, DOS_DOIGTS, DOS_PAUME), au_dos)
		coude = coude.lerp(DOS_COUDE, au_dos)

	var force: float = smoothstep(0.0, MOMENT_MAIN_AU_DOS, sortie)
	_plier_le_bras(squelette, _gauche, place, main, coude, force)
	var ferme: float = lerpf(DOIGTS_OUVERTS, 1.0, smoothstep(MOMENT_MAIN_AU_DOS - 0.1, MOMENT_MAIN_AU_DOS, sortie))
	_fermer_les_doigts(squelette, _gauche, ferme, force)


func _poser_le_bras_droit(squelette: Skeleton3D) -> void:
	# Au carquois : la main descend sur les plumes.
	var carquois: Transform3D = pose_du_carquois()
	var haut: Vector3 = carquois.basis.y.normalized()
	var au_carquois: Vector3 = carquois.origin + haut * (PRISE_DE_LA_FLECHE + POIGNET_DROIT.z)
	var main_carquois: Basis = _orientation_de_la_main(_droit, -haut, Vector3(1, 0, 0))
	# Sur la corde.
	var arc: Transform3D = _arc_en_main(squelette)
	# Après le tir, la main ouverte file en arrière, le long de la mâchoire.
	var recul: Vector3 = MAIN_APRES_LE_TIR * ease(lacher, 0.4)
	var a_la_joue: Vector3 = arc * (POIGNET_DROIT + recul + Vector3(0.0, 0.0,
			lerpf(CORDE_AU_REPOS, CORDE_BANDEE, tension_de_la_main))) \
			+ _tremblement(2.0) * 0.6
	var main_corde: Basis = _orientation_de_la_main(_droit,
			arc.basis * Vector3(-0.12, 0.0, -1.0), arc.basis * Vector3(-1.0, 0.0, 0.1))
	# Entre les deux, un arc de cercle qui passe à côté de l'épaule.
	var t: float = smoothstep(0.0, 1.0, a_la_corde)
	var detour: Vector3 = squelette.get_bone_global_pose(_hanches).origin + DETOUR
	var place: Vector3 = au_carquois.lerp(detour, t).lerp(detour.lerp(a_la_joue, t), t)
	var coude: Vector3 = Vector3(-0.7, 0.0, -0.7).lerp(
			Vector3(-1.0, 0.15, -0.2).lerp(Vector3(-0.5, 0.35, -0.6), ouverture), t)
	var force: float = smoothstep(0.0, 1.0, main_droite)
	var main: Basis = main_carquois.slerp(main_corde, t)
	if force < 1.0:
		# Entre le geste normal et celui de l'arc, c'est la main qu'on fait
		# glisser, pas les os un par un : le coude ne part pas dans le dos.
		var normale: Transform3D = squelette.get_bone_global_pose(_droit.main)
		var coude_normal: Vector3 = squelette.get_bone_global_pose(_droit.bas).origin \
				- squelette.get_bone_global_pose(_droit.haut).origin
		var milieu: float = 4.0 * force * (1.0 - force)
		place = normale.origin.lerp(place, force) + MAIN_PASSE_DEVANT * milieu
		main = normale.basis.orthonormalized().slerp(main, force)
		coude = coude_normal.normalized().lerp(coude, force).lerp(COUDE_QUI_REDESCEND, 0.6 * milieu)
	_plier_le_bras(squelette, _droit, place, main, coude, smoothstep(0.0, 0.35, main_droite))
	_garder_l_ancienne_main(squelette)
	_ecarter_la_main_du_corps(squelette, _droit, smoothstep(0.0, 0.35, main_droite))
	_fermer_les_doigts(squelette, _droit, lerpf(1.0, DOIGTS_OUVERTS, lacher), force)


## À appeler quand la main droite change de geste : elle glisse depuis sa place
## du moment au lieu d'y sauter. L'arc et la tête font pareil.
func repartir_de_la_main() -> void:
	if _bras_montre.is_empty():
		return
	_bras_garde = _bras_montre.duplicate()
	_baisse_garde = _baisse_montre
	_coup_d_oeil_garde = _coup_d_oeil_montre
	ancienne_main = 1.0


func _garder_l_ancienne_main(squelette: Skeleton3D) -> void:
	var os: Array[int] = [_droit.haut, _droit.bas, _droit.main]
	_bras_montre.resize(os.size())
	for i: int in os.size():
		if ancienne_main > 0.0:
			squelette.set_bone_pose_rotation(os[i], squelette.get_bone_pose_rotation(os[i]).slerp(
					_bras_garde[i], smoothstep(0.0, 1.0, ancienne_main)))
		_bras_montre[i] = squelette.get_bone_pose_rotation(os[i])


# Si la main est entrée dans la cuirasse, on la ramène à sa surface, et le bras
# se replie pour la suivre.
func _ecarter_la_main_du_corps(squelette: Skeleton3D, bras: Bras, force: float) -> void:
	var haut_du_dos: int = _dos[2]
	var vers_le_corps: Transform3D = squelette.get_bone_global_rest(haut_du_dos) \
			* squelette.get_bone_global_pose(haut_du_dos).affine_inverse()
	var main: Transform3D = squelette.get_bone_global_pose(bras.main)
	var poignet: Vector3 = vers_le_corps * main.origin
	var doigts: Vector3 = (vers_le_corps.basis * main.basis.y).normalized()
	var pousse := Vector3.ZERO
	for _essai: int in 4:
		var pire := Vector3.ZERO
		for distance: float in POINTS_DE_LA_MAIN:
			var sortie_du_corps: Vector3 = _sortir_de_la_cuirasse(poignet + pousse + doigts * distance)
			if sortie_du_corps.length() > pire.length():
				pire = sortie_du_corps
		if pire.length() < 0.002:
			break
		pousse += pire
	if pousse == Vector3.ZERO:
		return
	var coude: Vector3 = squelette.get_bone_global_pose(bras.bas).origin \
			- squelette.get_bone_global_pose(bras.haut).origin
	_plier_le_bras(squelette, bras, main.origin + vers_le_corps.basis.inverse() * pousse * force,
			main.basis.orthonormalized(), coude, 1.0)


# Le chemin le plus court pour sortir `point` de la cuirasse (zéro s'il est dehors).
func _sortir_de_la_cuirasse(point: Vector3) -> Vector3:
	var hauteur: float = inverse_lerp(CUIRASSE_EN_BAS.x, CUIRASSE_EN_HAUT.x, point.y)
	# Au-dessus des épaules et sous la ceinture, plus rien à éviter.
	var presence: float = smoothstep(-0.35, -0.1, hauteur) * (1.0 - smoothstep(0.95, 1.15, hauteur))
	var rayons: Vector2 = CUIRASSE + Vector2.ONE * EPAISSEUR_DE_LA_MAIN
	var milieu: float = lerpf(CUIRASSE_EN_BAS.y, CUIRASSE_EN_HAUT.y, hauteur)
	var a_plat := Vector2(point.x, point.z - milieu)
	var part: float = (a_plat / rayons).length()
	if part >= 1.0 or part < 0.01 or presence <= 0.0:
		return Vector3.ZERO
	var dehors: Vector2 = a_plat * (1.0 / part - 1.0) * presence
	return Vector3(dehors.x, 0.0, dehors.y)


# Pose un bras : le poignet à `place`, la main orientée comme `main`, le coude
# du côté de `vers_le_coude`. `force` : 0 = le geste normal, 1 = cette pose.
func _plier_le_bras(squelette: Skeleton3D, bras: Bras, place: Vector3, main: Basis,
		vers_le_coude: Vector3, force: float) -> void:
	var os: Array[int] = [bras.haut, bras.bas, bras.main]
	var geste: Array[Quaternion] = []
	for numero: int in os:
		geste.append(squelette.get_bone_pose_rotation(numero))

	# Un triangle dont on connaît les trois côtés : le bras, l'avant-bras, et
	# la distance entre l'épaule et le poignet. On en déduit le coude.
	var epaule: Vector3 = squelette.get_bone_global_pose(bras.haut).origin
	var a: float = bras.longueur_haut
	var b: float = bras.longueur_bas
	var vers: Vector3 = place - epaule
	var distance: float = clampf(vers.length(), 0.12, (a + b) * 0.998)
	var axe: Vector3 = vers.normalized()
	var x: float = (a * a - b * b + distance * distance) / (2.0 * distance)
	var hauteur: float = sqrt(maxf(a * a - x * x, 0.0))
	var pole: Vector3 = (vers_le_coude - axe * vers_le_coude.dot(axe)).normalized()
	var coude: Vector3 = epaule + axe * x + pole * hauteur
	var d1: Vector3 = (coude - epaule).normalized()
	var d2: Vector3 = (epaule + axe * distance - coude).normalized()
	var plan: Vector3 = d1.cross(d2).normalized()

	var repos: Basis = _repere(Vector3(bras.signe, 0, 0), Vector3(0, -bras.signe, 0))
	_orienter_depuis_le_repos(squelette, bras.haut, repos, _repere(d1, plan))
	# L'avant-bras vrille à moitié avec la main, comme un vrai.
	var paume_du_coude: Vector3 = _repere(d2, plan) * repos.inverse() * Vector3.DOWN
	var paume: Vector3 = main * squelette.get_bone_global_rest(bras.main).basis.orthonormalized().inverse() * Vector3.DOWN
	paume = (paume - d2 * paume.dot(d2)).normalized()
	var milieu: Vector3 = paume_du_coude + paume
	if milieu.length() < 0.2:
		milieu = paume_du_coude
	_orienter_depuis_le_repos(squelette, bras.bas,
			_repere(Vector3(bras.signe, 0, 0), Vector3.DOWN), _repere(d2, milieu))
	_orienter(squelette, bras.main, main)

	if force < 1.0:
		for i: int in os.size():
			squelette.set_bone_pose_rotation(os[i],
					geste[i].slerp(squelette.get_bone_pose_rotation(os[i]), force))


# `ferme` : 0 = main ouverte, 1 = doigts serrés.
func _fermer_les_doigts(squelette: Skeleton3D, bras: Bras, ferme: float, force: float) -> void:
	for phalange: Dictionary in bras.phalanges:
		var angles: Array = DOIGTS_SUR_L_ARC if bras.signe > 0.0 else DOIGTS_SUR_LA_CORDE[phalange["doigt"]]
		var voulu: Quaternion = (phalange["repos"] as Quaternion) \
				* Quaternion(phalange["axe"], deg_to_rad(angles[phalange["rang"]]) * ferme)
		squelette.set_bone_pose_rotation(phalange["os"],
				squelette.get_bone_pose_rotation(phalange["os"]).slerp(voulu, force))


# Les mains qui tremblent quand le bras fatigue. `decalage` : pour que les deux
# mains ne tremblent pas ensemble.
func _tremblement(decalage: float) -> Vector3:
	var t: float = _temps + decalage
	return Vector3(sin(t * 47.0) + 0.6 * sin(t * 71.0), sin(t * 53.0) + 0.6 * sin(t * 83.0), 0.0) \
			* (TREMBLEMENT_DES_MAINS * fatigue * 0.6)


# --- Petits outils -----------------------------------------------------------

func _apprendre_un_bras(cote: String, signe: float) -> Bras:
	var squelette: Skeleton3D = get_skeleton()
	var bras := Bras.new()
	bras.signe = signe
	bras.haut = squelette.find_bone(cote + "UpperArm")
	bras.bas = squelette.find_bone(cote + "LowerArm")
	bras.main = squelette.find_bone(cote + "Hand")
	var epaule: Vector3 = squelette.get_bone_global_rest(bras.haut).origin
	var coude: Vector3 = squelette.get_bone_global_rest(bras.bas).origin
	var poignet: Vector3 = squelette.get_bone_global_rest(bras.main).origin
	bras.longueur_haut = epaule.distance_to(coude)
	bras.longueur_bas = coude.distance_to(poignet)
	for doigt: String in DOIGTS_SUR_LA_CORDE:
		for rang: int in PHALANGES.size():
			var os: int = squelette.find_bone(cote + doigt + PHALANGES[rang])
			if os < 0:
				continue
			# Les doigts plient autour de l'axe du pouce, vers la paume.
			var repos: Basis = squelette.get_bone_global_rest(os).basis.orthonormalized()
			bras.phalanges.append({
				"os": os, "doigt": doigt, "rang": rang,
				"repos": squelette.get_bone_rest(os).basis.get_rotation_quaternion(),
				"axe": (repos.inverse() * Vector3(0, 0, -signe)).normalized(),
			})
	return bras


# L'orientation de la main quand ses doigts pointent vers `doigts` et que sa
# paume regarde vers `paume`.
func _orientation_de_la_main(bras: Bras, doigts: Vector3, paume: Vector3) -> Basis:
	var au_repos: Basis = _repere(Vector3(bras.signe, 0, 0), Vector3.DOWN)
	return _repere(doigts, paume) * au_repos.inverse() \
			* get_skeleton().get_bone_global_rest(bras.main).basis.orthonormalized()


# Une orientation dont le premier axe suit `direction`, le deuxième `normale`.
func _repere(direction: Vector3, normale: Vector3) -> Basis:
	var d: Vector3 = direction.normalized()
	var n: Vector3 = (normale - d * normale.dot(d)).normalized()
	return Basis(d, n, d.cross(n))


func _orienter_depuis_le_repos(squelette: Skeleton3D, os: int, repos: Basis, voulu: Basis) -> void:
	_orienter(squelette, os, voulu * repos.inverse()
			* squelette.get_bone_global_rest(os).basis.orthonormalized())


# Donne à un os cette orientation, sans le déplacer.
func _orienter(squelette: Skeleton3D, os: int, orientation: Basis) -> void:
	var pose: Transform3D = squelette.get_bone_global_pose(os)
	pose.basis = orientation.orthonormalized()
	squelette.set_bone_global_pose(os, pose)

extends SkeletonModifier3D
class_name GardeDeLame
## GardeDeLame : empêche l'arme d'un personnage d'entrer dans son propre corps.
##
## LE PROBLÈME. Les gestes ont été animés sans penser à la longueur de l'arme
## (ou avec une autre arme). Au bout d'un grand coup, la pointe de l'épée du
## boss finissait dans sa propre cuisse ; en roulant, l'épée du héros passait
## dans sa tête. Le contrôle des traversées les a tous trouvés.
##
## L'IDÉE (comme dans les jeux professionnels). Le geste se joue normalement.
## Puis, juste avant l'affichage, ce nœud regarde la pose : si la lame entre
## dans le corps (les capsules de `CorpsEnCapsules`), il tourne le poignet
## juste assez pour la sortir, avec une petite marge. Le reste du corps ne
## bouge pas : le geste garde son allure et son rythme. Comme la correction
## grandit avec la profondeur, elle arrive et repart en douceur.
##
## SANS À-COUP. Il y a souvent deux façons de sortir la lame (par la gauche ou
## par la droite). Choisies à neuf à chaque image, elles alternaient, et le
## poignet claquait d'un côté à l'autre. La garde se souvient donc de la
## correction de l'image d'avant et repart d'elle ; elle ne change de côté que
## si l'autre est nettement meilleur, et le poignet a une vitesse maximale.
##
## Pourquoi le poignet : c'est l'articulation la plus proche de l'arme. La
## tourner un peu déplace beaucoup la pointe, sans changer la posture du
## personnage (son coup reste bien lisible pour le joueur).
##
## Ce nœud ne change NI la portée NI le moment des coups : les dégâts sont
## décidés ailleurs (`ZonesTouche` pour les créatures, `Lame` pour le héros).
##
## Godot l'appelle à chaque image, après le geste et après les autres
## corrections du squelette (il doit être le dernier enfant du squelette).

## La lame s'arrête à cette distance du corps (en mètres, à la taille du modèle).
const MARGE: float = 0.035
## On corrige en quelques petits pas : après un pas, la lame peut toucher une
## autre partie du corps.
const PAS_MAX: int = 6
## Le poignet tourne au plus de tant par pas, et de tant en tout (radians).
const ANGLE_PAR_PAS_MAX: float = 0.5
const ANGLE_TOTAL_MAX: float = 1.6
## Quand le personnage est en boule (la roulade), la lame est coincée entre
## deux parties du corps : la sortir de l'une l'enfonce dans l'autre. On fait
## alors d'autres pas, plus petits, qui écoutent toutes les parties à la fois.
const PAS_COINCEE_MAX: int = 14
const PART_DU_PAS_COINCEE: float = 0.6

## La correction se relâche à cette vitesse quand la lame est libre, et ne
## change jamais plus vite que la vitesse maximale (en radians par seconde).
const VITESSE_DE_RELACHE: float = 6.0
const VITESSE_MAX: float = 16.0
## On change de côté si l'autre sort la lame de tant de mètres en plus.
const GAIN_POUR_CHANGER: float = 0.02
## En allant doucement vers la bonne correction, la lame peut s'enfoncer de tant
## de mètres de plus ; au-delà, le poignet y va d'un coup. Le héros, qu'on voit
## toujours de près et qui roule vite, préfère la douceur.
const ENFONCEE_EN_CHEMIN: float = 0.03
const ENFONCEE_EN_CHEMIN_DU_HEROS: float = 0.05
## Après un trou plus long que ça (en secondes), on repart de zéro.
const OUBLI: float = 0.25

var _corps: CorpsEnCapsules = null
## Les lames à surveiller : { os, pied, pointe, ignore } (voir `CorpsEnCapsules`).
var _lames: Array[Dictionary] = []
# La correction de l'image d'avant : { numéro de la lame : rotation }.
var _corrections: Dictionary = {}
var _enfoncee_en_chemin: float = ENFONCEE_EN_CHEMIN


## Ajoute la garde à une créature : ses armes sont peintes dans son maillage.
## `bras_armes` : les mains qui tiennent une arme (« R », « L »).
static func installer_sur_une_creature(squelette: Skeleton3D, bras_armes: Array) -> GardeDeLame:
	var corps: CorpsEnCapsules = CorpsEnCapsules.mesurer(squelette)
	var lames: Array[Dictionary] = []
	for arme: Dictionary in corps.armes_peintes:
		if bras_armes.has(arme["cote"]):
			lames.append(arme)
	return _installer(squelette, corps, lames)


## Ajoute la garde au héros : son épée est un modèle tenu par la main droite.
## `epee` : le modèle de l'épée, accroché à la main (son `transform` est
## compté depuis la main). `part_du_manche` : comme dans `armes.gd`.
static func installer_sur_le_heros(squelette: Skeleton3D, epee: Node3D, part_du_manche: float) -> GardeDeLame:
	var corps: CorpsEnCapsules = CorpsEnCapsules.mesurer(squelette)
	var lame: Lame = Lame.creer(epee, part_du_manche, 0.1)
	var lames: Array[Dictionary] = [{
		"nom": "épée",
		"os": squelette.find_bone(&"RightHand"),
		"pied": epee.transform * lame.pied_local,
		"pointe": epee.transform * lame.pointe_locale,
		"ignore": corps.os_ignores("R"),
	}]
	var garde: GardeDeLame = _installer(squelette, corps, lames)
	garde._enfoncee_en_chemin = ENFONCEE_EN_CHEMIN_DU_HEROS
	return garde


static func _installer(squelette: Skeleton3D, corps: CorpsEnCapsules, lames: Array[Dictionary]) -> GardeDeLame:
	var garde: GardeDeLame = GardeDeLame.new()
	garde.name = "GardeDeLame"
	garde._corps = corps
	garde._lames = lames
	squelette.add_child(garde)
	return garde


## Les lames surveillées (le contrôle des traversées s'en sert).
func lames() -> Array[Dictionary]:
	return _lames


## Le corps en capsules utilisé (le contrôle des traversées s'en sert).
func corps() -> CorpsEnCapsules:
	return _corps


## Oublie la correction de l'image d'avant (le contrôle des traversées s'en
## sert avant chaque geste).
func oublier() -> void:
	_corrections.clear()


func _process_modification_with_delta(delta: float) -> void:
	var squelette: Skeleton3D = get_skeleton()
	if squelette == null:
		return
	if delta > OUBLI:
		oublier()
	for i: int in _lames.size():
		_sortir_la_lame(squelette, i, delta)


# Tourne la main pour que la lame soit hors du corps, sans à-coup. La
# correction est comptée depuis l'avant-bras : quand le corps roule, elle roule
# avec lui.
func _sortir_la_lame(squelette: Skeleton3D, numero: int, delta: float) -> void:
	var lame: Dictionary = _lames[numero]
	var os: int = lame["os"]
	var brute: Transform3D = squelette.get_bone_global_pose(os)
	var avant_bras: Quaternion = squelette.get_bone_global_pose(squelette.get_bone_parent(os)).basis.get_rotation_quaternion()
	var est_nouvelle: bool = not _corrections.has(numero)
	var avant: Quaternion = _corrections.get(numero, Quaternion.IDENTITY)
	# 1. On repart de la correction d'avant, un peu relâchée.
	var voulue: Quaternion = _vers(avant, Quaternion.IDENTITY, VITESSE_DE_RELACHE * delta)
	var profondeur: float = _chercher(squelette, lame, brute, avant_bras, voulue)
	voulue = _correction(squelette, os, brute, avant_bras)
	# 2. Encore enfoncée : on essaie aussi en repartant du geste brut.
	if profondeur > GAIN_POUR_CHANGER and not avant.is_equal_approx(Quaternion.IDENTITY):
		var autre_profondeur: float = _chercher(squelette, lame, brute, avant_bras, Quaternion.IDENTITY)
		if autre_profondeur < profondeur - GAIN_POUR_CHANGER:
			voulue = _correction(squelette, os, brute, avant_bras)
			profondeur = autre_profondeur
	# 3. Le poignet ne tourne pas plus vite que permis... sauf si, en chemin, la
	# lame passait en plein dans le corps : un geste vif se voit moins.
	if not est_nouvelle:
		var freinee: Quaternion = _vers(avant, voulue, VITESSE_MAX * delta)
		if not freinee.is_equal_approx(voulue):
			_poser(squelette, os, brute, avant_bras, freinee)
			var en_chemin: Dictionary = _la_pire(_corps.traversees(squelette, lame, MARGE))
			if en_chemin.is_empty() or en_chemin["profondeur"] < profondeur + _enfoncee_en_chemin:
				voulue = freinee
	_corrections[numero] = voulue
	_poser(squelette, os, brute, avant_bras, voulue)


# Une rotation qui va de `de` vers `a`, d'un angle limité.
func _vers(de: Quaternion, a: Quaternion, angle_max: float) -> Quaternion:
	var angle: float = de.angle_to(a)
	return a if angle <= maxf(angle_max, 0.0001) else de.slerp(a, angle_max / angle).normalized()


func _poser(squelette: Skeleton3D, os: int, brute: Transform3D, avant_bras: Quaternion, correction: Quaternion) -> void:
	var main: Transform3D = brute
	main.basis = Basis(avant_bras * correction * avant_bras.inverse()) * brute.basis
	squelette.set_bone_global_pose(os, main)


# La correction de la pose actuelle, comptée depuis l'avant-bras.
func _correction(squelette: Skeleton3D, os: int, brute: Transform3D, avant_bras: Quaternion) -> Quaternion:
	var main: Quaternion = squelette.get_bone_global_pose(os).basis.get_rotation_quaternion()
	return (avant_bras.inverse() * main * brute.basis.get_rotation_quaternion().inverse() * avant_bras).normalized()


# Tourne la main, pas à pas, jusqu'à ce que la lame soit hors du corps, en
# partant de la correction `depart_de`. Si on n'y arrive pas, on garde la pose où
# elle est la moins enfoncée. Répond la profondeur qui reste (avec la marge).
func _chercher(squelette: Skeleton3D, lame: Dictionary, brute: Transform3D, avant_bras: Quaternion,
		depart_de: Quaternion) -> float:
	_poser(squelette, lame["os"], brute, avant_bras, depart_de)
	var angle_total: float = depart_de.get_angle()
	var meilleure_pose: Transform3D = squelette.get_bone_global_pose(lame["os"])
	var moindre_profondeur: float = INF
	for _pas: int in PAS_MAX + 1:
		# La traversée la plus profonde (en comptant la marge).
		var pire: Dictionary = _la_pire(_corps.traversees(squelette, lame, MARGE))
		if pire.is_empty():
			return 0.0
		var main: Transform3D = squelette.get_bone_global_pose(lame["os"])
		if pire["profondeur"] < moindre_profondeur:
			moindre_profondeur = pire["profondeur"]
			meilleure_pose = main
		if _pas == PAS_MAX:
			break
		# Le bras de levier : du poignet au point enfoncé.
		var levier: Vector3 = (pire["point"] as Vector3) - main.origin
		var axe: Vector3 = levier.cross(pire["pousse"] as Vector3)
		if levier.length() < 0.05 or axe.length() < 0.0001:
			break  # Le point est contre le poignet : tourner n'y changerait rien.
		# Tourner de cet angle autour de l'axe fait reculer le point de la profondeur.
		var angle: float = minf(atan2(pire["profondeur"], levier.length()), ANGLE_PAR_PAS_MAX)
		angle = minf(angle, ANGLE_TOTAL_MAX - angle_total)
		if angle <= 0.0001:
			break
		angle_total += angle
		main.basis = Basis(axe.normalized(), angle) * main.basis
		squelette.set_bone_global_pose(lame["os"], main)
	# Coincée : on repart de la meilleure pose, en écoutant tout le corps.
	squelette.set_bone_global_pose(lame["os"], meilleure_pose)
	for _pas: int in PAS_COINCEE_MAX:
		var traversees: Array[Dictionary] = _corps.traversees(squelette, lame, MARGE)
		if traversees.is_empty():
			return 0.0
		var main: Transform3D = squelette.get_bone_global_pose(lame["os"])
		var profondeur: float = _la_pire(traversees)["profondeur"]
		if profondeur < moindre_profondeur:
			moindre_profondeur = profondeur
			meilleure_pose = main
		# Chaque partie touchée pousse dans son sens : on additionne.
		var rotation_voulue: Vector3 = Vector3.ZERO
		for traversee: Dictionary in traversees:
			var levier: Vector3 = (traversee["point"] as Vector3) - main.origin
			if levier.length() < 0.05:
				continue
			rotation_voulue += levier.cross(traversee["pousse"] as Vector3) * traversee["profondeur"] / levier.length_squared()
		var angle: float = minf(rotation_voulue.length() * PART_DU_PAS_COINCEE, ANGLE_PAR_PAS_MAX)
		if angle <= 0.0001:
			break
		var essai: Basis = Basis(rotation_voulue.normalized(), angle) * main.basis
		if (essai * brute.basis.inverse()).get_rotation_quaternion().get_angle() > ANGLE_TOTAL_MAX:
			break
		main.basis = essai
		squelette.set_bone_global_pose(lame["os"], main)
	squelette.set_bone_global_pose(lame["os"], meilleure_pose)
	return moindre_profondeur


# La traversée la plus profonde (un dictionnaire vide s'il n'y en a pas).
func _la_pire(traversees: Array[Dictionary]) -> Dictionary:
	var pire: Dictionary = {}
	for traversee: Dictionary in traversees:
		if pire.is_empty() or traversee["profondeur"] > pire["profondeur"]:
			pire = traversee
	return pire

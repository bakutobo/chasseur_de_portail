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

var _corps: CorpsEnCapsules = null
## Les lames à surveiller : { os, pied, pointe, ignore } (voir `CorpsEnCapsules`).
var _lames: Array[Dictionary] = []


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
	return _installer(squelette, corps, lames)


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


func _process_modification() -> void:
	var squelette: Skeleton3D = get_skeleton()
	if squelette == null:
		return
	for lame: Dictionary in _lames:
		_sortir_la_lame(squelette, lame)


# Tourne la main, pas à pas, jusqu'à ce que la lame soit hors du corps. Si on
# n'y arrive pas, on garde la pose où elle est la moins enfoncée.
func _sortir_la_lame(squelette: Skeleton3D, lame: Dictionary) -> void:
	var depart: Transform3D = squelette.get_bone_global_pose(lame["os"])
	var angle_total: float = 0.0
	var meilleure_pose: Transform3D = depart
	var moindre_profondeur: float = INF
	for _pas: int in PAS_MAX + 1:
		# La traversée la plus profonde (en comptant la marge).
		var pire: Dictionary = _la_pire(_corps.traversees(squelette, lame, MARGE))
		if pire.is_empty():
			return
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
			return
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
		if (essai * depart.basis.inverse()).get_rotation_quaternion().get_angle() > ANGLE_TOTAL_MAX:
			break
		main.basis = essai
		squelette.set_bone_global_pose(lame["os"], main)
	squelette.set_bone_global_pose(lame["os"], meilleure_pose)


# La traversée la plus profonde (un dictionnaire vide s'il n'y en a pas).
func _la_pire(traversees: Array[Dictionary]) -> Dictionary:
	var pire: Dictionary = {}
	for traversee: Dictionary in traversees:
		if pire.is_empty() or traversee["profondeur"] > pire["profondeur"]:
			pire = traversee
	return pire

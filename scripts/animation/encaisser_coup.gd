extends SkeletonModifier3D
class_name EncaisserCoup
## EncaisserCoup : quand un personnage prend un coup, le haut de son corps
## encaisse. La poitrine part en arrière du côté frappé, se tord un peu, puis
## revient, comme un ressort.
##
## C'est AJOUTÉ par-dessus l'animation (« additif ») : le geste de la
## créature ou du héros continue, il est juste penché par le choc. Rien ne
## change dans le jeu : ni les temps, ni les distances, ni les coups.
##
## Le ressort : à chaque coup, on donne de la vitesse à un angle (en
## radians par seconde). Une force le ramène à zéro (la raideur), une autre
## le freine (l'amorti) : il part, revient, dépasse à peine, s'arrête.
## L'angle est partagé entre le ventre, la poitrine et la tête.

## La vitesse donnée à l'angle par un coup normal (radians par seconde).
const ELAN_D_UN_COUP: float = 5.5
## Un coup qui vient du côté fait aussi tourner les épaules (part de l'élan).
const PART_DE_TORSION: float = 0.5
const RAIDEUR: float = 130.0
const AMORTI: float = 15.0
## Le plus grand angle (radians), même après plusieurs coups d'affilée.
const ANGLE_MAX: float = 0.5
## Les os qui encaissent et la part de l'angle de chacun : son nom chez le
## héros, son nom chez les créatures (Rigify), sa part.
const OS_QUI_ENCAISSENT: Array[Array] = [
	["Spine", "DEF-spine.001", 0.3],
	["Chest", "DEF-spine.002", 0.4],
	["UpperChest", "DEF-spine.003", 0.2],
	["Head", "DEF-head", 0.1],
]

## Faux pour revenir aux coups d'avant (outil `film_morts --sans`).
static var permis: bool = true

var _os: PackedInt32Array = PackedInt32Array()
var _parts: PackedFloat32Array = PackedFloat32Array()
# L'angle et sa vitesse, rangés comme un vecteur (axe × angle), dans le
# repère du squelette.
var _angle: Vector3 = Vector3.ZERO
var _vitesse: Vector3 = Vector3.ZERO


## Pose le modificateur sur un squelette. À poser AVANT la garde de lame, qui
## doit voir la poitrine déjà penchée.
static func installer(squelette: Skeleton3D) -> EncaisserCoup:
	var encaisse: EncaisserCoup = EncaisserCoup.new()
	encaisse.name = "EncaisserCoup"
	for os: Array in OS_QUI_ENCAISSENT:
		var numero: int = CorpsEnCapsules.trouver_os(squelette, os[0], os[1])
		if numero >= 0:
			encaisse._os.append(numero)
			encaisse._parts.append(os[2])
	squelette.add_child(encaisse)
	return encaisse


## Le coup arrive : `direction` est le sens où il pousse (dans le monde),
## `force` vaut 1 pour un coup normal.
func recevoir(direction: Vector3, force: float = 1.0) -> void:
	var squelette: Skeleton3D = get_skeleton()
	if squelette == null or _os.is_empty() or not permis:
		return
	var pousse: Vector3 = squelette.global_basis.inverse() * Vector3(direction.x, 0.0, direction.z)
	if pousse.is_zero_approx():
		return
	pousse = pousse.normalized()
	# Le haut du corps bascule dans le sens de la poussée (autour de l'axe
	# couché en travers), et se tord si le coup vient du côté.
	var bascule: Vector3 = Vector3.UP.cross(pousse)
	var cote: float = pousse.dot(Vector3.RIGHT)
	_vitesse += (bascule + Vector3.UP * cote * PART_DE_TORSION) * ELAN_D_UN_COUP * clampf(force, 0.3, 2.0)


func _process_modification_with_delta(delta: float) -> void:
	if _angle.is_zero_approx() and _vitesse.is_zero_approx():
		return
	var pas: float = minf(delta, 1.0 / 30.0)
	# Pendant un arrêt sur image, le temps ne passe pas (`pas` vaut 0) : le
	# ressort ne bouge pas, on garde juste la pose qu'il a.
	if pas > 0.0:
		_vitesse += (-RAIDEUR * _angle - AMORTI * _vitesse) * pas
		_angle += _vitesse * pas
		if _angle.length() > ANGLE_MAX:
			_angle = _angle.normalized() * ANGLE_MAX
		if _angle.length() < 0.0005 and _vitesse.length() < 0.005:
			_angle = Vector3.ZERO
			_vitesse = Vector3.ZERO
			return
	if _angle.is_zero_approx():
		return  # Le coup vient d'arriver pendant un arrêt sur image : rien à tourner encore.
	var squelette: Skeleton3D = get_skeleton()
	var axe: Vector3 = _angle.normalized()
	for i: int in _os.size():
		var os: int = _os[i]
		# L'axe, du repère du squelette vers celui de l'os.
		var axe_de_l_os: Vector3 = (squelette.get_bone_global_pose(os).basis.inverse() * axe).normalized()
		var tourne: Quaternion = Quaternion(axe_de_l_os, _angle.length() * _parts[i])
		squelette.set_bone_pose_rotation(os, squelette.get_bone_pose_rotation(os) * tourne)

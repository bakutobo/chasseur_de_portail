class_name TissuSouple
extends SkeletonModifier3D
## TissuSouple : donne une vraie physique à ce qui pend (cape, tabard, plumet...).
##
## Comment ça marche :
##   - Dans Blender, la pièce a ses propres os, rangés en cordes : « Cape.1.1 »,
##     « Cape.1.2 »... (corde 1, os 1 ; corde 1, os 2...).
##   - Ici, chaque bout d'os est un point qui a un poids. À chaque image, il
##     garde son élan, il tombe, l'air le freine, puis on corrige :
##     les os gardent leur longueur, les cordes voisines restent côte à côte,
##     et rien n'entre dans le corps, dans le bouclier ni dans le sol.
##   - Enfin on tourne les os pour qu'ils passent par ces points.
##
## Pour s'en servir : poser ce nœud sous le Skeleton3D, après les autres
## corrections du squelette, et écrire le nom des os dans `prefixe`.

## Le début du nom des os (« Cape » pour « Cape.1.1 »).
@export var prefixe: String = "Cape"
## Quand le personnage bouge, quelle part du mouvement le tissu « rate ».
## 0 : il suit le corps comme du bois. 1 : il reste entièrement en arrière.
@export_range(0.0, 1.0) var retard: float = 0.16
## Le poids (m/s²) et le frein de l'air (plus grand : il se balance moins).
@export var poids: float = 9.8
@export var frein: float = 3.2
## Combien chaque os revient vers sa place de repos, du haut vers le bas.
@export var raideur: PackedFloat32Array = [14.0, 5.0, 1.6, 0.9, 0.6]
## La même chose quand le bouclier est rangé par-dessus : il plaque le haut.
@export var raideur_sous_le_bouclier: PackedFloat32Array = [60.0, 45.0, 9.0, 1.4, 0.7]
@export var vent: float = 0.5
## Le bouclier au dos (null, ou caché : aucun effet).
@export var bouclier: Node3D
## Le corps : [os du début, os de la fin, rayon]. Les os absents sont ignorés.
@export var corps: Array = [
	["Hips", "UpperChest", 0.17], ["LeftUpperLeg", "LeftLowerLeg", 0.12], ["RightUpperLeg", "RightLowerLeg", 0.12],
	["LeftLowerLeg", "LeftFoot", 0.10], ["RightLowerLeg", "RightFoot", 0.10],
	["DEF-hips", "DEF-spine.003", 0.21], ["DEF-thigh.L", "DEF-shin.L", 0.14], ["DEF-thigh.R", "DEF-shin.R", 0.14],
	["DEF-shin.L", "DEF-foot.L", 0.12], ["DEF-shin.R", "DEF-foot.R", 0.12],
]

const PAS: float = 1.0 / 120.0
const EPAISSEUR: float = 0.025
const PLI_MAX: float = 0.7
## Un bond plus grand que ça en une image (en mètres) est une téléportation :
## le tissu reprend sa place au lieu de s'étirer derrière.
const BOND_MAX: float = 1.5
## Un personnage qui change de taille (le boss qui se téléporte) : même chose.
const CHANGEMENT_DE_TAILLE_MAX: float = 0.01
## Le bouclier, vu dans son propre repère (mètres).
const DEMI_LARGEUR_BOUCLIER: float = 0.29
const BAS_BOUCLIER: float = -0.50
const HAUT_BOUCLIER: float = 0.42

var _cordes: Array[PackedInt32Array] = []   # les os de chaque corde
var _parent: int = -1
var _longueurs: Array[PackedFloat32Array] = []
var _p: Array[PackedVector3Array] = []      # où sont les points (monde)
var _avant: Array[PackedVector3Array] = []  # où ils étaient au pas d'avant
var _parent_avant: Transform3D
var _pret: bool = false
# La taille du personnage dans le monde : le boss est 1,8 fois plus grand que
# son modèle, l'épaisseur de son corps aussi.
var _taille: float = 1.0
var _reste: float = 0.0
## Pour les ralentis des vidéos d'essai (1 : vitesse normale).
var allure: float = 1.0
var _temps: float = 0.0


func _trouver_les_os(sk: Skeleton3D) -> void:
	var corde: int = 1
	while sk.find_bone("%s.%d.1" % [prefixe, corde]) != -1:
		var os_: PackedInt32Array = []
		while sk.find_bone("%s.%d.%d" % [prefixe, corde, os_.size() + 1]) != -1:
			os_.append(sk.find_bone("%s.%d.%d" % [prefixe, corde, os_.size() + 1]))
		_cordes.append(os_)
		corde += 1
	if not _cordes.is_empty():
		_parent = sk.get_bone_parent(_cordes[0][0])


## Le tissu reprend sa place d'un coup (téléportation, début d'une scène).
func remettre_en_place() -> void:
	_pret = false


# Où seraient les points si la pièce était rigide (monde).
func _places_de_repos(sk: Skeleton3D, parent: Transform3D) -> Array[PackedVector3Array]:
	var places: Array[PackedVector3Array] = []
	for corde: PackedInt32Array in _cordes:
		var ligne: PackedVector3Array = []
		var t: Transform3D = parent
		for os_: int in corde:
			t = t * sk.get_bone_rest(os_)
			ligne.append(t.origin)
		var l: float = sk.get_bone_rest(corde[-1]).origin.length() if corde.size() > 1 else 0.2
		ligne.append(t * Vector3(0.0, l, 0.0))
		places.append(ligne)
	return places


func _process_modification_with_delta(delta: float) -> void:
	var sk: Skeleton3D = get_skeleton()
	if _cordes.is_empty():
		_trouver_les_os(sk)
		if _cordes.is_empty():
			return
	var monde: Transform3D = sk.global_transform
	var parent: Transform3D = monde * sk.get_bone_global_pose(_parent)
	var taille: float = absf(monde.basis.get_scale().x)
	if absf(taille - _taille) > CHANGEMENT_DE_TAILLE_MAX * taille:
		_taille = taille
		_pret = false
	var repos: Array[PackedVector3Array] = _places_de_repos(sk, parent)
	if _pret and parent.origin.distance_to(_parent_avant.origin) > BOND_MAX:
		_pret = false
	if not _pret:
		_p = repos.duplicate(true)
		_avant = repos.duplicate(true)
		_longueurs.clear()
		for ligne: PackedVector3Array in repos:
			var l: PackedFloat32Array = []
			for k in ligne.size() - 1:
				l.append(ligne[k].distance_to(ligne[k + 1]))
			_longueurs.append(l)
		_parent_avant = parent
		_pret = true

	# Le corps emmène le tissu avec lui (sauf la part « retard »).
	var emmene: Transform3D = parent * _parent_avant.affine_inverse()
	_parent_avant = parent
	for c in _p.size():
		for k in _p[c].size():
			_p[c][k] = _p[c][k].lerp(emmene * _p[c][k], 1.0 - retard)
			_avant[c][k] = _avant[c][k].lerp(emmene * _avant[c][k], 1.0 - retard)

	var capsules: Array = []
	for partie: Array in corps:
		var a: int = sk.find_bone(partie[0])
		var b: int = sk.find_bone(partie[1])
		if a != -1 and b != -1:
			capsules.append([monde * sk.get_bone_global_pose(a).origin, monde * sk.get_bone_global_pose(b).origin, (float(partie[2]) + EPAISSEUR) * _taille])
	var est_sous_le_bouclier: bool = bouclier != null and bouclier.is_visible_in_tree()
	var raideurs: PackedFloat32Array = raideur_sous_le_bouclier if est_sous_le_bouclier else raideur

	_reste = minf(_reste + delta * allure, 0.05)
	while _reste >= PAS:
		_reste -= PAS
		_temps += PAS
		_avancer(repos, raideurs, capsules, est_sous_le_bouclier, monde.origin.y)
	_tourner_les_os(sk, monde)


func _avancer(repos: Array[PackedVector3Array], raideurs: PackedFloat32Array, capsules: Array, sous_bouclier: bool, sol: float) -> void:
	var garde: float = exp(-frein * PAS)
	var souffle := Vector3(sin(_temps * 1.3), 0.0, sin(_temps * 0.8 + 1.0)) * vent
	for c in _p.size():
		_p[c][0] = repos[c][0]
		for k in range(1, _p[c].size()):
			var p: Vector3 = _p[c][k]
			var elan: Vector3 = (p - _avant[c][k]) * garde
			_avant[c][k] = p
			p += elan + (Vector3.DOWN * poids + souffle) * PAS * PAS
			var r: float = raideurs[mini(k - 1, raideurs.size() - 1)]
			_p[c][k] = p.lerp(repos[c][k], 1.0 - exp(-r * PAS))
	for tour in 3:
		# Les cordes voisines restent côte à côte, dans le bon ordre.
		for c in _p.size() - 1:
			for k in range(1, mini(_p[c].size(), _p[c + 1].size())):
				var sens: Vector3 = repos[c + 1][k] - repos[c][k]
				var manque: float = 0.45 * sens.length() - (_p[c + 1][k] - _p[c][k]).dot(sens.normalized())
				if manque > 0.0:
					_p[c][k] -= sens.normalized() * manque * 0.5
					_p[c + 1][k] += sens.normalized() * manque * 0.5
				var large: float = repos[c][k].distance_to(repos[c + 1][k])
				var ecart: Vector3 = _p[c + 1][k] - _p[c][k]
				var l: float = maxf(ecart.length(), 0.001)
				var voulu: float = clampf(l, large * 0.8, large * 1.04)
				var pousse: Vector3 = ecart * (0.5 * (l - voulu) / l)
				_p[c][k] += pousse
				_p[c + 1][k] -= pousse
		for c in _p.size():
			for k in range(1, _p[c].size()):
				var p: Vector3 = _p[c][k]
				# Rien ne traverse le corps...
				for capsule: Array in capsules:
					var proche: Vector3 = Geometry3D.get_closest_point_to_segment(p, capsule[0], capsule[1])
					var d: Vector3 = p - proche
					if d.length_squared() < capsule[2] * capsule[2]:
						p = proche + d.normalized() * capsule[2]
				# ... ni le bouclier : le tissu reste entre lui et le dos.
				if sous_bouclier:
					var t: Transform3D = bouclier.global_transform
					var q: Vector3 = t.affine_inverse() * p
					if absf(q.x) < DEMI_LARGEUR_BOUCLIER and q.y > BAS_BOUCLIER and q.y < HAUT_BOUCLIER and q.z < EPAISSEUR:
						q.z = EPAISSEUR
						p = t * q
				p.y = maxf(p.y, sol + EPAISSEUR * _taille)
				# Les os gardent leur longueur, et le tissu ne se casse pas en deux :
				# un os ne plie pas de plus de 40 degrés par rapport à celui du dessus.
				var haut: Vector3 = _p[c][k - 1]
				if k >= 2:
					var suite: Vector3 = (haut - _p[c][k - 2]).normalized()
					var ici: Vector3 = (p - haut).normalized()
					var angle: float = suite.angle_to(ici)
					if angle > PLI_MAX and angle < 3.1:
						ici = suite.slerp(ici, PLI_MAX / angle)
						p = haut + ici * _longueurs[c][k - 1]
						_avant[c][k] = _avant[c][k].lerp(p, 0.08)
				_p[c][k] = haut + (p - haut).normalized() * _longueurs[c][k - 1]


func _tourner_les_os(sk: Skeleton3D, monde: Transform3D) -> void:
	var vers_sk: Transform3D = monde.affine_inverse()
	var haut: Basis = sk.get_bone_global_pose(_parent).basis.orthonormalized()
	for c in _cordes.size():
		var b: Basis = haut
		for k in _cordes[c].size():
			var os_: int = _cordes[c][k]
			var parent: Basis = b
			b = parent * sk.get_bone_rest(os_).basis.orthonormalized()
			var direction: Vector3 = (vers_sk.basis * (_p[c][k + 1] - _p[c][k])).normalized()
			b = Basis(Quaternion(b.y.normalized(), direction)) * b
			# Le tissu se vrille pour suivre les cordes voisines.
			if _cordes.size() > 1:
				var g: int = maxi(c - 1, 0)
				var d: int = mini(c + 1, _cordes.size() - 1)
				var travers: Vector3 = vers_sk.basis * (_p[d][k + 1] - _p[g][k + 1])
				travers = (travers - direction * travers.dot(direction)).normalized()
				if travers.length() > 0.5 and travers.dot(b.x) > 0.0:
					b = Basis(Quaternion(b.x.normalized(), travers)) * b
			b = b.orthonormalized()
			sk.set_bone_pose_rotation(os_, (parent.inverse() * b).get_rotation_quaternion())

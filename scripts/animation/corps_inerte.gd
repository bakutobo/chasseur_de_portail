extends PhysicalBoneSimulator3D
class_name CorpsInerte
## CorpsInerte : à sa mort, une créature tombe comme un vrai corps (ce que les
## jeux appellent une « ragdoll », une poupée de chiffon).
##
## Comment ça marche :
##   - Chaque grand os du corps (bassin, colonne, tête, bras, cuisses, tibias)
##     reçoit un petit corps physique en forme de capsule. Ce sont les mêmes
##     capsules que la garde de lame (`scripts/combat/corps_en_capsules.gd`),
##     mesurées sur le modèle et rangées à l'avance.
##   - Deux os voisins sont tenus par une « rotule » qui ne plie pas trop loin
##     (comme une épaule ou une hanche).
##   - Tant que la créature vit, tout ça est prêt mais rangé de côté : ça ne
##     coûte rien. À la mort, on joue le début de l'animation de mort, puis
##     on lâche le corps : Godot (avec Jolt) le fait tomber, poussé dans le
##     sens du coup qui l'a tué. Le passage de l'animation à la physique se
##     fait en douceur (`influence` monte de 0 à 1).
##
## Tout est fabriqué au chargement de la créature (`preparer`), jamais au
## moment de la mort : sinon le jeu figerait une image.

## Combien de corps peuvent tomber en même temps. Au-delà, la créature garde
## son animation de mort (personne ne voit la différence dans la mêlée).
const NOMBRE_MAXIMUM: int = 6
## Combien de temps on joue l'animation de mort avant de lâcher le corps (s).
const DEBUT_DU_LACHER: float = 0.18
## Combien de temps dure le passage de l'animation à la physique (s).
const DUREE_DU_PASSAGE: float = 0.15
## Ce qu'un corps touche : le monde et les petits obstacles du décor.
const MASQUE: int = 1 | (1 << 9)
## La poussée du coup mortel (m/s donnés au haut du corps, pour un coup normal).
const ELAN_DU_COUP: float = 2.4
## Jusqu'où une rotule plie (radians) : sur les côtés, et en se tordant.
const PLI_MAX: float = 0.75
const TORSION_MAX: float = 0.35
## Le poids de chaque partie, en part du poids total (~ un humain).
const MASSE_TOTALE: float = 70.0
## Les os qui reçoivent un corps : ceux des capsules, sauf le cou (trop court).
const OS_IGNORES: Array[String] = ["cou"]

static var _en_cours: int = 0
## Faux pour revenir aux morts d'avant (outil `film_morts --sans`).
static var permis: bool = true

## La retouche qui passe juste après la physique (voir `GardeLaTaille`).
var taille: GardeLaTaille = null
var _haut_du_corps: Array[PhysicalBone3D] = []
var _bassin: PhysicalBone3D
var _lache: bool = false


## Prépare le corps inerte d'un squelette (sans le mettre en jeu).
static func preparer(squelette: Skeleton3D) -> CorpsInerte:
	var corps: CorpsEnCapsules = CorpsEnCapsules.mesurer(squelette)
	if corps.capsules.is_empty():
		return null
	var inerte: CorpsInerte = CorpsInerte.new()
	inerte.name = "CorpsInerte"
	var masse: float = MASSE_TOTALE / corps.capsules.size()
	for capsule: Dictionary in corps.capsules:
		if capsule["nom"] in OS_IGNORES:
			continue
		var os: PhysicalBone3D = PhysicalBone3D.new()
		os.name = "Os_" + squelette.get_bone_name(capsule["os"])
		os.set("bone_name", squelette.get_bone_name(capsule["os"]))
		os.collision_layer = 0
		os.collision_mask = MASQUE
		os.mass = masse
		os.friction = 0.9
		os.linear_damp = 0.4
		os.angular_damp = 2.0
		# La rotule est à l'origine de l'os (là où il tient à son parent).
		# Son axe X (l'axe de torsion de Godot) est tourné le long de l'os (Y).
		os.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		os.joint_rotation = Vector3(0.0, 0.0, PI * 0.5)
		os.set("joint_constraints/swing_span", rad_to_deg(PLI_MAX))
		os.set("joint_constraints/twist_span", rad_to_deg(TORSION_MAX))
		os.set("joint_constraints/softness", 0.8)
		os.set("joint_constraints/relaxation", 1.0)
		var forme: CollisionShape3D = CollisionShape3D.new()
		var saucisse: CapsuleShape3D = CapsuleShape3D.new()
		var bas: Vector3 = capsule["bas"]
		var haut: Vector3 = capsule["haut"]
		saucisse.radius = maxf(0.04, capsule["rayon"])
		saucisse.height = maxf(saucisse.radius * 2.0 + 0.01, bas.distance_to(haut) + saucisse.radius * 2.0)
		forme.shape = saucisse
		forme.position = (bas + haut) * 0.5
		os.add_child(forme)
		inerte.add_child(os)
		match capsule["nom"]:
			"bassin":
				inerte._bassin = os
				os.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
			"poitrine", "haut de la poitrine", "tête":
				inerte._haut_du_corps.append(os)
	inerte.active = false
	return inerte


## Lâche le corps, poussé dans le sens du coup mortel. Répond faux s'il y a
## déjà trop de corps qui tombent (la créature garde alors son animation).
func lacher(squelette: Skeleton3D, direction: Vector3, force: float) -> bool:
	if not permis or _lache or _en_cours >= NOMBRE_MAXIMUM:
		return false
	_lache = true
	_en_cours += 1
	_agrandir(squelette.global_basis.get_scale().x)
	squelette.add_child(self)
	taille = GardeLaTaille.new()
	for os: Node in get_children():
		if os is PhysicalBone3D:
			taille.os_physiques.append(squelette.find_bone(os.get("bone_name")))
	taille.os_physiques.sort()
	squelette.add_child(taille)
	influence = 0.0
	active = true
	physical_bones_start_simulation()
	var elan: Vector3 = direction.normalized() * ELAN_DU_COUP * clampf(force, 0.5, 2.0)
	for os: PhysicalBone3D in _haut_du_corps:
		os.apply_central_impulse(elan * os.mass)
	if _bassin != null:
		_bassin.apply_central_impulse(elan * 0.4 * _bassin.mass)
	create_tween().tween_property(self, "influence", 1.0, DUREE_DU_PASSAGE)
	return true


## Un corps physique ne suit pas l'agrandissement de la créature : c'est à nous
## de lui donner la bonne taille, sinon les jambes d'un colosse, plus longues
## que leurs capsules, s'enfoncent dans le sol.
func _agrandir(echelle: float) -> void:
	if is_equal_approx(echelle, 1.0):
		return
	for os: Node in get_children():
		for forme: Node in os.get_children():
			if forme is CollisionShape3D:
				var saucisse: CapsuleShape3D = forme.shape
				saucisse.height *= echelle
				saucisse.radius *= echelle
				forme.position *= echelle


## Où est le corps (le bassin), dans le monde.
func centre() -> Vector3:
	return _bassin.global_position if _bassin != null else global_position


func _exit_tree() -> void:
	if _lache:
		_lache = false
		_en_cours -= 1


## Un corps physique n'a pas de taille : posé sur un colosse agrandi 1,6 fois,
## il le ramenait à la taille 1, morceau par morceau (le corps rétrécissait en
## tombant, et la tête se détachait). Cette retouche passe juste après la
## physique : chaque os physique garde sa place et reprend sa taille, et les
## autres (épaules, mains, pieds...) suivent leur parent comme d'habitude.
class GardeLaTaille extends SkeletonModifier3D:
	## Les os qui ont un corps physique, les parents avant leurs enfants.
	var os_physiques: PackedInt32Array = []

	func _init() -> void:
		name = "GardeLaTaille"

	func _process_modification() -> void:
		var squelette: Skeleton3D = get_skeleton()
		if squelette == null:
			return
		var poses: Array[Transform3D] = []
		for os: int in os_physiques:
			poses.append(squelette.get_bone_global_pose(os))
		for i: int in os_physiques.size():
			squelette.set_bone_global_pose(os_physiques[i], Transform3D(poses[i].basis.orthonormalized(), poses[i].origin))
		_pencher_le_cou(squelette)

	# Le cou n'a pas de corps physique : il gardait le geste de l'animation, et
	# la tête s'en écartait. On le tourne vers la tête.
	func _pencher_le_cou(squelette: Skeleton3D) -> void:
		var tete: int = CorpsEnCapsules.trouver_os(squelette, "Head", "DEF-head")
		var cou: int = squelette.get_bone_parent(tete) if tete >= 0 else -1
		if cou < 0:
			return
		var pose_de_la_tete: Transform3D = squelette.get_bone_global_pose(tete)
		var pose_du_cou: Transform3D = squelette.get_bone_global_pose(cou)
		var maintenant: Vector3 = pose_du_cou.basis * squelette.get_bone_rest(tete).origin
		var voulu: Vector3 = pose_de_la_tete.origin - pose_du_cou.origin
		if maintenant.length() < 0.001 or voulu.length() < 0.001:
			return
		var tour := Quaternion(maintenant.normalized(), voulu.normalized())
		squelette.set_bone_global_pose(cou, Transform3D(Basis(tour) * pose_du_cou.basis, pose_du_cou.origin))
		squelette.set_bone_global_pose(tete, pose_de_la_tete)

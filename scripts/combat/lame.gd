extends RefCounted
class_name Lame
## Lame : la partie d'une arme qui touche vraiment.
##
## Avant, un coup posait une grande zone invisible devant le héros. Maintenant,
## c'est l'arme elle-même qui touche : si la lame ne passe pas dans une
## créature, la créature n'a rien.
##
## Une lame, c'est un trait dans l'espace : il part du `pied` (là où la lame
## sort du manche) et va jusqu'à la `pointe`. On lui donne une petite
## épaisseur (`rayon`), comme une saucisse très fine.
##
## Le problème d'une arme rapide : entre deux images du jeu, la lame peut
## sauter par-dessus une créature sans jamais être « dedans ». On regarde donc
## aussi tout le chemin parcouru depuis l'image d'avant (`balayer`).
##
## La forme de la lame est mesurée toute seule sur le modèle 3D de l'arme :
## on prend sa plus grande longueur, et on retire le manche.

## Entre deux images, on vérifie la lame tous les 20 cm de chemin au plus.
const PAS_DE_BALAYAGE: float = 0.2
const NOMBRE_MAX_D_ETAPES: int = 12
const NOMBRE_MAX_DE_CORPS: int = 16

## Le modèle 3D de l'arme (il bouge avec la main du héros).
var modele: Node3D = null
## Les deux bouts de la lame, mesurés depuis le modèle de l'arme.
var pied_local: Vector3 = Vector3.ZERO
var pointe_locale: Vector3 = Vector3.ZERO
var rayon: float = 0.08

# Où étaient les deux bouts à l'image d'avant (vide = pas encore de frappe).
var _ancien_pied: Vector3 = Vector3.ZERO
var _ancienne_pointe: Vector3 = Vector3.ZERO
var _a_une_ancienne_pose: bool = false


## Fabrique la lame d'un modèle d'arme. `part_du_manche` : la part de la
## longueur qui ne coupe pas (0.25 = le premier quart est le manche).
static func creer(modele_arme: Node3D, part_du_manche: float, rayon_lame: float) -> Lame:
	var lame: Lame = Lame.new()
	lame.modele = modele_arme
	lame.rayon = rayon_lame

	var boite: AABB = _mesurer(modele_arme)
	# L'arme est longue dans un sens : c'est celui de la lame.
	var axe: int = boite.get_longest_axis_index()
	var bas: Vector3 = boite.get_center()
	var haut: Vector3 = boite.get_center()
	bas[axe] = boite.position[axe]
	haut[axe] = boite.end[axe]
	lame.pied_local = bas.lerp(haut, part_du_manche)
	lame.pointe_locale = haut
	return lame


## À appeler quand la frappe s'arrête : la prochaine repartira de zéro.
func oublier_la_pose() -> void:
	_a_une_ancienne_pose = false


## Où est la pointe de la lame en ce moment, dans le monde.
func pointe() -> Vector3:
	return modele.global_transform * pointe_locale


## Rend tous les corps que la lame a traversés depuis l'image d'avant.
## À appeler à chaque image de physique pendant la frappe.
func balayer(monde: World3D, masque: int) -> Array[Node3D]:
	var pied: Vector3 = modele.global_transform * pied_local
	var bout: Vector3 = modele.global_transform * pointe_locale
	if not _a_une_ancienne_pose:
		_ancien_pied = pied
		_ancienne_pointe = bout
		_a_une_ancienne_pose = true

	# Plus la lame a bougé, plus on vérifie de positions entre les deux images.
	var chemin: float = maxf(_ancien_pied.distance_to(pied), _ancienne_pointe.distance_to(bout))
	var etapes: int = clampi(ceili(chemin / PAS_DE_BALAYAGE), 1, NOMBRE_MAX_D_ETAPES)

	var touches: Array[Node3D] = []
	for etape: int in range(1, etapes + 1):
		var part: float = float(etape) / etapes
		var corps_touches: Array[Node3D] = _chercher(monde, masque,
				_ancien_pied.lerp(pied, part), _ancienne_pointe.lerp(bout, part))
		for corps: Node3D in corps_touches:
			if not touches.has(corps):
				touches.append(corps)

	_ancien_pied = pied
	_ancienne_pointe = bout
	return touches


# Pose une capsule fine entre les deux bouts et demande qui la touche.
func _chercher(monde: World3D, masque: int, pied: Vector3, bout: Vector3) -> Array[Node3D]:
	var longueur: float = pied.distance_to(bout)
	var forme: CapsuleShape3D = CapsuleShape3D.new()
	forme.radius = rayon
	forme.height = longueur + rayon * 2.0

	# Une capsule est debout (axe Y) : on la couche le long de la lame.
	var sens: Vector3 = Vector3.UP if longueur < 0.001 else (bout - pied) / longueur
	var base: Basis = Basis(Quaternion(Vector3.UP, sens))
	var question: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	question.shape = forme
	question.transform = Transform3D(base, (pied + bout) * 0.5)
	question.collision_mask = masque

	var corps_trouves: Array[Node3D] = []
	for reponse: Dictionary in monde.direct_space_state.intersect_shape(question, NOMBRE_MAX_DE_CORPS):
		var corps: Node3D = reponse["collider"] as Node3D
		if corps != null and not corps_trouves.has(corps):
			corps_trouves.append(corps)
	return corps_trouves


# La boîte qui entoure tout le modèle de l'arme, mesurée depuis ce modèle.
static func _mesurer(modele_arme: Node3D) -> AABB:
	var boite: AABB = AABB()
	var est_premiere: bool = true
	for maillage: MeshInstance3D in modele_arme.find_children("*", "MeshInstance3D", true, false):
		var vers_modele: Transform3D = Transform3D.IDENTITY
		var parent: Node = maillage
		while parent != modele_arme:
			vers_modele = (parent as Node3D).transform * vers_modele
			parent = parent.get_parent()
		var morceau: AABB = vers_modele * maillage.get_aabb()
		boite = morceau if est_premiere else boite.merge(morceau)
		est_premiere = false
	return boite

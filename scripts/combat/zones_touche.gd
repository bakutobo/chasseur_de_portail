extends RefCounted
class_name ZonesTouche
## ZonesTouche : « qui se trouve dans cette zone, là, maintenant ? »
##
## Un coup ne touche pas « un ennemi » : il touche une ZONE, et tous ceux qui
## sont dedans prennent le coup. Ce script sait dessiner trois zones, vues de
## dessus :
##
##     cercle : tout autour d'un point          (onde de choc)
##     cone   : une part de tarte devant soi    (poings, dague, katana)
##     ligne  : un couloir étroit devant soi    (lance, Pas de l'ombre)
##
## Chaque fonction pose la zone dans le monde pendant un instant et rend la
## liste des corps qui la touchent. C'est le moteur physique qui fait le
## calcul : une grosse créature est donc touchée de plus loin qu'une petite,
## sans une ligne de code en plus.
##
## Le « masque » dit quelles couches on regarde (voir ARCHITECTURE.md,
## section 7). Un coup du héros regarde seulement `MASQUE_ENNEMIS`.
##
## À appeler depuis `_physics_process`, là où Godot autorise ces questions.

## Les couches de collision, en « valeur » (couche 2 = 2, couche 3 = 4).
const MASQUE_HEROS: int = 2
const MASQUE_ENNEMIS: int = 4

## Les zones sont des formes hautes : on touche aussi un ennemi qui saute.
const HAUTEUR_ZONE: float = 4.0
const HAUTEUR_CENTRE: float = 1.0
## Une ligne commence un peu derrière le héros, pour ne pas rater un ennemi collé.
const RECUL_LIGNE: float = 0.4
const NOMBRE_MAX_DE_CORPS: int = 32


## Tous les corps à moins de `rayon` du `centre`.
static func cercle(monde: World3D, centre: Vector3, rayon: float, masque: int) -> Array[Node3D]:
	var forme: CylinderShape3D = CylinderShape3D.new()
	forme.radius = rayon
	forme.height = HAUTEUR_ZONE
	var position_zone: Transform3D = Transform3D(Basis.IDENTITY, centre + Vector3.UP * HAUTEUR_CENTRE)
	return _chercher(monde, forme, position_zone, masque)


## Tous les corps dans une part de tarte qui part de `origine` vers `avant`.
## `ouverture` règle la largeur : 1 = droit devant seulement, 0 = tout le
## demi-cercle de devant, -1 = le cercle entier.
static func cone(monde: World3D, origine: Vector3, avant: Vector3, portee: float,
		ouverture: float, masque: int) -> Array[Node3D]:
	var touches: Array[Node3D] = []
	for corps: Node3D in cercle(monde, origine, portee, masque):
		var vers_corps: Vector3 = corps.global_position - origine
		vers_corps.y = 0.0
		# Le produit scalaire (dot) compare deux flèches : 1 si elles pointent
		# dans le même sens, 0 si elles sont à angle droit, -1 si opposées.
		if vers_corps.is_zero_approx() or vers_corps.normalized().dot(avant) > ouverture:
			touches.append(corps)
	return touches


## Tous les corps dans un couloir qui part de `origine` vers `avant`.
static func ligne(monde: World3D, origine: Vector3, avant: Vector3, longueur: float,
		demi_largeur: float, masque: int) -> Array[Node3D]:
	var forme: BoxShape3D = BoxShape3D.new()
	forme.size = Vector3(demi_largeur * 2.0, HAUTEUR_ZONE, longueur + RECUL_LIGNE)
	var milieu: Vector3 = origine + avant * (longueur - RECUL_LIGNE) * 0.5 + Vector3.UP * HAUTEUR_CENTRE
	var position_zone: Transform3D = Transform3D(Basis.looking_at(avant, Vector3.UP), milieu)
	return _chercher(monde, forme, position_zone, masque)


## Le corps le plus proche de `centre` à moins de `rayon`, ou null.
static func plus_proche(monde: World3D, centre: Vector3, rayon: float, masque: int) -> Node3D:
	var meilleur: Node3D = null
	var meilleure_distance: float = INF
	for corps: Node3D in cercle(monde, centre, rayon, masque):
		var distance: float = corps.global_position.distance_squared_to(centre)
		if distance < meilleure_distance:
			meilleur = corps
			meilleure_distance = distance
	return meilleur


static func _chercher(monde: World3D, forme: Shape3D, position_zone: Transform3D,
		masque: int) -> Array[Node3D]:
	var question: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	question.shape = forme
	question.transform = position_zone
	question.collision_mask = masque

	var corps_trouves: Array[Node3D] = []
	for reponse: Dictionary in monde.direct_space_state.intersect_shape(question, NOMBRE_MAX_DE_CORPS):
		var corps: Node3D = reponse["collider"] as Node3D
		# Un corps fait de plusieurs formes répond plusieurs fois : on le garde une fois.
		if corps != null and not corps_trouves.has(corps):
			corps_trouves.append(corps)
	return corps_trouves

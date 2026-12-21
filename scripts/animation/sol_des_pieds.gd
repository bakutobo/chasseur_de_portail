extends RefCounted
class_name SolDesPieds
## SolDesPieds : le « vrai » sol, celui qu'on voit, pour poser les pieds.
##
## Les zones ont des collisions simples : sous chaque escalier, une rampe
## lisse et invisible (c'est elle que le héros monte, sans trébucher). Mais
## les pieds doivent se poser sur les MARCHES qu'on voit. À chaque nouvelle
## zone, on fabrique donc une copie solide du dessin du décor, sur une couche
## à part (`COUCHE`) : seuls les rayons des pieds (`PiedsAuSol`) la voient.
## Personne ne s'y cogne.
##
## Le décor d'une zone est le nœud `Decor` (la ville) ou `Navigation/Decor`
## (le château). On ne prend pas le lointain (montagnes, forêt) ni l'eau.

## La couche 11 : seulement pour les pieds.
const COUCHE: int = 1 << 10
## La couche 13 : seulement pour la caméra. Les murs invisibles des maisons
## (`Collisions-colonly`) s'arrêtent à 6 m de haut et ne suivent pas les
## étages qui débordent sur la rue : la caméra, placée haut, entrait dans les
## étages, et de l'intérieur on ne voit pas les murs (ils ne sont peints que
## dehors). On lui donne donc la vraie forme des bâtiments.
const COUCHE_CAMERA: int = 1 << 12
## Pour la caméra : seulement les gros morceaux (pas les lanternes, les pots,
## les pavés), sinon elle sauterait à chaque petit objet.
const NOMS_DES_PETITS: Array[String] = ["Details", "Paves", "Sol"]
const NOMS_IGNORES: Array[String] = ["Lointain", "Eau", "Tissu"]

static var _ecoute: bool = false
# La forme déjà calculée de chaque maillage du décor. Calculer les formes de
# toute la ville prenait près d'une seconde, à CHAQUE retour en ville : on ne
# le fait qu'une fois par partie. (Garder le maillage ici le garde aussi en
# mémoire : au retour, Godot redonne le même, et sa forme est déjà prête.)
static var _formes: Dictionary = {}


## Prépare le sol des pieds à chaque changement de zone (à appeler une fois).
static func ecouter() -> void:
	if _ecoute:
		return
	_ecoute = true
	Evenements.zone_changee.connect(preparer)


## Fabrique le sol des pieds d'une zone (si ce n'est pas déjà fait).
static func preparer(zone: Node) -> void:
	if zone == null or zone.get_node_or_null(^"SolDesPieds") != null:
		return
	var decor: Node = zone.get_node_or_null(^"Navigation/Decor")
	if decor == null:
		decor = zone.get_node_or_null(^"Decor")
	if decor == null:
		return
	var sol: StaticBody3D = StaticBody3D.new()
	sol.name = "SolDesPieds"
	sol.collision_layer = COUCHE
	sol.collision_mask = 0
	var murs: StaticBody3D = StaticBody3D.new()
	murs.name = "MursDeLaCamera"
	murs.collision_layer = COUCHE_CAMERA
	murs.collision_mask = 0
	for maillage: MeshInstance3D in decor.find_children("*", "MeshInstance3D", true, false):
		if maillage.mesh == null or NOMS_IGNORES.any(func(nom: String) -> bool: return String(maillage.name).contains(nom)):
			continue
		var place: Transform3D = (zone as Node3D).global_transform.affine_inverse() * maillage.global_transform \
				if zone is Node3D else maillage.global_transform
		var forme: CollisionShape3D = CollisionShape3D.new()
		forme.shape = _forme_de(maillage.mesh)
		forme.transform = place
		sol.add_child(forme)
		if not NOMS_DES_PETITS.any(func(nom: String) -> bool: return String(maillage.name).begins_with(nom)):
			var mur: CollisionShape3D = CollisionShape3D.new()
			mur.shape = forme.shape
			mur.transform = place
			murs.add_child(mur)
	zone.add_child(sol)
	zone.add_child(murs)


static func _forme_de(maillage: Mesh) -> Shape3D:
	if not _formes.has(maillage):
		_formes[maillage] = maillage.create_trimesh_shape()
	return _formes[maillage]

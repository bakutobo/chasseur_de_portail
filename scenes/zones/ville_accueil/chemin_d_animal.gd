extends RefCounted
class_name CheminDAnimal
## CheminDAnimal : le chemin d'une poule ou d'un pigeon qui marche.
##
## Il se sert de la carte des habitants (voir `CirculationVille`) : on lui
## demande un chemin une fois, quand l'animal choisit un but, puis l'animal
## va d'un point à l'autre. Il contourne ainsi les murs et les objets, et
## cela ne coûte presque rien.

## Un point est atteint à cette distance (mètres).
const DISTANCE_ATTEINTE: float = 0.05

var _points: PackedVector3Array = PackedVector3Array()


## Vrai quand la carte est calculée (avant, les animaux restent sur place).
static func carte_prete() -> bool:
	return CirculationVille.carte_prete


## L'endroit libre le plus proche de `voulu` (à la même hauteur que lui).
static func point_libre(animal: Node3D, voulu: Vector3) -> Vector3:
	var libre: Vector3 = NavigationServer3D.map_get_closest_point(animal.get_world_3d().navigation_map, voulu)
	return Vector3(libre.x, voulu.y, libre.z)


## Cherche le chemin de `animal`, qui est en `depart`, jusqu'à `but`.
func tracer(animal: Node3D, depart: Vector3, but: Vector3) -> void:
	_points = NavigationServer3D.map_get_path(animal.get_world_3d().navigation_map, depart, but, true)
	# Le premier point est là où il se trouve déjà.
	if not _points.is_empty():
		_points.remove_at(0)


## Ce qu'il reste à faire pour aller au prochain point, à plat ;
## zéro quand l'animal est arrivé.
func ecart(ici: Vector3) -> Vector3:
	while not _points.is_empty():
		var reste: Vector3 = _points[0] - ici
		reste.y = 0.0
		if reste.length() > DISTANCE_ATTEINTE:
			return reste
		_points.remove_at(0)
	return Vector3.ZERO


## La fin du chemin (`ici` s'il n'y en a pas).
func arrivee(ici: Vector3) -> Vector3:
	return ici if _points.is_empty() else _points[-1]

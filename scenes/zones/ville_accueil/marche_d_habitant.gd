extends RefCounted
class_name MarcheDHabitant
## MarcheDHabitant : le corps et les pieds d'un habitant (`habitant.gd`).
##
## LE CORPS. Une capsule solide (un `AnimatableBody3D` : un corps qu'on
## déplace nous-mêmes, mais qui pousse et arrête les autres). Le héros ne
## passe plus à travers les habitants. Elle est un peu plus fine que
## l'habitant : le héros glisse le long sans rester accroché.
##
## LES PIEDS (seulement pour un habitant qui se promène). Avant, l'habitant
## était posé à chaque image sur sa courbe (`Path3D`), sans rien regarder.
## Maintenant, la courbe donne seulement un « point de mire » qui avance
## devant lui. Pour l'atteindre, il demande son chemin à la carte de la
## ville (`CirculationVille`) avec un `NavigationAgent3D` :
##   - la carte contourne les objets du décor (pots de fleurs, étals...) ;
##   - « l'évitement » lui fait ralentir ou s'écarter devant un autre
##     habitant, le héros ou un cheval.
## Un habitant qui reste sur place (marchand, commère, forgeron) porte
## seulement un obstacle d'évitement : les promeneurs le contournent.

const RAYON_DU_CORPS: float = 0.26
const HAUTEUR_DU_CORPS: float = 1.7
## Pour l'évitement : sa place (un peu plus que son corps), jusqu'où il
## regarde les autres, et combien de temps à l'avance il prévoit (secondes).
const RAYON_D_EVITEMENT: float = 0.38
const DISTANCE_DES_VOISINS: float = 5.0
const PREVOIT_LES_AUTRES: float = 1.2
const PREVOIT_LES_OBSTACLES: float = 0.4
## On redemande le chemin au plus toutes les 0,25 s.
const DELAI_CHEMIN: float = 0.25

var _habitant: Node3D = null
var _agent: NavigationAgent3D = null
var _vitesse_sure: Vector3 = Vector3.ZERO
# La vitesse vraiment prise, lissée : l'évitement donne une nouvelle vitesse
# à chaque image de physique, un peu différente à chaque fois ; suivie telle
# quelle, l'habitant tremblait en marchant. On la suit donc en douceur.
var _vitesse_lissee: Vector3 = Vector3.ZERO
## Plus grand = l'habitant suit plus vite les changements de l'évitement.
const LISSAGE: float = 5.0
var _avant_chemin: float = 0.0


## Donne un corps à l'habitant, et des pieds s'il se promène.
static func installer(habitant: Node3D, se_promene: bool) -> MarcheDHabitant:
	var marche: MarcheDHabitant = MarcheDHabitant.new()
	marche._habitant = habitant
	var corps: AnimatableBody3D = AnimatableBody3D.new()
	corps.name = "CorpsSolide"
	corps.sync_to_physics = false
	var forme: CollisionShape3D = CollisionShape3D.new()
	var capsule: CapsuleShape3D = CapsuleShape3D.new()
	capsule.radius = RAYON_DU_CORPS
	capsule.height = HAUTEUR_DU_CORPS
	forme.shape = capsule
	forme.position.y = HAUTEUR_DU_CORPS * 0.5
	corps.add_child(forme)
	habitant.add_child(corps)
	if se_promene:
		marche._agent = NavigationAgent3D.new()
		marche._agent.radius = RAYON_D_EVITEMENT
		marche._agent.height = HAUTEUR_DU_CORPS
		marche._agent.avoidance_enabled = true
		marche._agent.neighbor_distance = DISTANCE_DES_VOISINS
		marche._agent.time_horizon_agents = PREVOIT_LES_AUTRES
		marche._agent.time_horizon_obstacles = PREVOIT_LES_OBSTACLES
		marche._agent.path_desired_distance = 0.4
		marche._agent.target_desired_distance = 0.3
		marche._agent.velocity_computed.connect(marche._quand_la_vitesse_est_sure)
		habitant.add_child(marche._agent)
	else:
		var obstacle: NavigationObstacle3D = NavigationObstacle3D.new()
		obstacle.radius = RAYON_D_EVITEMENT
		obstacle.avoidance_enabled = true
		habitant.add_child(obstacle)
	return marche


## La distance (à plat) entre l'habitant et `point`.
func distance_a(point: Vector3) -> float:
	return Vector2(point.x - _habitant.global_position.x, point.z - _habitant.global_position.z).length()


## Fait avancer l'habitant vers `point`, à `vitesse` au plus. Répond la
## vitesse vraiment prise (elle baisse quand il doit laisser passer quelqu'un).
func avancer_vers(point: Vector3, vitesse: float, delta: float) -> Vector3:
	if not _carte_prete():
		# La carte se calcule encore (les premières images) : tout droit.
		var tout_droit: Vector3 = point - _habitant.global_position
		tout_droit.y = 0.0
		var pas: Vector3 = tout_droit.limit_length(vitesse * delta)
		_habitant.global_position += pas
		return pas / maxf(delta, 0.0001)
	_avant_chemin -= delta
	if _avant_chemin <= 0.0:
		_avant_chemin = DELAI_CHEMIN
		_agent.target_position = point
	var fleche: Vector3 = _prochain_point() - _habitant.global_position
	fleche.y = 0.0
	var voulue: Vector3 = Vector3.ZERO
	if fleche.length() > 0.05:
		voulue = fleche.normalized() * minf(vitesse, fleche.length() / maxf(delta, 0.0001))
	# L'évitement corrige cette vitesse ; la réponse arrive par `velocity_computed`.
	_agent.max_speed = vitesse
	_agent.velocity = voulue
	_vitesse_lissee = _vitesse_lissee.lerp(_vitesse_sure, 1.0 - exp(-LISSAGE * delta))
	var pas: Vector3 = _vitesse_lissee * delta
	pas.y = 0.0
	var position: Vector3 = _habitant.global_position + pas
	# La hauteur est celle de son chemin (la carte de Godot flotte un peu
	# au-dessus du sol : on ne lui prend que la direction).
	position.y = point.y
	var reelle: Vector3 = pas / maxf(delta, 0.0001)
	_habitant.global_position = position
	return reelle


# Le prochain point du chemin trouvé par la carte, à plus de 20 cm de lui.
# On compare à plat : la carte de Godot est un peu au-dessus du sol, et vue
# en 3D l'habitant ne serait jamais « arrivé » au point où il se tient.
func _prochain_point() -> Vector3:
	_agent.get_next_path_position()  # Fait avancer l'agent sur son chemin.
	var chemin: PackedVector3Array = _agent.get_current_navigation_path()
	var ici: Vector2 = Vector2(_habitant.global_position.x, _habitant.global_position.z)
	for numero: int in range(_agent.get_current_navigation_path_index(), chemin.size()):
		if Vector2(chemin[numero].x, chemin[numero].z).distance_to(ici) > 0.2:
			return chemin[numero]
	return _habitant.global_position if chemin.is_empty() else chemin[chemin.size() - 1]


## Il s'arrête (les autres le savent, pour l'évitement).
func s_arreter() -> void:
	if _agent != null and _carte_prete():
		_agent.velocity = Vector3.ZERO
	_vitesse_sure = Vector3.ZERO
	_vitesse_lissee = Vector3.ZERO


func _carte_prete() -> bool:
	return _agent != null and CirculationVille.carte_prete


func _quand_la_vitesse_est_sure(vitesse: Vector3) -> void:
	_vitesse_sure = vitesse

extends NavigationRegion3D
class_name CirculationVille
## CirculationVille : ce qui permet aux habitants de marcher sans traverser
## le décor, ni les autres, ni le héros.
##
## Trois choses :
##   1. LE DÉCOR SOLIDE. Le décor de Blender n'a des collisions que pour les
##      murs, les tonneaux et les caisses. Les autres objets (pots de fleurs,
##      clôture de l'écurie, piliers de l'arche, étals...) reçoivent une boîte
##      invisible : elles sont dans `decor_solide.tscn`, fabriquée par l'outil
##      `scenes/outils/controle_decor/` (option `--generer`). Si le décor
##      change, on relance l'outil : il refait les boîtes.
##   2. LA CARTE DE NAVIGATION. Au chargement, Godot calcule la carte des
##      endroits où l'on peut marcher (le « navmesh »), à partir de tout ce
##      qui est solide : le sol, les murs, les boîtes. Un habitant (avec son
##      `NavigationAgent3D`) y cherche son chemin et contourne les obstacles.
##   3. L'ÉVITEMENT. Les habitants qui marchent se voient entre eux et
##      s'écartent pour se croiser. Le héros et les chevaux portent un
##      « obstacle d'évitement » (`NavigationObstacle3D`) : les habitants les
##      contournent aussi.
##
## Les nœuds solides dont on tire la carte sont rangés dans le groupe
## `GROUPE_DE_LA_CARTE`.

const DECOR_SOLIDE: PackedScene = preload("res://scenes/zones/ville_accueil/decor_solide.tscn")
const GROUPE_DE_LA_CARTE: StringName = &"carte_de_la_ville"
## La largeur d'un habitant (sa moitié) et ce qu'il peut enjamber, en multiples
## de 25 cm : la taille des cases de la carte de Godot.
const RAYON_D_UN_HABITANT: float = 0.25
const MARCHE_MAX: float = 0.25
## Le héros et les chevaux, vus par les habitants (rayon en mètres).
const RAYON_DU_HEROS: float = 0.55
const RAYON_D_UN_CHEVAL: float = 1.3

## Le décor de la zone, et son sol (on les ajoute à la carte).
@export var decor: Node3D
@export var sol: StaticBody3D

## Vrai quand la carte est calculée (avant, les habitants marchent tout droit).
static var carte_prete: bool = false

var _heros: CharacterBody3D = null
var _obstacle_du_heros: NavigationObstacle3D = null


func _ready() -> void:
	var solide: Node3D = DECOR_SOLIDE.instantiate()
	add_child(solide)
	for source: Node in [decor, sol, solide]:
		if source != null:
			source.add_to_group(GROUPE_DE_LA_CARTE)
	carte_prete = false
	navigation_mesh = _reglages_de_la_carte()
	bake_finished.connect(_quand_la_carte_est_calculee)
	# Calculée en arrière-plan : le jeu ne se fige pas au chargement.
	bake_navigation_mesh(true)
	_obstacle_du_heros = _obstacle(RAYON_DU_HEROS)
	add_child(_obstacle_du_heros)
	# Les chevaux sont posés par `VieDeLaVille` : on attend qu'ils soient là.
	_entourer_les_chevaux.call_deferred()


func _physics_process(_delta: float) -> void:
	# L'obstacle du héros le suit, avec sa vitesse (les habitants anticipent).
	if _heros == null or not is_instance_valid(_heros):
		_heros = get_tree().get_first_node_in_group(&"heros") as CharacterBody3D
		if _heros == null:
			return
	_obstacle_du_heros.global_position = _heros.global_position
	_obstacle_du_heros.velocity = _heros.velocity


# Godot range la nouvelle carte à l'image de physique suivante : avant, elle
# est encore vide. On attend donc deux images avant de s'en servir.
func _quand_la_carte_est_calculee() -> void:
	for i: int in 2:
		if not is_inside_tree():
			return   # le héros est déjà reparti vers une autre ville
		await get_tree().physics_frame
	carte_prete = true


func _reglages_de_la_carte() -> NavigationMesh:
	var carte: NavigationMesh = NavigationMesh.new()
	carte.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	carte.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_GROUPS_WITH_CHILDREN
	carte.geometry_source_group_name = GROUPE_DE_LA_CARTE
	carte.agent_radius = RAYON_D_UN_HABITANT
	carte.agent_max_climb = MARCHE_MAX
	carte.agent_height = 1.75
	return carte


func _entourer_les_chevaux() -> void:
	await get_tree().process_frame
	for cheval: Node in get_tree().root.find_children("*", "Node3D", true, false):
		var script: Script = cheval.get_script() as Script
		if script != null and script.get_global_name() == &"Cheval":
			cheval.add_child(_obstacle(RAYON_D_UN_CHEVAL))


func _obstacle(rayon: float) -> NavigationObstacle3D:
	var obstacle: NavigationObstacle3D = NavigationObstacle3D.new()
	obstacle.radius = rayon
	obstacle.avoidance_enabled = true
	return obstacle

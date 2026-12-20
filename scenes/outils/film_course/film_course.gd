extends Node3D
## FilmCourse : un petit plateau de tournage pour regarder courir un ennemi.
##
## Un leurre (une colonne jaune, rangée dans le groupe « heros » pour que les
## ennemis le prennent pour le héros) attend, puis s'enfuit en faisant une
## grande courbe, puis s'arrête. L'ennemi le poursuit : on voit son départ,
## sa course, ses virages et son arrêt. La caméra le suit de côté.
##
## Pour filmer, dans un terminal, depuis le dossier du jeu :
##     godot --path . --write-movie captures/film.avi --fixed-fps 30 res://scenes/outils/film_course/film_course.tscn -- --sujet=rodeur
## `--sujet=` : le dossier de l'ennemi dans `scenes/ennemis/` (chevalier_neant par défaut).
## `--distance=` : la distance de la caméra (11 par défaut ; 6 pour une petite créature).
## La scène s'arrête toute seule à la fin du film.

## Le déroulé du leurre : attendre, s'enfuir, s'arrêter (en secondes).
const ATTENTE: float = 1.5
const FUITE: float = 6.0
const ARRET: float = 3.0
const VITESSE_DU_LEURRE: float = 6.0
## La courbe de la fuite : il tourne de ce nombre de radians par seconde.
const VIRAGE_DU_LEURRE: float = 0.45
var distance_camera: float = 11.0
const HAUTEUR_CAMERA: float = 3.5
const SEMENCE_DU_HASARD: int = 2026

var _ennemi: Node3D = null
var _leurre: Node3D = null
var _camera: Camera3D = null
var _temps: float = 0.0
var _cap: float = 0.0


func _ready() -> void:
	# Le hasard (le choix des attaques) est le même à chaque tournage : on peut
	# comparer deux versions du jeu sur le même film.
	seed(SEMENCE_DU_HASARD)
	var sujet: String = "chevalier_neant"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--sujet="):
			sujet = argument.trim_prefix("--sujet=")
		if argument.begins_with("--distance="):
			distance_camera = float(argument.trim_prefix("--distance="))
	_construire_le_plateau()

	_leurre = MeshInstance3D.new()
	var colonne: CylinderMesh = CylinderMesh.new()
	colonne.top_radius = 0.25
	colonne.bottom_radius = 0.25
	colonne.height = 1.8
	var jaune: StandardMaterial3D = StandardMaterial3D.new()
	jaune.albedo_color = Color(1.0, 0.8, 0.1)
	colonne.material = jaune
	(_leurre as MeshInstance3D).mesh = colonne
	_leurre.add_to_group(&"heros")
	add_child(_leurre)
	_leurre.position = Vector3(0.0, 0.9, -14.0)

	_ennemi = (load("res://scenes/ennemis/%s/%s.tscn" % [sujet, sujet]) as PackedScene).instantiate()
	add_child(_ennemi)
	_ennemi.global_position = Vector3.ZERO
	if _ennemi.has_method("commencer_le_combat"):
		_ennemi.commencer_le_combat()  # Un boss : il commence à poursuivre.

	_camera = Camera3D.new()
	add_child(_camera)
	_camera.current = true
	_camera.fov = 55.0


func _physics_process(delta: float) -> void:
	_temps += delta
	if _temps > ATTENTE and _temps < ATTENTE + FUITE:
		_cap += VIRAGE_DU_LEURRE * delta
		_leurre.position += Vector3(sin(_cap), 0.0, -cos(_cap)) * VITESSE_DU_LEURRE * delta
	if _temps > ATTENTE + FUITE + ARRET:
		get_tree().quit()


func _process(_delta: float) -> void:
	# La caméra suit l'ennemi de côté, en regardant entre lui et le leurre.
	var centre: Vector3 = _ennemi.global_position.lerp(_leurre.global_position, 0.3)
	var voulu: Vector3 = centre + Vector3(distance_camera, HAUTEUR_CAMERA * distance_camera / 11.0, distance_camera * 0.4)
	_camera.global_position = _camera.global_position.lerp(voulu, 0.08) if _temps > 0.1 else voulu
	_camera.look_at(centre + Vector3.UP * 1.2)


func _construire_le_plateau() -> void:
	var sol: StaticBody3D = StaticBody3D.new()
	var forme: CollisionShape3D = CollisionShape3D.new()
	var boite: BoxShape3D = BoxShape3D.new()
	boite.size = Vector3(200.0, 1.0, 200.0)
	forme.shape = boite
	forme.position.y = -0.5
	sol.add_child(forme)
	var dessin: MeshInstance3D = MeshInstance3D.new()
	var plan: PlaneMesh = PlaneMesh.new()
	plan.size = Vector2(200.0, 200.0)
	var damier: StandardMaterial3D = StandardMaterial3D.new()
	damier.albedo_texture = _damier()
	damier.uv1_scale = Vector3(100.0, 100.0, 1.0)
	damier.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	plan.material = damier
	dessin.mesh = plan
	sol.add_child(dessin)
	add_child(sol)

	var soleil: DirectionalLight3D = DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-55.0, 35.0, 0.0)
	soleil.shadow_enabled = true
	add_child(soleil)
	var monde: WorldEnvironment = WorldEnvironment.new()
	monde.environment = Environment.new()
	monde.environment.background_mode = Environment.BG_COLOR
	monde.environment.background_color = Color(0.45, 0.55, 0.65)
	monde.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	monde.environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	add_child(monde)


# Un damier de 2 × 2 mètres : on voit si les pieds glissent sur le sol.
func _damier() -> ImageTexture:
	var image: Image = Image.create(2, 2, false, Image.FORMAT_RGB8)
	image.set_pixel(0, 0, Color(0.35, 0.36, 0.38))
	image.set_pixel(1, 1, Color(0.35, 0.36, 0.38))
	image.set_pixel(1, 0, Color(0.55, 0.56, 0.58))
	image.set_pixel(0, 1, Color(0.55, 0.56, 0.58))
	return ImageTexture.create_from_image(image)

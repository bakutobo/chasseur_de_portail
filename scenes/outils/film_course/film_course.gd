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
## `--cape` : mesure aussi si la cape entre dans les jambes (chevalier du néant).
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
# La mesure de la cape : les os de la cape, les capsules des jambes, et ce
# qu'on a trouvé (la plus grande profondeur, le nombre d'images où la cape
# entre de plus de 2 cm).
var _squelette: Skeleton3D
var _os_de_cape: PackedInt32Array = PackedInt32Array()
var _jambes: Array[Dictionary] = []
var _images: int = 0
var _images_dedans: int = 0
var _pire: float = 0.0
var _qui: Dictionary = {}
const NOMS_DES_JAMBES: Array[String] = ["bassin", "cuisse gauche", "cuisse droite", "tibia gauche", "tibia droit"]


func _ready() -> void:
	# Le hasard (le choix des attaques) est le même à chaque tournage : on peut
	# comparer deux versions du jeu sur le même film.
	seed(SEMENCE_DU_HASARD)
	var sujet: String = "chevalier_neant"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--sujet="):
			sujet = argument.trim_prefix("--sujet=")
		if argument == "--cape":
			_mesurer_la_cape.call_deferred()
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
		if _images > 0:
			print("[cape] %d images : la cape entre de plus de 2 cm dans les jambes sur %d (%.1f %%), au pire de %.1f cm" \
					% [_images, _images_dedans, 100.0 * _images_dedans / _images, _pire * 100.0], " ", _qui)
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


func _mesurer_la_cape() -> void:
	await get_tree().process_frame
	_squelette = _ennemi.find_children("*", "Skeleton3D", true, false)[0]
	for os: int in _squelette.get_bone_count():
		var nom: String = _squelette.get_bone_name(os)
		if nom.begins_with("Cape.") and not nom.ends_with(".1"):
			_os_de_cape.append(os)
	for capsule: Dictionary in CorpsEnCapsules.mesurer(_squelette).capsules:
		if capsule["nom"] in NOMS_DES_JAMBES:
			_jambes.append(capsule)
	_squelette.skeleton_updated.connect(_mesurer_une_image)


func _mesurer_une_image() -> void:
	if _temps < ATTENTE:
		return
	var pire: float = 0.0
	for capsule: Dictionary in _jambes:
		var pose: Transform3D = _squelette.get_bone_global_pose(capsule["os"])
		var bas: Vector3 = pose * (capsule["bas"] as Vector3)
		var haut: Vector3 = pose * (capsule["haut"] as Vector3)
		for os: int in _os_de_cape:
			var point: Vector3 = _squelette.get_bone_global_pose(os).origin
			var proche: Vector3 = Geometry3D.get_closest_point_to_segment(point, bas, haut)
			var profondeur: float = capsule["rayon"] - point.distance_to(proche)
			if profondeur > 0.02:
				_qui[capsule["nom"] + " / " + _squelette.get_bone_name(os)] = _qui.get(capsule["nom"] + " / " + _squelette.get_bone_name(os), 0) + 1
			pire = maxf(pire, profondeur)
	_images += 1
	if pire > 0.02:
		_images_dedans += 1
	_pire = maxf(_pire, pire)

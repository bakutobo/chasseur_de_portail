extends Node
## ImagesBrumefer : prend les images de Brumefer et mesure ses images par seconde.
##
## LANCER, en fenêtre et sans son, depuis le dossier du jeu :
##     godot --audio-driver Dummy --path . res://scenes/outils/images_brumefer/images_brumefer.tscn
## Options, après `--` :
##   --rallumee           la ville quand la forge brûle ;
##   --vues=forge,mine    seulement ces images ;
##   --mesure             pas d'image : les FPS dans quatre vues de Brumefer, puis
##                        dans quatre vues de la ville d'accueil (1920 × 1080,
##                        sans synchronisation verticale).
## Les images vont dans `captures/brumefer_ville/`. Le héros est retiré : il
## prendrait la souris de celui qui travaille à côté.

const ESSAI: PackedScene = preload("res://scenes/outils/essai_brumefer/essai_brumefer.tscn")
const VILLE: String = "res://scenes/zones/ville_accueil/ville_accueil.tscn"
const DOSSIER: String = "res://captures/brumefer_ville/"
const DUREE_MESURE: float = 5.0

## Nom : [place de la caméra, point regardé].
const VUES: Dictionary = {
	"arrivee": [Vector3(0, 2.6, 55.5), Vector3(0, 7.5, 0)],
	"vue_haute": [Vector3(13, 27, 66), Vector3(-1.5, 3, 2)],
	"forge": [Vector3(4.5, 7.6, 1.5), Vector3(-14, 8.2, -11)],
	"forge_dedans": [Vector3(-9.5, 7.4, -5.0), Vector3(-19, 6.2, -10.5)],
	"mine": [Vector3(1.5, 12.3, -40.5), Vector3(0, 17.5, -66)],
	"mine_de_pres": [Vector3(3.0, 12.2, -56), Vector3(0, 13, -72)],
	"ruelle": [Vector3(-5.5, 2.0, 30.5), Vector3(-11.0, 2.6, 46.0)],
	"potions": [Vector3(2.5, 2.2, 38.5), Vector3(11.0, 2.2, 32.5)],
	"rue_basse": [Vector3(3.5, 2.0, 26.0), Vector3(-2.0, 5.0, 8.0)],
	"fort": [Vector3(8, 7.3, -13), Vector3(33, 7, -17.5)],
	"puits": [Vector3(1.5, 7.0, -17.5), Vector3(13, 7, -2)],
	"redescente": [Vector3(0, 12.6, -40.5), Vector3(0, 5, 0)],
	"entrepot": [Vector3(3.0, 12.2, -45.0), Vector3(-14, 14, -52)],
	"treuils": [Vector3(-3.0, 12.2, -45.0), Vector3(14, 14, -53)],
	"sol": [Vector3(1.0, 1.7, 42), Vector3(0.6, 0, 38.6)],
	"sol_neige": [Vector3(5.0, 1.7, 47), Vector3(7.0, 0, 44)],
	"forgeron": [Vector3(-10.6, 6.9, -10.8), Vector3(-15.5, 6.3, -9.2)],
	"habitante": [Vector3(2.2, 6.7, -6.8), Vector3(6.2, 6.2, -8.6)],
	"porte": [Vector3(0, 2.2, 42), Vector3(0, 5, 60)],
}
const VUES_MESUREES: Array[String] = ["arrivee", "forge", "mine", "vue_haute"]
const VUES_DE_LA_VILLE: Dictionary = {
	"arrivee": [Vector3(0, 2.6, 0), Vector3(0, 3, -30)],
	"derriere": [Vector3(0, 2.6, 0), Vector3(0, 3, 30)],
	"cote": [Vector3(0, 2.6, 0), Vector3(30, 3, 0)],
	"vue_haute": [Vector3(35, 40, 45), Vector3(0, 2, -5)],
}

var _camera: Camera3D = null
var _suffixe: String = ""


func _ready() -> void:
	var choisies: PackedStringArray = PackedStringArray(VUES.keys())
	var est_une_mesure: bool = false
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--vues="):
			choisies = argument.trim_prefix("--vues=").split(",")
		elif argument == "--mesure":
			est_une_mesure = true
		elif argument == "--rallumee":
			_suffixe = "_rallumee"
	var jeu: Node = ESSAI.instantiate()
	var vrai_heros: Node = jeu.get_node("Heros")
	jeu.remove_child(vrai_heros)
	vrai_heros.free()
	var debut: int = Time.get_ticks_msec()
	add_child(jeu)
	for _image: int in 3:
		await get_tree().process_frame
	print("[mesure] chargement de Brumefer : %d ms" % (Time.get_ticks_msec() - debut))
	(jeu.get_node("Interface") as CanvasLayer).visible = false
	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.far = 2500.0
	add_child(_camera)
	_camera.make_current()
	DisplayServer.window_set_size(Vector2i(1920, 1080))
	if est_une_mesure:
		await _mesurer()
	else:
		await _photographier(choisies)
	get_tree().quit()


func _photographier(choisies: PackedStringArray) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	await _attendre(2.5)
	for nom: String in choisies:
		_camera.look_at_from_position(VUES[nom][0], VUES[nom][1])
		await _attendre(1.2)
		await RenderingServer.frame_post_draw
		var chemin: String = DOSSIER + nom + _suffixe + ".png"
		get_viewport().get_texture().get_image().save_png(chemin)
		print("[images] ", ProjectSettings.globalize_path(chemin))


func _mesurer() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	await _attendre(5.0)
	for nom: String in VUES_MESUREES:
		await _mesurer_la_vue("brumefer" + _suffixe, nom, VUES[nom])
	var debut: int = Time.get_ticks_msec()
	Partie.changer_zone(VILLE)
	for _image: int in 3:
		await get_tree().process_frame
	print("[mesure] chargement de la ville d'accueil : %d ms" % (Time.get_ticks_msec() - debut))
	await _attendre(6.0)
	for nom: String in VUES_DE_LA_VILLE:
		await _mesurer_la_vue("ville_accueil", nom, VUES_DE_LA_VILLE[nom])


func _mesurer_la_vue(zone: String, nom: String, vue: Array) -> void:
	_camera.look_at_from_position(vue[0], vue[1])
	_camera.make_current()
	await _attendre(1.5)
	var debut: int = Time.get_ticks_usec()
	var avant: int = debut
	var images: int = 0
	var pire: float = 0.0
	var gpu: float = 0.0
	while Time.get_ticks_usec() - debut < DUREE_MESURE * 1e6:
		await get_tree().process_frame
		var maintenant: int = Time.get_ticks_usec()
		pire = maxf(pire, (maintenant - avant) / 1000.0)
		avant = maintenant
		images += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	print("[mesure] %s / %s : %.0f FPS, pire image %.1f ms, carte graphique %.2f ms, %d dessins, %d triangles" % [
			zone, nom, images * 1e6 / (avant - debut), pire, gpu / images,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])


func _attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes).timeout

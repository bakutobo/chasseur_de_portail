extends Node
## ImagesMine : prend les images du décor de la mine.
##
## LANCER, en fenêtre et sans son, depuis le dossier du jeu :
##     godot --audio-driver Dummy --path . res://scenes/outils/images_mine/images_mine.tscn
## Ajouter `-- --vues=puits,veine` pour ne faire que ces images-là.
## Elles vont dans `captures/brumefer_mine/`. Le héros est remplacé par une
## silhouette : le vrai prendrait la souris de celui qui travaille à côté.

const ESSAI: PackedScene = preload("res://scenes/outils/essai_brumefer/essai_brumefer.tscn")
const MINE: String = "res://scenes/zones/mine/mine.tscn"
const DOSSIER: String = "res://captures/brumefer_mine/"
const TAILLE: Vector2i = Vector2i(1920, 1080)

## Nom : [place de la caméra, point regardé, silhouette (les pieds)].
const VUES: Dictionary = {
	"entree": [Vector3(0.6, 2.6, 5.2), Vector3(-0.3, 2.2, -14), Vector3(0, 0, 0)],
	"entree_retour": [Vector3(-2.0, 2.8, -17.5), Vector3(0.8, 2.0, 4), Vector3(-1, 0, -9)],
	"puits": [Vector3(-9.5, 3.0, -31.2), Vector3(3, -9, -52), Vector3(-13.7, -0.9, -40)],
	"puits_passerelle": [Vector3(-13.9, 1.6, -37.0), Vector3(-13.2, -4.2, -60), Vector3(-13.7, -1.7, -44.5)],
	"puits_nord": [Vector3(-9.0, -2.0, -60.2), Vector3(12, -8.6, -59), Vector3(-3.5, -5.4, -59.7)],
	"puits_est": [Vector3(13.6, -6.2, -56.5), Vector3(13.6, -12.6, -32), Vector3(13.75, -9.9, -46)],
	"puits_pont": [Vector3(0.9, -9.4, -32.0), Vector3(-0.2, -14.4, -56), Vector3(0, -12.55, -41)],
	"galerie": [Vector3(0.5, -11.9, -65), Vector3(0, -14.9, -84), Vector3(0, -15.1, -73)],
	"galerie_coude": [Vector3(-3.2, -13.6, -88.8), Vector3(8, -15.2, -84.5), Vector3(1.5, -16, -86)],
	"galerie_coude2": [Vector3(21.2, -15.6, -83.2), Vector3(26.5, -17.4, -89), Vector3(24, -18, -86)],
	"galerie_fin": [Vector3(24.6, -15.9, -92), Vector3(24, -19.2, -112), Vector3(24, -19, -100)],
	"veine": [Vector3(23, -16.6, -111.5), Vector3(24, -20, -140), Vector3(24, -20, -119)],
	"veine_haut": [Vector3(41.5, -14, -112), Vector3(17, -20, -140), Vector3(30, -20, -118)],
	"veine_bas": [Vector3(30, -20.4, -146), Vector3(14, -18.5, -128), Vector3(24, -23, -138)],
	"veine_ouest": [Vector3(18.5, -20.6, -133), Vector3(4, -19, -146), Vector3(15.5, -23, -142)],
	"fonderie": [Vector3(24.8, -23.6, -168.4), Vector3(23.6, -23.6, -190), Vector3(24, -27, -176)],
	"fonderie_coin": [Vector3(36, -22.4, -169.5), Vector3(16, -24.8, -192), Vector3(27, -27, -181)],
	"fonderie_retour": [Vector3(19, -23.5, -192), Vector3(29, -24, -169), Vector3(24, -27, -182)],
}

var _camera: Camera3D = null


func _ready() -> void:
	var choisies: PackedStringArray = PackedStringArray(VUES.keys())
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--vues="):
			choisies = argument.trim_prefix("--vues=").split(",")
	var jeu: Node = ESSAI.instantiate()
	var vrai_heros: Node = jeu.get_node("Heros")
	jeu.remove_child(vrai_heros)
	vrai_heros.free()
	add_child(jeu)
	(jeu.get_node("Interface") as CanvasLayer).visible = false
	if Partie.zone_actuelle == null or Partie.zone_actuelle.name != &"Mine":
		Partie.changer_zone(MINE)
	_camera = Camera3D.new()
	_camera.fov = 70.0
	add_child(_camera)
	_camera.make_current()
	# Pleine taille, le temps des images.
	get_window().content_scale_size = TAILLE
	get_window().size = TAILLE
	var silhouette := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.32
	capsule.height = 1.8
	silhouette.mesh = capsule
	var gris := StandardMaterial3D.new()
	gris.albedo_color = Color(0.5, 0.47, 0.44)
	silhouette.material_override = gris
	add_child(silhouette)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	await _attendre(3.0)
	for nom: String in choisies:
		silhouette.global_position = VUES[nom][2] + Vector3.UP * 0.9
		_camera.look_at_from_position(VUES[nom][0], VUES[nom][1])
		await _attendre(1.3)
		await RenderingServer.frame_post_draw
		var chemin: String = DOSSIER + "decor_" + nom + ".png"
		get_viewport().get_texture().get_image().save_png(chemin)
		print("[images] ", ProjectSettings.globalize_path(chemin))
	get_tree().quit()


func _attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes).timeout

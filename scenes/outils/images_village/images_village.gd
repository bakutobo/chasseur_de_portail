extends Node
## ImagesVillage : prend les images du village de départ.
##
## LANCER, en fenêtre et sans son, depuis le dossier du jeu :
##     godot --audio-driver Dummy --path . res://scenes/outils/images_village/images_village.tscn
## Options, après `--` :
##   --tempete               pendant que le portail surgit (ciel noir, fenêtres allumées) ;
##   --vues=arrivee,moulin   seulement ces images ;
##   --vue=x,y,z,x,y,z       une vue libre (place de la caméra, point regardé) ;
##                           on peut en donner plusieurs.
## Les images vont dans `captures/village/`. Pour les images par seconde, voir
## l'outil de Brumefer (`images_brumefer`, option `--mesure`).

const VILLE: PackedScene = preload("res://scenes/zones/ville_accueil/ville_accueil.tscn")
const DOSSIER: String = "res://captures/village/"

## Nom : [place de la caméra, point regardé].
const VUES: Dictionary = {
	"arrivee": [Vector3(0, 2.3, 28.5), Vector3(0, 4.2, 0)],
	"vue_haute": [Vector3(24, 30, 52), Vector3(-1, 2, -6)],
	"place": [Vector3(1.5, 1.8, 4.5), Vector3(-7, 2.4, -9.5)],
	"marche": [Vector3(-3.5, 2.2, 21), Vector3(-9.5, 1.6, 11.5)],
	"auberge": [Vector3(1.5, 2.2, 13.5), Vector3(-7.5, 3.4, 25)],
	"forge": [Vector3(-11.5, 2.1, 5.0), Vector3(-20.5, 2.0, -1.0)],
	"ecurie": [Vector3(11, 2.1, 0.5), Vector3(22, 2.0, -7.5)],
	"moulin": [Vector3(15.2, 2.1, -15.6), Vector3(20.2, 2.4, -21)],
	"escalier": [Vector3(2.5, 2.0, -10.5), Vector3(-0.5, 7.0, -30)],
	"ville_haute": [Vector3(6.0, 5.0, -27.5), Vector3(-2.5, 8.0, -41)],
	"chene": [Vector3(-3.5, 4.8, -30.5), Vector3(9.0, 4.6, -31.5)],
	"halle": [Vector3(1.5, 4.9, -27.5), Vector3(-10.5, 5.2, -32)],
	"depuis_la_ville_haute": [Vector3(0, 6.0, -28.5), Vector3(0, 2.0, 10)],
	"autels": [Vector3(10.6, 1.9, 17.9), Vector3(16.5, 1.5, 12.5)],
	"four": [Vector3(-15.5, 1.8, -20.0), Vector3(-17.8, 1.2, -22.2)],
	"chateau_au_loin": [Vector3(0.5, 4.9, -26.5), Vector3(-24, 17, -85)],
	"sol": [Vector3(-2.0, 1.7, 14), Vector3(-1.0, 0, 10.4)],
}

var _camera: Camera3D = null


func _ready() -> void:
	var vues: Dictionary = VUES.duplicate()
	var choisies: PackedStringArray = PackedStringArray(VUES.keys())
	var libres: PackedStringArray = PackedStringArray()
	var suffixe: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--vues="):
			choisies = argument.trim_prefix("--vues=").split(",")
		elif argument.begins_with("--vue="):
			var n: PackedFloat64Array = argument.trim_prefix("--vue=").split_floats(",")
			libres.append("libre_%d" % (libres.size() + 1))
			vues[libres[-1]] = [Vector3(n[0], n[1], n[2]), Vector3(n[3], n[4], n[5])]
		elif argument == "--tempete":
			suffixe = "_tempete"
	if not libres.is_empty():
		choisies = libres
	var debut: int = Time.get_ticks_msec()
	var ville: VilleAccueil = VILLE.instantiate() as VilleAccueil
	add_child(ville)
	print("[images] chargement du village : %d ms" % (Time.get_ticks_msec() - debut))
	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.far = 2500.0
	add_child(_camera)
	_camera.make_current()
	if suffixe != "":
		(ville.get_node("SequencePortail") as SequencePortail).tempete_levee.emit(0.1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	await get_tree().create_timer(2.0).timeout
	for nom: String in choisies:
		if not vues.has(nom):
			push_warning("Vue inconnue : " + nom)
			continue
		_camera.look_at_from_position(vues[nom][0], vues[nom][1])
		for _image: int in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var chemin: String = DOSSIER + nom + suffixe + ".png"
		get_viewport().get_texture().get_image().save_png(chemin)
		print("[images] ", chemin)
	get_tree().quit()

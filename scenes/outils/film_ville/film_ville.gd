extends Node3D
## FilmVille : filme un habitant de la ville qui se promène, vu d'en haut.
##
## Pour vérifier qu'il contourne le décor (pots de fleurs, étals...). Dans un
## terminal, depuis le dossier du jeu :
##     godot --path . --write-movie captures/ville.avi --fixed-fps 30 res://scenes/outils/film_ville/film_ville.tscn -- --habitant=PaysanFontaine
## `--habitant=` : le nom du nœud de l'habitant dans `ville_accueil.tscn`.
## `--duree=` : la durée du film en secondes (25 par défaut).
## `--pres` : la caméra suit l'habitant de près, à hauteur d'homme.

var hauteur: float = 9.0
var recul: float = 5.0

var _habitant: Node3D = null
var _camera: Camera3D = null
var _duree: float = 25.0
var _temps: float = 0.0


func _ready() -> void:
	seed(2026)
	var nom: String = "PaysanFontaine"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--habitant="):
			nom = argument.trim_prefix("--habitant=")
		if argument.begins_with("--pres"):
			hauteur = 1.6
			recul = 3.2
		if argument.begins_with("--duree="):
			_duree = float(argument.trim_prefix("--duree="))
	var ville: Node3D = (load("res://scenes/zones/ville_accueil/ville_accueil.tscn") as PackedScene).instantiate()
	add_child(ville)
	_habitant = ville.find_child(nom, true, false) as Node3D
	_camera = Camera3D.new()
	_camera.fov = 50.0
	add_child(_camera)
	_camera.current = true


func _process(delta: float) -> void:
	_temps += delta
	if _temps > _duree:
		get_tree().quit()
	if _habitant == null:
		return
	var voulu: Vector3 = _habitant.global_position + Vector3(0.0, hauteur, recul)
	_camera.global_position = _camera.global_position.lerp(voulu, 0.05) if _temps > 0.1 else voulu
	_camera.look_at(_habitant.global_position + Vector3.UP * 0.5)

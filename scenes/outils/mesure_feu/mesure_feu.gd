extends "res://scenes/outils/essai_fruits/essai_fruits.gd"
## MesureFeu : les images par seconde pendant les pouvoirs du Fruit de Braise,
## dans la cour du château, avec la caméra du joueur. Avec `-- --fruit=givre`
## ou `-- --fruit=ronce` à la fin : ceux du Fruit de Givre ou de Ronce.
##
##     godot --audio-driver Dummy --resolution 1920x1080 --path . res://scenes/outils/mesure_feu/mesure_feu.tscn
##
## Pour chaque plan : la moyenne, et l'image la plus lente (en millisecondes).

const CENTRE: Vector3 = Vector3(0, 0.1, -14.0)

var _temps: Array[float] = []


func _process(delta: float) -> void:
	_temps.append(delta * 1000.0)


func _ready() -> void:
	Sauvegarde.chemin = SAUVEGARDE_D_ESSAI
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	add_child((load("res://scenes/principal/principal.tscn") as PackedScene).instantiate())
	_laisser_le_clavier_et_la_souris()
	await _attendre(2.0)
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	_heros.combat().equiper(1)
	await _aller(CHATEAU)
	_heros.points_de_vie_max = 5000
	_heros.teleporter(CENTRE, Vector3.FORWARD)
	var fruit: String = "braise"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fruit="):
			fruit = argument.get_slice("=", 1)
	_heros.pouvoirs().manger(fruit)
	for place: Vector2 in [Vector2(2.6, 1.6), Vector2(4.0, -1.4), Vector2(3.2, 0.1), Vector2(5.0, 2.5), Vector2(5.0, -2.8)]:
		var ennemi: Ennemi = await _poser(RODEUR, place.x, place.y)
		ennemi.global_position = CENTRE + Vector3(place.y, 0, -place.x)
		ennemi.set_physics_process(false)
	await _attendre(3.0)
	await _plan("calme", &"", 2.0)
	if fruit != "braise":
		if fruit == "ronce":
			await _mesurer_la_ronce()
		else:
			await _mesurer_le_givre()
		get_tree().quit()
		return
	for tour: int in 3:
		_heros.pouvoirs().remplir_la_jauge()
		await _plan("brasier_%d" % (tour + 1), &"ultime", 2.5)
	await _plan("lame", &"pouvoir", 2.5)
	await _plan("percee", &"pouvoir", 2.5)
	_heros.teleporter(CENTRE, Vector3.FORWARD)
	await _plan("ruee", &"competence", 2.5)
	get_tree().quit()


func _mesurer_le_givre() -> void:
	for tour: int in 3:
		_heros.pouvoirs().remplir_la_jauge()
		await _plan("grand_froid_%d" % (tour + 1), &"ultime", 4.0)
	await _plan("lance", &"pouvoir", 2.5)
	await _plan("muraille", &"competence", 2.5)
	await _plan("eclats", &"competence", 2.5)


func _mesurer_la_ronce() -> void:
	for tour: int in 3:
		_heros.pouvoirs().remplir_la_jauge()
		await _plan("foret_%d" % (tour + 1), &"ultime", 5.0)
	await _plan("branche", &"pouvoir", 2.5)
	await _plan("etreinte", &"competence", 1.5)
	await _plan("empaler", &"competence", 2.5)


func _plan(nom: String, action: StringName, duree: float) -> void:
	_temps.clear()
	if action != &"":
		_appuyer(action)
	await _attendre(duree)
	var somme: float = 0.0
	var pire: float = 0.0
	for t: float in _temps:
		somme += t
		pire = maxf(pire, t)
	print("[mesure] %s : %.0f images par seconde, la plus lente %.1f ms" % [nom, _temps.size() * 1000.0 / somme, pire])

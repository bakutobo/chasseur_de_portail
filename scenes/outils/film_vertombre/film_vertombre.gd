extends "res://scenes/outils/controle_vertombre/controle_vertombre.gd"
## FilmVertombre : filme le vrai héros qui traverse la ville de la forêt.
##
## Il marche tout seul, avec la caméra du jeu, qui tourne doucement. Depuis le
## dossier du jeu :
##     godot --path . --audio-driver Dummy --write-movie captures/vertombre/marche.avi --fixed-fps 30 res://scenes/outils/film_vertombre/film_vertombre.tscn -- --partie=marche
## `--partie=survol` : un tour de la ville vue du ciel ;
## `--partie=marche` : la ville étouffée, de la porte à la Roncière ;
## `--partie=delivree` (avec `--delivree`) : tout droit sous l'arche ;
## `--partie=visite` : quelques secondes dans chaque lieu, bien plus court à
## calculer sans carte graphique. `--plans=0,2` n'en filme que certains.
## La même visite avec `--mesure`, sans `--write-movie`, donne les images par
## seconde de chaque lieu (en fenêtre, avec `--resolution 1920x1080`).

## La part du virage que la caméra rattrape à chaque image de physique.
const DOUCEUR_DE_LA_CAMERA: float = 0.045
const DUREE_DU_SURVOL: float = 11.0
## Le survol : [place de la caméra, point regardé].
const SURVOL: Array[Array] = [
	[Vector3(-4, 15, 58), Vector3(4, 7, 0)],
	[Vector3(26, 22, 34), Vector3(4, 8, -8)],
	[Vector3(47, 24, 2), Vector3(14, 6, -20)],
	[Vector3(45, 24, -34), Vector3(4, 5, -40)],
	[Vector3(16, 17, -44), Vector3(-24, 14, -80)],
]

## La visite de chaque visage : [départ du héros, où il va, secondes].
const VISITE_ETOUFFEE: Array[Array] = [
	[Vector3(0, 0.1, 47), Vector3(3, 0, 20), 6.0],            # la rue, vers l'arche fermée
	[Vector3(29, 0.1, 21), Vector3(35, 0, 12), 4.0],          # la scierie
	[Vector3(12.2, 9.1, -14.1), Vector3(-4, 9, -27), 5.0],        # la terrasse de l'auberge
	[Vector3(32.3, 8.2, -31), DEVANT_LA_RONCIERE, 5.5],         # le pont du ravin
	[Vector3(-8, 2.2, -54), DEVANT_LA_RONCIERE, 5.0],         # la Roncière
]
const VISITE_DELIVREE: Array[Array] = [
	[Vector3(0, 0.1, 47), Vector3(3, 0, 20), 5.0],            # la même rue, reverdie
	[Vector3(4, 0.1, 9), DEVANT_LA_RONCIERE, 5.5],            # sous l'arche
	[Vector3(-7.5, 0.1, 31.4), Vector3(-24, 0, 38), 4.5],       # le vieux quartier
	[Vector3(-8, 2.2, -54), DEVANT_LA_RONCIERE, 4.0],         # la Roncière, éteinte
]

var _temps: Array[float] = []   # La durée de chaque image, en ms.


func _process(delta: float) -> void:
	_temps.append(delta * 1000.0)


func _controler() -> void:
	var partie: String = "marche"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--partie="):
			partie = argument.trim_prefix("--partie=")
	_jeu = ESSAI_VERTOMBRE.instantiate()
	add_child(_jeu)
	(_jeu.get_node("Interface") as CanvasLayer).visible = false
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	await _attendre_la_zone(&"Vertombre")
	if "--leger" in OS.get_cmdline_user_args():   # sans carte graphique, chaque effet coûte cher
		var environnement: Environment = (Partie.zone_actuelle.get_node("Environnement") as WorldEnvironment).environment
		environnement.ssao_enabled = false
		environnement.glow_enabled = false
	print("[film] debut a l'image ", Engine.get_frames_drawn())
	match partie:
		"survol":
			await _survoler()
		"visite":
			await _visiter()
		"delivree":
			await _marcher_jusqu_a("tout droit", DEVANT_LA_RONCIERE)
			await _patienter(60)
		_:
			await _patienter(40)
			await _marcher_jusqu_a("jusqu'à l'arche", DEVANT_L_ARCHE + Vector3.FORWARD * 3.0)
			await _patienter(50)
			await _marcher_jusqu_a("par les hauteurs", DEVANT_LA_RONCIERE)
			await _patienter(80)


func _visiter() -> void:
	var plans: Array[Array] = VISITE_DELIVREE if "--delivree" in OS.get_cmdline_user_args() else VISITE_ETOUFFEE
	var voulus: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--plans="):
			voulus = argument.trim_prefix("--plans=")
	var est_une_mesure: bool = "--mesure" in OS.get_cmdline_user_args()
	if est_une_mesure:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		await _patienter(180)
	var carte: RID = get_viewport().find_world_3d().navigation_map
	for i: int in plans.size():
		if voulus != "" and not str(i) in voulus.split(","):
			continue
		var plan: Array = plans[i]
		var chemin: PackedVector3Array = NavigationServer3D.map_get_path(carte, plan[0], plan[1], true)
		var vers: Vector3 = (chemin[1] - chemin[0]) if chemin.size() > 1 else Vector3(plan[1]) - Vector3(plan[0])
		_heros.teleporter(plan[0], Vector3(vers.x, 0, vers.z).normalized())
		_heros.set("_angle_horizontal", atan2(-vers.x, -vers.z))
		await _patienter(10)
		print("[film] plan %d a l'image %d, heros en %s" % [i, Engine.get_frames_drawn(), _heros.global_position.snappedf(0.1)])
		_temps.clear()
		var etape: int = 1
		for image: int in int(float(plan[2]) * Engine.physics_ticks_per_second):
			while etape < chemin.size() - 1 and _a_plat(chemin[etape] - _heros.global_position).length() < 0.8:
				etape += 1
			var reste: Vector3 = _a_plat(chemin[etape] - _heros.global_position)
			if reste.length() > 0.6:
				_regarder(reste)
			else:
				_avancer(false)
			await get_tree().physics_frame
		_avancer(false)
		if est_une_mesure:
			_dire_la_mesure(i)
		print("[film] plan %d : arrive en %s" % [i, _heros.global_position.snappedf(0.1)])
	print("[film] fin a l'image ", Engine.get_frames_drawn())


func _dire_la_mesure(plan: int) -> void:
	var somme: float = 0.0
	for t: float in _temps:
		somme += t
	_temps.sort()
	print("[mesure] plan %d : %.0f images par seconde, 1 image sur 100 depasse %.1f ms, la plus lente %.1f ms" % [
			plan, _temps.size() * 1000.0 / somme, _temps[int(_temps.size() * 0.99)], _temps[-1]])


func _a_plat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func _survoler() -> void:
	var camera := Camera3D.new()
	camera.fov = 65.0
	camera.far = 600.0
	add_child(camera)
	camera.make_current()
	var places := Curve3D.new()
	var regards := Curve3D.new()
	for i: int in SURVOL.size():
		for n: int in 2:
			var avant: Vector3 = SURVOL[maxi(i - 1, 0)][n]
			var apres: Vector3 = SURVOL[mini(i + 1, SURVOL.size() - 1)][n]
			([places, regards][n] as Curve3D).add_point(SURVOL[i][n], (avant - apres) / 6.0, (apres - avant) / 6.0)
	var images: int = int(DUREE_DU_SURVOL * PAR_SECONDE)
	for image: int in images:
		var t: float = smoothstep(0.0, 1.0, float(image) / images) * (SURVOL.size() - 1)
		camera.look_at_from_position(places.samplef(t), regards.samplef(t))
		await get_tree().physics_frame


# La caméra tourne doucement, et le héros va droit vers `sens` : on appuie donc
# sur les deux touches qui y mènent, plus ou moins fort.
func _regarder(sens: Vector3) -> void:
	var angle: float = lerp_angle(_heros.get("_angle_horizontal"), atan2(-sens.x, -sens.z), DOUCEUR_DE_LA_CAMERA)
	_heros.set("_angle_horizontal", angle)
	var vu: Vector3 = Basis(Vector3.UP, -angle) * sens.normalized()
	_appuyer("bouger_avant", -vu.z)
	_appuyer("bouger_arriere", vu.z)
	_appuyer("bouger_droite", vu.x)
	_appuyer("bouger_gauche", -vu.x)


func _appuyer(action: String, force: float) -> void:
	if force > 0.02:
		Input.action_press(action, minf(force, 1.0))
	else:
		Input.action_release(action)


func _avancer(oui: bool) -> void:
	super(oui)
	if not oui:
		for action: String in ["bouger_arriere", "bouger_gauche", "bouger_droite"]:
			Input.action_release(action)

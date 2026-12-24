extends "res://scenes/outils/controle_vertombre/controle_vertombre.gd"
## FilmVertombre : filme le vrai héros qui traverse la ville de la forêt.
##
## Il marche tout seul, avec la caméra du jeu, qui tourne doucement. Depuis le
## dossier du jeu :
##     godot --path . --audio-driver Dummy --write-movie captures/vertombre/marche.avi --fixed-fps 30 res://scenes/outils/film_vertombre/film_vertombre.tscn -- --partie=marche
## `--partie=survol` : un tour de la ville vue du ciel ;
## `--partie=marche` : la ville étouffée, de la porte à la Roncière ;
## `--partie=delivree` (avec `--delivree`) : tout droit sous l'arche.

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
		"delivree":
			await _marcher_jusqu_a("tout droit", DEVANT_LA_RONCIERE)
			await _patienter(60)
		_:
			await _patienter(40)
			await _marcher_jusqu_a("jusqu'à l'arche", DEVANT_L_ARCHE + Vector3.FORWARD * 3.0)
			await _patienter(50)
			await _marcher_jusqu_a("par les hauteurs", DEVANT_LA_RONCIERE)
			await _patienter(80)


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

extends "res://scenes/outils/film_vertombre/film_vertombre.gd"
## FilmRonciere : filme le vrai héros qui monte dans la Roncière, en courant.
##
## Même caméra douce que `FilmVertombre`. Depuis le dossier du jeu :
##     godot --path . --audio-driver Dummy --write-movie captures/ronciere/pied.avi --fixed-fps 24 res://scenes/outils/film_ronciere/film_ronciere.tscn -- --sprint --partie=pied
## `--partie=pied` : la bouche et le pied du tronc ;
## `--partie=colosse` : le Colosse qui arrache les ronces, vu de côté ;
## `--partie=maudits` : le héros se bat contre deux Souches et un Semeur, au pied ;
## `--partie=montee` : la corniche, le pont de ronce et la branche morte ;
## `--partie=cime` : le cœur, la dernière corniche et le jardin ;
## `--partie=boss` : l'entrée du Jardinier, le combat, la victoire et le coffre.
## Le héros se bat tout seul avec les vraies touches ; ses coups font plus mal
## (`FORCE_DU_FILM`), sinon le film durerait trop longtemps.

const ESSAI_RONCIERE: PackedScene = preload("res://scenes/outils/essai_ronciere/essai_ronciere.tscn")
const PATIENCE_POUR_LE_COLOSSE: int = 60 * 20
const FORCE_DU_FILM: float = 3.5
const PATIENCE_DU_COMBAT: int = 60 * 110
const DISTANCE_POUR_FRAPPER: float = 2.7
const DISTANCE_D_UNE_RACINE: float = 1.9
const REACTION: float = 0.3

var _appuyees: Array[StringName] = []


func _controler() -> void:
	var partie: String = "pied"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--partie="):
			partie = argument.trim_prefix("--partie=")
	_jeu = ESSAI_RONCIERE.instantiate()
	add_child(_jeu)
	(_jeu.get_node("Interface") as CanvasLayer).visible = false
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	await _attendre_la_zone(&"Ronciere")
	var zone := Partie.zone_actuelle as Ronciere
	_heros.points_de_vie_max = 100000
	_heros.points_de_vie = 100000
	if partie == "maudits":
		for bete: Node in zone.find_children("*", "Creature", true, false):
			if not bete is Boss and (not (bete is Souche or bete is Semeur) or (bete as Node3D).global_position.y > 1.5):
				bete.queue_free()
	if partie in ["montee", "cime", "boss"]:
		for ronce: RonceACasser in zone.ronces:
			ronce.queue_free()
		await _patienter(5)
		for bete: Node in get_tree().get_nodes_in_group(&"ennemis"):
			if not bete is Boss:
				bete.queue_free()
	print("[film] debut a l'image ", Engine.get_frames_drawn())
	match partie:
		"boss":
			await _battre_le_jardinier(zone)
		"pied":
			await _marcher_jusqu_a("la bouche → les ronces", _devant(zone.ronces[0], 3.0))
		"colosse":
			await _montrer_le_colosse(zone)
		"maudits":
			await _battre_les_maudits()
		"montee":
			_heros.teleporter(Ronciere._point(-88, Ronciere.CORNICHE_MILIEU, 0.1), Ronciere._sens(-80))
			await _patienter(20)
			await _marcher_jusqu_a("les ronces → la branche morte", Ronciere.FOURCHE)
		_:
			_heros.teleporter(Ronciere.FOURCHE + Vector3.UP * 0.1, Vector3.LEFT)
			await _patienter(20)
			await _marcher_jusqu_a("la branche morte → le jardin", zone.milieu_du_jardin())
			await _patienter(40)
	print("[film] fin a l'image ", Engine.get_frames_drawn())


func _devant(ronce: RonceACasser, distance: float) -> Vector3:
	return ronce.global_position + ronce.global_basis.z * distance


# Vu de côté : le Colosse arrive, son coup arrache les ronces, le héros passe.
func _montrer_le_colosse(zone: Ronciere) -> void:
	var ronce: RonceACasser = zone.ronces[0]
	var colosse: Creature = zone.get("_colosses")[0]
	var pied: Vector3 = ronce.global_position
	var recul: Vector3 = ronce.global_basis.z
	var dedans: Vector3 = _a_plat(Ronciere.AXE - pied).normalized()
	_heros.teleporter(pied + recul * 2.6 + Vector3.UP * 0.1, recul)
	colosse.global_position = pied + recul * 10.0 + Vector3.UP * 0.1
	var camera := Camera3D.new()
	camera.fov = 60.0
	add_child(camera)
	camera.look_at_from_position(pied + recul * 6.0 + dedans * 6.8 + Vector3.UP * 2.6, pied + recul * 2.4 + Vector3.UP * 1.7)
	camera.make_current()
	for _image: int in PATIENCE_POUR_LE_COLOSSE:
		if not is_instance_valid(ronce) or ronce.est_cassee:
			break
		await get_tree().physics_frame
	await _patienter(75)
	await _marcher_jusqu_a("les ronces → la corniche", Ronciere._point(-55, Ronciere.CORNICHE_MILIEU, 1.0))


# --- Les maudits -----------------------------------------------------------------

# Il va de l'un à l'autre, le plus proche d'abord, et frappe quand il est assez près.
func _battre_les_maudits() -> void:
	_preparer_le_heros()
	_heros.combat().multiplicateur_degats = 1.0
	_heros.teleporter(Ronciere._point(96, 13.0, 0.1), Ronciere._sens(96))
	(_jeu.get_node("Interface") as CanvasLayer).visible = true
	await _patienter(20)
	for image: int in 60 * 45:
		var but: Creature = null
		# Une Souche cachée n'est pas encore dans le groupe des ennemis : on cherche dans la zone.
		for noeud: Node in Partie.zone_actuelle.find_children("*", "Creature", true, false):
			var bete := noeud as Creature
			if (bete is Souche or bete is Semeur) and not bete.est_mort and bete.global_position.y < 1.5 and (but == null
					or bete.global_position.distance_to(_heros.global_position) < but.global_position.distance_to(_heros.global_position)):
				but = bete
		if but == null:
			break
		var vers: Vector3 = _a_plat(but.global_position - _heros.global_position)
		_tourner_la_camera(vers)
		var sens: Vector3 = _sortie_des_cercles()
		var frappe: bool = vers.length() < 2.0 and sens.is_zero_approx()
		var pare: bool = but.etat == Creature.Etat.PREPARATION and but is Souche and vers.length() < 3.0
		if sens.is_zero_approx() and not frappe and not pare:
			sens = vers
		_marcher_vers(sens)
		_tenir(&"contrer", pare)
		_tenir(&"attaquer", frappe and not pare and image % 14 < 4)
		_heros.points_de_vie = maxi(_heros.points_de_vie, 45)
		await get_tree().physics_frame
	_lacher_tout()
	await _patienter(60)


func _preparer_le_heros() -> void:
	_heros.combat().equiper(CombatHeros.NUMERO_EPEE)
	_heros.combat().multiplicateur_degats = FORCE_DU_FILM
	_heros.points_de_vie_max = 100
	_heros.points_de_vie = 100


# --- Le boss -------------------------------------------------------------------

func _battre_le_jardinier(zone: Ronciere) -> void:
	var entree: EntreeDuJardinier = zone.entree_du_boss()
	var boss: Jardinier = entree.boss()
	_preparer_le_heros()
	_heros.teleporter(Ronciere._point(283, Ronciere.CORNICHE_MILIEU, Ronciere.HAUT_JARDIN + 0.1), Ronciere._sens(283))
	await _patienter(30)
	while not entree.est_en_scene():
		_marcher_vers(zone.milieu_du_jardin() - _heros.global_position if _heros.global_position.distance_to(zone.milieu_du_jardin()) < 13.0
				else Ronciere._sens(_angle_du_heros()))
		await get_tree().physics_frame
	_lacher_tout()
	print("[film] entree a l'image ", Engine.get_frames_drawn())
	while entree.est_en_scene():
		await get_tree().physics_frame
	(_jeu.get_node("Interface") as CanvasLayer).visible = true
	print("[film] combat a l'image ", Engine.get_frames_drawn())
	var images: int = 0
	while not boss.est_mort and images < PATIENCE_DU_COMBAT:
		_se_battre(boss, entree, images)
		_heros.points_de_vie = maxi(_heros.points_de_vie, 45)   # il ne doit pas tomber au milieu du film
		await get_tree().physics_frame
		images += 1
	_lacher_tout()
	print("[film] fin du combat a l'image %d, boss mort : %s, %d PV" % [Engine.get_frames_drawn(), boss.est_mort, boss.points_de_vie])
	await entree.sortie_ouverte
	await _patienter(60)
	var coffre: Coffre = entree.find_children("*", "Coffre", true, false)[0]
	var devant: Vector3 = coffre.global_position + coffre.global_basis.z * 1.7
	for _image: int in 60 * 12:
		var reste: Vector3 = _a_plat(devant - _heros.global_position)
		if reste.length() < 0.5:
			break
		_tourner_la_camera(coffre.global_position - _heros.global_position)
		_marcher_vers(reste)
		await get_tree().physics_frame
	_lacher_tout()
	await _patienter(20)
	_tenir(&"interagir", true)
	await _patienter(5)
	_tenir(&"interagir", false)
	await _patienter(60 * 6)


# L'angle du héros autour du tronc, en degrés.
func _angle_du_heros() -> float:
	var p: Vector3 = _heros.global_position - Ronciere.AXE
	return rad_to_deg(atan2(p.z, p.x))


func _se_battre(boss: Jardinier, entree: EntreeDuJardinier, images: int) -> void:
	var but: Node3D = boss
	if boss.est_en_train_de_boire():
		for racine: RacineNourriciere in entree.racines():
			if racine.est_sortie and not racine.est_mort and (but == boss
					or racine.global_position.distance_to(_heros.global_position) < but.global_position.distance_to(_heros.global_position)):
				but = racine
	var vers: Vector3 = _a_plat(but.global_position - _heros.global_position)
	_tourner_la_camera(vers)
	var attaque: StringName = boss.get("_derniere_attaque") if boss.moment == Boss.Moment.ATTAQUE else &""
	var temps: float = boss.get("_temps_moment")
	var sens: Vector3 = Vector3.ZERO
	var pare: bool = false
	var frappe: bool = vers.length() < (DISTANCE_POUR_FRAPPER if but == boss else DISTANCE_D_UNE_RACINE)
	match attaque:
		&"grande_fauche", &"moisson":
			var fin: float = 1.4 if attaque == &"grande_fauche" else 4.6
			pare = temps > REACTION and temps < fin
			frappe = frappe and temps > fin
		&"abattre":
			if temps < 1.3:
				frappe = false
				sens = vers.cross(Vector3.UP).normalized() if temps > REACTION else Vector3.ZERO
		&"semer":
			sens = _sortie_des_cercles()
			frappe = frappe and sens.is_zero_approx()
	if sens.is_zero_approx() and not pare and not frappe:
		sens = vers.normalized()
	_marcher_vers(sens)
	_tenir(&"contrer", pare)
	_tenir(&"attaquer", frappe and images % 14 < 4)


# Le premier sens où l'on sort des cercles des ronces.
func _sortie_des_cercles() -> Vector3:
	var cercles: Array[Node] = Partie.zone_actuelle.find_children("*", "RonceSemee", true, false).filter(
			func(r: Node) -> bool: return r.get("_temps") > REACTION)
	var libre: Callable = func(point: Vector3) -> bool:
		return cercles.all(func(r: Node3D) -> bool: return _a_plat(r.global_position - point).length() > RonceSemee.RAYON + 0.35)
	if libre.call(_heros.global_position):
		return Vector3.ZERO
	for loin: float in [0.6, 1.2, 1.8, 2.6]:
		for i: int in 16:
			var sens: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 16.0)
			if libre.call(_heros.global_position + sens * loin):
				return sens
	return Vector3.RIGHT


func _tourner_la_camera(vers: Vector3) -> void:
	_heros.set("_angle_horizontal", lerp_angle(_heros.get("_angle_horizontal"), atan2(-vers.x, -vers.z), DOUCEUR_DE_LA_CAMERA))


# Pousse le joystick vers cette direction du monde (zéro : il le lâche).
func _marcher_vers(direction: Vector3) -> void:
	var pousse: Vector3 = Basis(Vector3.UP, _heros.get("_angle_horizontal")).inverse() * _a_plat(direction).normalized()
	for axe: Array in [[&"bouger_droite", pousse.x], [&"bouger_gauche", -pousse.x],
			[&"bouger_arriere", pousse.z], [&"bouger_avant", -pousse.z]]:
		if axe[1] > 0.01:
			Input.action_press(axe[0], axe[1])
		else:
			Input.action_release(axe[0])


# Garde une touche enfoncée, ou la relâche, comme un vrai doigt.
func _tenir(touche: StringName, est_enfoncee: bool) -> void:
	if est_enfoncee == (touche in _appuyees):
		return
	if est_enfoncee:
		_appuyees.append(touche)
	else:
		_appuyees.erase(touche)
	var appui := InputEventAction.new()
	appui.action = touche
	appui.pressed = est_enfoncee
	Input.parse_input_event(appui)


func _lacher_tout() -> void:
	_marcher_vers(Vector3.ZERO)
	for touche: StringName in _appuyees.duplicate():
		_tenir(touche, false)

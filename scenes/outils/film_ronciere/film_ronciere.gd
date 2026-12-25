extends "res://scenes/outils/film_vertombre/film_vertombre.gd"
## FilmRonciere : filme le vrai héros qui monte dans la Roncière, en courant.
##
## Même caméra douce que `FilmVertombre`. Depuis le dossier du jeu :
##     godot --path . --audio-driver Dummy --write-movie captures/ronciere/pied.avi --fixed-fps 24 res://scenes/outils/film_ronciere/film_ronciere.tscn -- --sprint --partie=pied
## `--partie=pied` : la bouche, puis le Colosse qui arrache les ronces ;
## `--partie=montee` : la corniche, le pont de ronce et la branche morte ;
## `--partie=cime` : le cœur, la dernière corniche et le jardin.

const ESSAI_RONCIERE: PackedScene = preload("res://scenes/outils/essai_ronciere/essai_ronciere.tscn")
const PATIENCE_POUR_LE_COLOSSE: int = 60 * 20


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
	if partie != "pied":
		for ronce: RonceACasser in zone.ronces:
			ronce.queue_free()
		await _patienter(5)
		for bete: Node in get_tree().get_nodes_in_group(&"ennemis"):
			bete.queue_free()
	print("[film] debut a l'image ", Engine.get_frames_drawn())
	match partie:
		"pied":
			await _marcher_jusqu_a("la bouche → les ronces", _devant(zone.ronces[0], 3.0))
			await _montrer_le_colosse(zone)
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


# Le héros se colle aux ronces, se tourne vers le Colosse et l'attend.
func _montrer_le_colosse(zone: Ronciere) -> void:
	var ronce: RonceACasser = zone.ronces[0]
	for _image: int in PATIENCE_POUR_LE_COLOSSE:
		if not is_instance_valid(ronce) or ronce.est_cassee:
			break
		var colosse: Creature = zone.get("_colosses")[0]
		if is_instance_valid(colosse):
			var vers: Vector3 = colosse.global_position - _heros.global_position
			_heros.set("_angle_horizontal", lerp_angle(_heros.get("_angle_horizontal"), atan2(-vers.x, -vers.z) + 0.5, 0.03))
		await get_tree().physics_frame
	await _patienter(110)

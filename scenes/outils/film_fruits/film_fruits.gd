extends "res://scenes/outils/essai_fruits/essai_fruits.gd"
## FilmFruits : filme le coffre, les autels, puis tous les pouvoirs des Fruits
## de Braise et du Serment. Il se sert des outils de `essai_fruits.gd`.
##
##     godot --audio-driver Dummy --resolution 1280x720 --write-movie captures/fruits.avi --fixed-fps 30 --path . res://scenes/outils/film_fruits/film_fruits.tscn
##
## Les chargements sont à couper : chaque plan écrit « [film] début fin » (en
## numéros d'image).

var _debut_du_plan: int = 0


func _ready() -> void:
	Heros.renait_tout_seul = true   # sans l'écran de défaite
	var jeu: Node = (load("res://scenes/principal/principal.tscn") as PackedScene).instantiate()
	add_child(jeu)
	_laisser_le_clavier_et_la_souris()
	await _attendre(2.0)
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	_heros.combat().equiper(1)
	_camera = Camera3D.new()
	_camera.fov = 55.0
	add_child(_camera)
	await _filmer_le_coffre()
	await _filmer_les_autels()
	await _ouvrir_la_salle()
	_heros.points_de_vie_max = 1000
	await _filmer_la_braise()
	await _filmer_le_serment()
	get_tree().quit()


func _filmer_le_coffre() -> void:
	await _aller(CHATEAU)
	_heros.teleporter(Vector3(-2.6, 0.2, -153.3), Vector3(-0.35, 0, -1))
	Partie.zone_actuelle.get("_entree_du_boss").emit_signal(&"boss_vaincu")
	await _attendre(4.0)
	var coffre: Coffre = null
	for enfant: Node in Partie.zone_actuelle.get_children():
		if enfant is Coffre:
			coffre = enfant
	_heros.teleporter(coffre.global_position + coffre.global_basis.z * 1.5 + Vector3.UP * 0.1, -coffre.global_basis.z)
	Partie.or_du_donjon = 100
	_camera.look_at_from_position(coffre.global_position + coffre.global_basis * Vector3(2.4, 2.2, 4.0),
			coffre.global_position + Vector3.UP * 1.3)
	_camera.make_current()
	await _attendre(0.5)
	_commencer_le_plan()
	await _attendre(1.0)
	_appuyer(&"interagir")
	await _attendre(3.5)
	_appuyer(&"interagir")
	await _attendre(2.0)
	_finir_le_plan()


func _filmer_les_autels() -> void:
	Partie.fruits_trouves.assign(["braise", "serment", "echo"])
	await _aller(VILLE)
	var autels: Node3D = Partie.zone_actuelle.get_node("AutelsDesFruits") as Node3D
	var place: Vector3 = autels.global_position
	_heros.teleporter(place + autels.global_basis.z * 0.5 + Vector3.UP * 0.1, -autels.global_basis.z)
	_camera.look_at_from_position(place + autels.global_basis * Vector3(-0.6, 2.4, 4.8), place + Vector3.UP * 0.9)
	_camera.make_current()
	await _attendre(1.0)
	_commencer_le_plan()
	await _attendre(1.5)
	for fruit: Fruit in _fruits_dans(autels):
		if fruit.pouvoir == "serment":
			await _manger_a_l_autel(fruit)
	await _attendre(2.0)
	_finir_le_plan()


func _filmer_la_braise() -> void:
	# Le combo : le feu saute sur le voisin à la mort du premier.
	await _preparer("braise")
	var premier: Ennemi = await _poser(RODEUR, 1.9)
	var second: Ennemi = await _poser(RODEUR, 2.4, 2.2)
	premier.set_physics_process(false)
	second.set_physics_process(false)
	_commencer_le_plan()
	await _enchainer_trois_coups()
	await _attendre(1.0)
	premier.points_de_vie = 1   # La prochaine morsure du feu l'achève.
	await _attendre(3.0)
	_finir_le_plan()
	# La Lame ardente.
	await _preparer("braise")
	var colosse: Ennemi = await _poser(COLOSSE, 2.2)
	colosse.set_physics_process(false)
	_commencer_le_plan()
	await _attendre(0.3)
	_appuyer(&"pouvoir")
	await _attendre(1.2)
	await _enchainer_trois_coups()
	await _attendre(0.8)
	_finir_le_plan()
	# La Ruée, puis le Brasier au milieu d'un groupe.
	await _preparer("braise")
	for place: Vector2 in [Vector2(3.0, 0.9), Vector2(4.5, -0.9), Vector2(8.0, 1.0)]:
		await _poser(RODEUR, place.x, place.y)
	_heros.pouvoirs().remplir_la_jauge()
	_commencer_le_plan()
	await _attendre(0.3)
	_appuyer(&"competence")
	await _attendre(1.6)
	_appuyer(&"ultime")
	await _attendre(3.0)
	_finir_le_plan()


func _filmer_le_serment() -> void:
	# Le Rempart, un coup reçu, puis la parade et la Riposte.
	await _preparer("serment")
	var ennemi: Ennemi = await _poser(RODEUR, 1.9)
	ennemi.set_physics_process(false)
	_commencer_le_plan()
	_appuyer(&"pouvoir")
	await _attendre(1.4)
	_heros.est_intouchable = false
	_heros.recevoir_coup(_coup_contre_le_heros(ennemi, 10))
	await _attendre(1.6)
	_appuyer(&"contrer")
	await get_tree().physics_frame
	await get_tree().physics_frame
	_heros.recevoir_coup(_coup_contre_le_heros(ennemi, 10))
	await _attendre(1.0)
	_appuyer(&"attaquer")
	await _attendre(1.5)
	_finir_le_plan()
	# La Charge, sur un rôdeur puis sur un Colosse.
	for chemin: String in [RODEUR, COLOSSE]:
		await _preparer("serment")
		var cible: Ennemi = await _poser(chemin, 4.2)
		_camera.look_at_from_position(PLACE + Vector3(-5.2, 2.2, -1.0), PLACE + Vector3(0, 1.0, -3.0))
		_commencer_le_plan()
		await _attendre(0.2)
		_appuyer(&"competence")
		await _attendre(2.0)
		cible.queue_free()
		_finir_le_plan()
	# Le Jugement.
	await _preparer("serment")
	await _poser(COLOSSE, 4.0)
	for place: Vector2 in [Vector2(3.0, 2.5), Vector2(3.0, -2.5)]:
		await _poser(RODEUR, place.x, place.y)
	_heros.pouvoirs().remplir_la_jauge()
	_camera.look_at_from_position(PLACE + Vector3(4.5, 3.4, 5.5), PLACE + Vector3(-0.3, 1.0, -2.5))
	_commencer_le_plan()
	await _attendre(0.3)
	_appuyer(&"ultime")
	await _attendre(3.0)
	_finir_le_plan()


func _commencer_le_plan() -> void:
	_debut_du_plan = Engine.get_frames_drawn()


func _finir_le_plan() -> void:
	print("[film] %d %d" % [_debut_du_plan, Engine.get_frames_drawn()])

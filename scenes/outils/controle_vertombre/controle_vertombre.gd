extends "res://scenes/outils/controle_brumefer/controle_brumefer.gd"
## ControleVertombre : vérifie tout seul la ville de la forêt.
##
## Il pilote le VRAI héros avec les vraies commandes, comme `controle_brumefer`,
## dont il reprend la marche :
##   1. la ville étouffée : de la porte à la Roncière par les hauteurs, puis le
##      retour. Les ronces doivent fermer l'arche et le quartier ouest ;
##   2. avec `-- --delivree` : tout droit sous l'arche, puis le quartier ouest,
##      son arbre et son pont ;
##   3. les ronces et les garde-corps : le héros force, saute, et doit être
##      arrêté ; une chute dans le ravin le ramène au bord.
##
## LANCER, sans fenêtre et sans son, depuis le dossier du jeu :
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/controle_vertombre/controle_vertombre.tscn
## Ajouter `-- --sprint` pour courir. Avec `-- --captures` (avec un affichage),
## il fait les images, dans `captures/vertombre/`.

const ESSAI_VERTOMBRE: PackedScene = preload("res://scenes/outils/essai_vertombre/essai_vertombre.tscn")
const DOSSIER: String = "res://captures/vertombre/"
const PATIENCE_EN_MS: int = 30000
const DEVANT_LA_RONCIERE := Vector3(-24, 2, -62)
const DEVANT_L_ARCHE := Vector3(4, 0, 8)

## Ce qui doit arrêter le héros : [ce que c'est, où il part, vers où il pousse].
const BARRAGES: Array[Array] = [
	["les ronces de l'arche", Vector3(4, 0.1, 5), Vector3.FORWARD],
	["les ronces du pont de racines", Vector3(4, 0.1, -22), Vector3.FORWARD],
	["les ronces du quartier ouest", Vector3(-5, 0.1, 42), Vector3.LEFT],
	["les ronces derrière le Grand Chêne", Vector3(-3, 0.1, -22), Vector3.LEFT],
]
const GARDE_CORPS: Array[Array] = [
	["le bord du ravin", Vector3(20, 0.1, -23), Vector3.FORWARD],
	["la plateforme du Grand Chêne", Vector3(4, 9.1, -19), Vector3.FORWARD],
	["le pont du ravin", Vector3(32.3, 8.1, -34), Vector3.RIGHT],
	["la plateforme de l'est", Vector3(36, 10.1, -9.5), Vector3.BACK],
	["la terrasse de l'auberge", Vector3(-4, 9.1, -25), Vector3.FORWARD],
]
## Les images : [nom, place de la caméra, point regardé].
const IMAGES: Array[Array] = [
	["01_arrivee", Vector3(0.6, 2.6, 55), Vector3(1, 8, 0)],
	["02_vue_de_haut", Vector3(66, 78, 78), Vector3(0, 0, -14)],
	["03_l_arche", Vector3(3, 2.4, 24), Vector3(4, 6, -8)],
	["04_escalier", Vector3(12, 2.4, 32), Vector3(20, 6, 8)],
	["05_auberge", Vector3(7, 12, -22.5), Vector3(-20, 9, -60)],
	["06_pont_du_ravin", Vector3(37, 12.6, -22), Vector3(26, 6, -52)],
	["07_clairiere", Vector3(6, 5.5, -45), Vector3(-24, 15, -80)],
	["08_vieux_quartier", Vector3(-9, 14, 8), Vector3(-26, 3, 36)],
	["10_scierie", Vector3(25.5, 2.2, 16), Vector3(38, 2.2, 8)],
	["11_plateforme", Vector3(17.5, 11.2, -1.5), Vector3(6, 11, -22)],
	["12_descente", Vector3(24, 10.6, -47), Vector3(-6, 3, -56)],
	["13_la_ronciere", Vector3(-20, 4, -56), Vector3(-24, 12, -80)],
	["14_sous_l_arche", Vector3(4.6, 2, 6), Vector3(3.8, 2.8, -20)],
	["15_vers_la_porte", Vector3(1, 3, 16), Vector3(-2, 4, 60)],
	["16_escalier_ouest", Vector3(-24, 2.4, 31), Vector3(-31, 7, 4)],
	["09_plan", Vector3(3, 125, -14.5), Vector3(3, 0, -15)],
]


func _controler() -> void:
	var est_delivree: bool = "--delivree" in OS.get_cmdline_user_args()
	_jeu = ESSAI_VERTOMBRE.instantiate()
	add_child(_jeu)
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	print("[controle] Vertombre ", "délivrée" if est_delivree else "étouffée", ", ", "sprint" if _est_en_sprint else "marche")
	await _attendre_la_zone(&"Vertombre")
	_verifier("le héros part de DepartHeros", _heros.global_position.distance_to(Vector3(0, 0, 50)) < 1.0)
	if est_delivree:
		await _marcher_jusqu_a("la porte → la Roncière, tout droit", DEVANT_LA_RONCIERE)
		await _marcher_jusqu_a("la Roncière → le vieux quartier", Vector3(-24, 0, 38))
		await _marcher_jusqu_a("le vieux quartier → le Grand Chêne, par le pont de l'ouest", Vector3(-6, 9, -13.5))
	else:
		await _marcher_jusqu_a("la porte → l'arche", DEVANT_L_ARCHE)
		await _marcher_jusqu_a("l'arche → la Roncière, par les hauteurs", DEVANT_LA_RONCIERE)
		await _marcher_jusqu_a("la Roncière → la porte", Vector3(0, 0, 50))
		for coin: Array in [["la scierie", Vector3(35, 0, 14)], ["la terrasse de l'auberge", Vector3(-4, 9, -27)],
				["le balcon de l'est", Vector3(44.4, 10, -12)], ["le bord du ravin", Vector3(17, 0, -23)]]:
			await _marcher_jusqu_a(coin[0], coin[1])
		for barrage: Array in BARRAGES:
			await _forcer(barrage[0], barrage[1], barrage[2])
	for barrage: Array in GARDE_CORPS:
		await _forcer(barrage[0], barrage[1], barrage[2])
	_heros.teleporter(Vector3(30, 0.1, -30), Vector3.FORWARD)
	await _patienter(150)
	await _attendre_d_etre_au_sol()
	_verifier("une chute dans le ravin ramène au bord (%s)" % _heros.global_position.snappedf(0.1),
			_heros.global_position.y > -0.5 and _heros.is_on_floor())
	print("[controle] fini : ", "TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs)


# Le héros pousse et saute contre un obstacle : il ne doit ni passer ni tomber.
func _forcer(nom: String, depart: Vector3, sens: Vector3) -> void:
	_heros.teleporter(depart, sens)
	await _attendre_d_etre_au_sol()
	await _pousser(sens, 200)
	await _attendre_d_etre_au_sol()
	var avance: float = (_heros.global_position - depart).dot(sens)
	_verifier("%s : il est arrêté (avancé de %.1f m, à y = %.1f)" % [nom, avance, _heros.global_position.y],
			avance < 7.0 and absf(_heros.global_position.y - depart.y) < 1.0)


func _faire_les_captures() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	var voulues: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--images="):
			voulues = argument.trim_prefix("--images=")
	_jeu = ESSAI_VERTOMBRE.instantiate()
	var vrai_heros: Node = _jeu.get_node("Heros")
	_jeu.remove_child(vrai_heros)
	vrai_heros.free()
	add_child(_jeu)
	(_jeu.get_node("Interface") as CanvasLayer).visible = false
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.far = 600.0
	add_child(camera)
	camera.make_current()
	await _attendre_la_zone(&"Vertombre")
	for image: Array in IMAGES:
		if voulues != "" and not image[0].left(2) in voulues.split(","):
			continue
		camera.look_at_from_position(image[1], image[2], Vector3.UP if absf(image[1].x - image[2].x) > 0.1 or image[1].y < 100.0 else Vector3.FORWARD)
		# Vue d'en haut, comme un plan : sans brume, ni feuillages, ni forêt autour.
		var est_un_plan: bool = image[1].y > 50.0
		(Partie.zone_actuelle.get_node("Environnement") as WorldEnvironment).environment.fog_enabled = not est_un_plan
		for noeud: Node in Partie.zone_actuelle.get_node("Navigation/Decor").get_children():
			if noeud.name.contains("Feuillage") or noeud.name.contains("Lointain") or noeud.name.contains("Branche"):
				(noeud as Node3D).visible = not est_un_plan
		await _patienter(4)
		await RenderingServer.frame_post_draw
		var chemin: String = DOSSIER + image[0] + ("_delivree" if Vertombre.etat_impose == Vertombre.DELIVREE else "") + ".png"
		_verifier("image " + chemin, get_viewport().get_texture().get_image().save_png(chemin) == OK)


# La carte des chemins se met à jour à part, en vrai temps : sans affichage, le
# jeu va si vite que dix images ne suffisent pas. On attend qu'elle réponde.
func _attendre_la_zone(nom: StringName) -> void:
	await super(nom)
	var carte: RID = get_viewport().find_world_3d().navigation_map
	var debut: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - debut < PATIENCE_EN_MS:
		if not NavigationServer3D.map_get_path(carte, Vector3(0, 0, 50), Vector3(4, 0, 20), true).is_empty():
			print("[controle] carte des chemins prête en %d ms" % (Time.get_ticks_msec() - debut))
			return
		await get_tree().physics_frame
	_verifier("la carte des chemins répond", false)

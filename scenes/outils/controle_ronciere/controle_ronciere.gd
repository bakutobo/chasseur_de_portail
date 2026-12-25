extends "res://scenes/outils/controle_brumefer/controle_brumefer.gd"
## ControleRonciere : vérifie tout seul le donjon de Vertombre.
##
## Il pilote le VRAI héros avec les vraies commandes, comme `controle_brumefer`,
## dont il reprend la marche :
##   0. les maudits : la Souche attend, sort de terre et frappe ; frappée la
##      première, elle est sonnée ; les ronces du Semeur piquent, et sèchent avec lui
##      (`-- --maudits` s'arrête là) ;
##   1. les ronces : le héros force, saute, frappe, et reste arrêté. Il attire
##      ensuite un Colosse, qui les arrache en frappant ;
##   2. tout le chemin, de la bouche au jardin, puis le retour au portail ;
##   3. les chutes, de chaque endroit sans garde-corps ;
##   4. un Colosse tué trop tôt : un autre vient.
##
## LANCER, sans fenêtre et sans son, depuis le dossier du jeu :
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/controle_ronciere/controle_ronciere.tscn
## Ajouter `-- --sprint` pour courir. Avec `-- --captures` (avec un affichage),
## il fait les images, dans `captures/ronciere/`.

const ESSAI_RONCIERE: PackedScene = preload("res://scenes/outils/essai_ronciere/essai_ronciere.tscn")
const DOSSIER: String = "res://captures/ronciere/"
const PATIENCE_POUR_LE_COLOSSE: int = 60 * 60
## Les chutes : [ce que c'est, angle, rayon de départ, hauteur du sol, vers où]. Le
## héros marche vers l'axe du tronc, ou vers le côté pour la branche.
const CHUTES: Array[Array] = [
	["la brèche de la corniche", 60.0, 19.2, 6.3],
	["la brèche avant la branche", 310.0, 19.2, 11.9],
	["le trou du cœur", 180.0, 9.0, 22.0],
]
## Les images : [nom, place de la caméra, point regardé].
const IMAGES: Array[Array] = [
	["01_la_bouche", Vector3(2.4, 3.2, 5), Vector3(0, 2, -14)],
	["02_le_pied_du_tronc", Vector3(5, 3, -27), Vector3(-3, 15, -58)],
	["03_les_ronces", Vector3(-3, 3.4, -53), Vector3(4.5, 1.5, -64)],
	["04_la_montee", Vector3(16, 9.6, -33), Vector3(-6, 8, -58)],
	["05_le_pont_de_ronce", Vector3(3, 10.8, -25), Vector3(-2, 10, -62)],
	["06_la_branche_morte", Vector3(16.5, 17, -45.5), Vector3(58, 14, -52)],
	["07_retour_vers_l_arbre", Vector3(62, 21, -46), Vector3(5, 24, -58)],
	["08_le_coeur", Vector3(12, 26.5, -59), Vector3(-8, 23.5, -36)],
	["09_le_jardin", Vector3(13, 37, -61), Vector3(-5, 32, -38)],
	["11_les_souches", Vector3(-3.5, 1.9, -29.5), Vector3(-6.2, 0.4, -35.0)],
	["12_le_semeur", Vector3(-6.0, 2.0, -53.5), Vector3(-1.7, 1.2, -57.0)],
	["10_vue_de_dehors", Vector3(88, 46, 18), Vector3(14, 16, -48)],
]


func _controler() -> void:
	_jeu = ESSAI_RONCIERE.instantiate()
	add_child(_jeu)
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	print("[controle] la Roncière, ", "sprint" if _est_en_sprint else "marche")
	await _attendre_la_zone(&"Ronciere")
	var zone := Partie.zone_actuelle as Ronciere
	_heros.points_de_vie_max = 100000
	_heros.points_de_vie = 100000
	_verifier("le héros part de la bouche", _heros.global_position.distance_to(Vector3.ZERO) < 1.0)

	await _controler_les_maudits(zone)
	if "--maudits" in OS.get_cmdline_user_args():
		print("[controle] fini : ", "TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs)
		return

	# 1. Les ronces.
	for i: int in 2:
		var ronce: RonceACasser = zone.ronces[i]
		var pied: Vector3 = ronce.global_position
		var sens: Vector3 = -ronce.global_basis.z
		await _essayer_de_passer(ronce, i + 1)
		var tue: Creature = zone.get("_colosses")[i]
		tue.recevoir_coup(_coup_mortel())
		await _patienter(60 * 6)
		var autre: Creature = zone.get("_colosses")[i]
		_verifier("ronces %d : un autre Colosse vient si le premier meurt" % (i + 1),
				is_instance_valid(autre) and autre != tue and not autre.est_mort)
		await _attirer_le_colosse(ronce, pied - sens * 1.7, i + 1)
	for bete: Node in get_tree().get_nodes_in_group(&"ennemis"):
		bete.queue_free()

	await _patienter(60 * 5)   # le Colosse a pu le sonner

	# 2. Tout le chemin.
	_heros.teleporter(Vector3(0, 0.1, 0), Vector3.FORWARD)
	await _attendre_d_etre_au_sol()
	await _marcher_jusqu_a("la bouche → la branche morte", Ronciere.FOURCHE)
	await _marcher_jusqu_a("la branche morte → le cœur", Ronciere._point(330, 12, Ronciere.HAUT_COEUR))
	await _marcher_jusqu_a("le cœur → le jardin", zone.milieu_du_jardin())
	_verifier("l'étape du jardin est notée (%d)" % Partie.etape_du_donjon("Ronciere"), Partie.etape_du_donjon("Ronciere") == 5)

	# 3. Les chutes.
	for chute: Array in CHUTES:
		var depart: Vector3 = Ronciere._point(chute[1], chute[2], chute[3] + 0.4)
		await _tomber_de(chute[0], depart, (Ronciere.AXE - depart) * Vector3(1, 0, 1))
	await _tomber_de("la branche morte", (Ronciere._point(0, 29, 14) + Ronciere.FOURCHE) / 2.0 + Vector3.UP * 0.6, Vector3(1, 0, 1))

	# 4. Le retour.
	_heros.teleporter(zone.milieu_du_jardin() + Vector3.UP * 0.1, Vector3.BACK)
	await _attendre_d_etre_au_sol()
	await _marcher_jusqu_a("le jardin → le portail du retour", Vector3(0, 0, 7), &"Vertombre")
	await _attendre_la_zone(&"Vertombre")
	await _attendre_d_etre_au_sol()
	_verifier("on revient devant la Roncière (%s)" % _heros.global_position.snappedf(0.1),
			_zone() == &"Vertombre" and _heros.global_position.distance_to(Vector3(-24, 2, -56)) < 2.0)
	await _marcher_jusqu_a("Vertombre → la Roncière", Vector3(-24, 2, -66), &"Ronciere")
	await _attendre_la_zone(&"Ronciere")
	_verifier("le portail de Vertombre mène à la Roncière", _zone() == &"Ronciere")
	print("[controle] fini : ", "TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs)


func _controler_les_maudits(zone: Ronciere) -> void:
	for colosse: Variant in zone.get("_colosses"):
		if is_instance_valid(colosse):
			(colosse as Creature).process_mode = Node.PROCESS_MODE_DISABLED
	var souches: Array = zone.maudits.filter(func(m: Creature) -> bool: return m is Souche)
	var semeurs: Array = zone.maudits.filter(func(m: Creature) -> bool: return m is Semeur)
	await _patienter(60)
	_verifier("%d Souches attendent, cachées et invisibles au ciblage" % souches.size(),
			souches.all(func(s: Souche) -> bool: return s.est_cachee() and s.is_on_floor() and not s.is_in_group(&"ennemis")))
	var premiere: Souche = souches[0]
	_heros.teleporter(premiere.global_position + Vector3(5.5, 0.2, 0), Vector3.LEFT)
	await _attendre_d_etre_au_sol()
	await _patienter(60)
	_verifier("à 5,5 m, la Souche ne bouge pas", premiere.est_cachee())
	_heros.teleporter(premiere.global_position + Vector3(3.0, 0.2, 0), Vector3.LEFT)
	var vie: int = _heros.points_de_vie
	await _patienter(5)
	_verifier("à 3 m, elle sort de terre", not premiere.est_cachee() and premiere.is_in_group(&"ennemis"))
	var images: int = 0
	while _heros.points_de_vie == vie and images < 60 * 10:
		await get_tree().physics_frame
		images += 1
	_verifier("elle frappe le héros (%d PV en %.1f s)" % [vie - _heros.points_de_vie, images / PAR_SECONDE], _heros.points_de_vie < vie)
	premiere.recevoir_coup(_coup_mortel())
	var deuxieme: Souche = souches[1]
	var coup := Coup.new()
	coup.degats = 1
	coup.direction = Vector3.LEFT
	deuxieme.recevoir_coup(coup)
	_verifier("frappée la première : coup double (%d PV perdus) et sonnée" % (deuxieme.points_de_vie_max - deuxieme.points_de_vie),
			deuxieme.points_de_vie_max - deuxieme.points_de_vie == Souche.COUP_SURPRISE and deuxieme.est_etourdi)
	deuxieme.recevoir_coup(_coup_mortel())
	var semeur: Semeur = semeurs[0]
	_verifier("le Semeur guette sans bouger", not semeur.est_eveille)
	_heros.teleporter(semeur.global_position + (Ronciere.AXE - semeur.global_position) * Vector3(1, 0, 1) * 0.75 + Vector3.UP * 0.2, semeur.global_position)
	vie = _heros.points_de_vie
	images = 0
	while _heros.points_de_vie == vie and images < 60 * 14:
		await get_tree().physics_frame
		images += 1
	var ronces_semees: Array[Node] = zone.find_children("*", "RonceSemee", true, false)
	_verifier("ses ronces piquent le héros immobile (%d PV en %.1f s, %d buissons)" % [vie - _heros.points_de_vie, images / PAR_SECONDE, ronces_semees.size()],
			_heros.points_de_vie < vie and not ronces_semees.is_empty())
	semeur.recevoir_coup(_coup_mortel())
	await _patienter(60)
	_verifier("à sa mort, ses ronces sèchent", zone.find_children("*", "RonceSemee", true, false).is_empty())
	for maudit: Variant in zone.maudits:
		if is_instance_valid(maudit):
			(maudit as Creature).queue_free()
	for colosse: Variant in zone.get("_colosses"):
		if is_instance_valid(colosse):
			(colosse as Creature).process_mode = Node.PROCESS_MODE_INHERIT


func _coup_mortel() -> Coup:
	var coup := Coup.new()
	coup.degats = 100000
	return coup


# Le héros pousse, saute et frappe : les ronces ne cèdent pas.
func _essayer_de_passer(ronce: RonceACasser, numero: int) -> void:
	var sens: Vector3 = -ronce.global_basis.z
	for bete: Creature in get_tree().get_nodes_in_group(&"ennemis"):
		bete.figer(true)
	for cote: float in [-2.0, 0.0, 2.0]:
		_heros.teleporter(ronce.global_position - sens * 2.5 + ronce.global_basis.x * cote + Vector3.UP * 0.1, sens)
		await _attendre_d_etre_au_sol()
		await _pousser(sens, 160)
		_heros.combat().call(&"_essayer_attaquer")
		await _patienter(30)
		# Longer la corniche par en bas ne compte pas : est-il dessus, plus loin ?
		var avance: float = (_heros.global_position - ronce.global_position).dot(sens)
		var au_milieu: float = Vector2(_heros.global_position.x - Ronciere.AXE.x, _heros.global_position.z - Ronciere.AXE.z).length()
		_verifier("ronces %d, côté %.0f : le héros ne passe pas (avancé de %.1f m, à %.1f m de l'axe)" % [numero, cote, avance, au_milieu],
				(avance < 0.0 or au_milieu < Ronciere.CORNICHE_DEDANS) and not ronce.est_cassee)
	for bete: Creature in get_tree().get_nodes_in_group(&"ennemis"):
		bete.figer(false)


# Le héros attend contre les ronces : le Colosse vient, frappe, et les arrache.
func _attirer_le_colosse(ronce: RonceACasser, place: Vector3, numero: int) -> void:
	_heros.teleporter(place + Vector3.UP * 0.1, ronce.global_position - place)
	var images: int = 0
	while is_instance_valid(ronce) and not ronce.est_cassee and images < PATIENCE_POUR_LE_COLOSSE:
		await get_tree().physics_frame
		images += 1
	_verifier("ronces %d : le Colosse les arrache (en %.1f s)" % [numero, images / PAR_SECONDE],
			not is_instance_valid(ronce) or ronce.est_cassee)


func _tomber_de(nom: String, depart: Vector3, sens: Vector3) -> void:
	_heros.teleporter(depart, sens)
	await _attendre_d_etre_au_sol()
	await _patienter(12)
	var hauteur: float = _heros.global_position.y
	var plus_bas: float = hauteur
	_regarder(sens)
	_avancer(true)
	for _image: int in 420:
		await get_tree().physics_frame
		plus_bas = minf(plus_bas, _heros.global_position.y)
		if plus_bas < hauteur - 2.0:
			_avancer(false)
			if _heros.global_position.y > plus_bas + 2.0:
				break
	_avancer(false)
	await _attendre_d_etre_au_sol()
	await _patienter(12)
	_verifier("%s : tombé à y = %.1f, ramené à %s" % [nom, plus_bas, _heros.global_position.snappedf(0.1)],
			plus_bas < hauteur - 5.0 and absf(_heros.global_position.y - hauteur) < 3.5 and _heros.is_on_floor())


func _faire_les_captures() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	var voulues: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--images="):
			voulues = argument.trim_prefix("--images=")
	_jeu = ESSAI_RONCIERE.instantiate()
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
	await _attendre_la_zone(&"Ronciere")
	for image: Array in IMAGES:
		if voulues != "" and not image[0].left(2) in voulues.split(","):
			continue
		camera.look_at_from_position(image[1], image[2])
		await _patienter(12)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(DOSSIER + String(image[0]) + ".jpg", 0.9)
		print("[images] ", image[0])

extends Node
## ControleFonderie : vérifie la salle du Contremaître, sans le Contremaître.
##
##   1. chaque pilier arrête le héros, puis casse : ses pierres tombent, sa lampe
##      s'éteint, et l'on voit (et l'on frappe) par-dessus sa souche ;
##   2. les pierres restent dans la salle, puis s'enfoncent et disparaissent ;
##   3. les coulées s'étalent, brûlent le héros qui reste dedans et jamais celui
##      qui est au milieu de la salle, puis refroidissent.
##
## LANCER, sans fenêtre et sans son, depuis le dossier du jeu :
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/controle_fonderie/controle_fonderie.tscn
## Avec `-- --captures` (en fenêtre, sans `--headless`), il fait seulement les
## images, dans `captures/fonderie/`, sans le héros : il prendrait la souris.

const ESSAI: PackedScene = preload("res://scenes/outils/essai_brumefer/essai_brumefer.tscn")
const MINE: String = "res://scenes/zones/mine/mine.tscn"
const DOSSIER: String = "res://captures/fonderie/"
const CAMERA: Vector3 = Vector3(24.8, -23.0, -168.4)
const REGARD: Vector3 = Vector3(21.0, -24.5, -188)

var _heros: Heros = null
var _echecs: int = 0


func _ready() -> void:
	Heros.renait_tout_seul = true   # sans l'écran de défaite
	var jeu: Node = ESSAI.instantiate()
	var est_en_images: bool = "--captures" in OS.get_cmdline_user_args()
	if est_en_images:
		var vrai_heros: Node = jeu.get_node("Heros")
		jeu.remove_child(vrai_heros)
		vrai_heros.free()
	add_child(jeu)
	Partie.changer_zone(MINE)
	while not Partie.zone_actuelle is Mine:
		await get_tree().process_frame
	var mine := Partie.zone_actuelle as Mine
	for salle: SalleMine in mine.salles():
		salle.queue_free()
	for dormeur: Node in get_tree().get_nodes_in_group(&"ennemis"):
		dormeur.queue_free()
	mine.entree_du_boss().queue_free()
	if est_en_images:
		(jeu.get_node("Interface") as CanvasLayer).visible = false
		await _faire_les_captures(mine)
	else:
		_heros = get_tree().get_first_node_in_group(&"heros") as Heros
		await _patienter(60)
		await _controler_les_piliers(mine)
		await _controler_les_coulees(mine)
		print("[controle] fini : ", "TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs)
	get_tree().quit(1 if _echecs > 0 else 0)


func _controler_les_piliers(mine: Mine) -> void:
	_verifier("quatre piliers", mine.piliers().size() == 4)
	for pilier: PilierFonderie in mine.piliers():
		var pied: Vector3 = pilier.global_position
		var lampe: Light3D = pilier.get("_lampe")
		_verifier("%s : son dessin et sa lampe sont trouvés" % pilier.name, pilier.get("_entier") != null and lampe != null)
		_verifier("%s : il arrête une chaîne" % pilier.name, _est_barre(pied, 2.0))
		_verifier("%s : la masse le touche de près, pas de loin" % pilier.name,
				pilier.est_touche_par(pied + Vector3(1.6, 1, 0)) and not pilier.est_touche_par(pied + Vector3(2.6, 1, 0)))
		var annonces: Array[int] = [0]
		pilier.casse.connect(func(_p: PilierFonderie) -> void: annonces[0] += 1)
		pilier.casser(Mine.FONDERIE)
		pilier.casser(Mine.FONDERIE)
		_verifier("%s : il ne casse qu'une fois" % pilier.name, annonces[0] == 1 and not pilier.est_touche_par(pied))
		await _patienter(3)
		_verifier("%s : plus rien n'arrête la chaîne, la souche arrête les pas" % pilier.name,
				not _est_barre(pied, 2.0) and _est_barre(pied, 0.6))
		_verifier("%s : la lampe est éteinte" % pilier.name, lampe != null and not lampe.visible)
	await _patienter(int(PilierFonderie.DUREE_DES_BLOCS * 60.0) - 6)
	for pilier: PilierFonderie in mine.piliers():
		var blocs: Array = pilier.get("_blocs")
		var egares: int = 0
		var plus_haut: float = 0.0
		for bloc: RigidBody3D in blocs:
			var p: Vector3 = bloc.global_position - Mine.FONDERIE
			if absf(p.x) > Mine.DEMI_FONDERIE or absf(p.z) > Mine.DEMI_FONDERIE or p.y < -0.5:
				egares += 1
			plus_haut = maxf(plus_haut, p.y)
		_verifier("%s : %d morceaux tombés dans la salle, le plus haut à %.1f m" % [pilier.name, blocs.size(), plus_haut],
				blocs.size() > 10 and egares == 0 and plus_haut < 6.0, "%d égarés" % egares)
	# Juste avant de disparaître, elles sont toutes sous le sol.
	var au_dessus: Array[int] = [0]
	for pilier: PilierFonderie in mine.piliers():
		for bloc: RigidBody3D in pilier.get("_blocs"):
			bloc.tree_exiting.connect(func() -> void:
				if bloc.global_position.y > pilier.global_position.y - 1.0:
					au_dessus[0] += 1)
	await _patienter(60 * 5)
	_verifier("aucune pierre ne disparaît en l'air", au_dessus[0] == 0, "%d en l'air" % au_dessus[0])
	_verifier("les pierres ont disparu", mine.piliers().all(func(p: PilierFonderie) -> bool: return (p.get("_blocs") as Array).is_empty()))


func _controler_les_coulees(mine: Mine) -> void:
	_verifier("deux coulées, froides", mine.coulees().size() == 2 and not mine.coulees()[0].est_brulante)
	for coulee: CouleeMetal in mine.coulees():
		coulee.couler()
	await _patienter(int((CouleeMetal.DUREE_DE_L_ALERTE + CouleeMetal.DUREE_DE_L_ETALEMENT) * 60.0) + 20)
	for coulee: CouleeMetal in mine.coulees():
		var dedans: Vector3 = coulee.global_position.move_toward(Mine.FONDERIE, 4.0)
		_heros.points_de_vie = _heros.points_de_vie_max
		_heros.teleporter(dedans + Vector3.UP * 0.1, Vector3.FORWARD)
		# Il sort peut-être de l'autre coulée : il est alors intouchable un instant.
		for i: int in 120:
			if _heros.points_de_vie < _heros.points_de_vie_max:
				break
			await get_tree().physics_frame
		_verifier("la coulée brûle : %d PV perdus" % (_heros.points_de_vie_max - _heros.points_de_vie),
				_heros.points_de_vie < _heros.points_de_vie_max and not _heros.est_mort)
		await _patienter(60)
	_heros.points_de_vie = _heros.points_de_vie_max
	_heros.teleporter(Mine.FONDERIE + Vector3.UP * 0.1, Vector3.FORWARD)
	await _patienter(120)
	_verifier("le milieu de la salle reste sûr", _heros.points_de_vie == _heros.points_de_vie_max)
	for coulee: CouleeMetal in mine.coulees():
		coulee.refroidir()
	_heros.teleporter(mine.coulees()[0].global_position.move_toward(Mine.FONDERIE, 4.0) + Vector3.UP * 0.1, Vector3.FORWARD)
	await _patienter(120)
	_verifier("refroidie, elle ne brûle plus", _heros.points_de_vie == _heros.points_de_vie_max)


# Un trait à cette hauteur, d'un côté à l'autre du pilier : est-il arrêté ?
func _est_barre(pied: Vector3, hauteur: float) -> bool:
	var trait_droit := PhysicsRayQueryParameters3D.create(pied + Vector3(-3, hauteur, 0), pied + Vector3(3, hauteur, 0), 1)
	return not _heros.get_world_3d().direct_space_state.intersect_ray(trait_droit).is_empty()


func _faire_les_captures(mine: Mine) -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	var camera := Camera3D.new()
	camera.fov = 70.0
	add_child(camera)
	camera.make_current()
	camera.look_at_from_position(CAMERA, REGARD)
	await _attendre(4.0)
	await _image("1_entiere")
	mine.piliers()[0].casser(Mine.FONDERIE)
	await _attendre(0.45)
	await _image("2_casse_debut")
	await _attendre(0.5)
	await _image("3_casse_chute")
	await _attendre(3.0)
	await _image("4_casse_apres")
	for coulee: CouleeMetal in mine.coulees():
		coulee.couler()
	await _attendre(3.4)
	await _image("5_coulees_debut")
	await _attendre(4.0)
	await _image("6_coulees")
	for coulee: CouleeMetal in mine.coulees():
		coulee.refroidir()
	await _attendre(4.5)
	await _image("7_refroidies")


func _image(nom: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(DOSSIER + nom + ".jpg", 0.9)
	print("[images] ", nom)


func _attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes).timeout


func _patienter(images: int) -> void:
	for i: int in images:
		await get_tree().physics_frame


func _verifier(quoi: String, est_bon: bool, detail: String = "") -> void:
	if not est_bon:
		_echecs += 1
	print("[controle] %s %s%s" % ["ok   " if est_bon else "ÉCHEC", quoi,
			"" if est_bon or detail == "" else "  (%s)" % detail])

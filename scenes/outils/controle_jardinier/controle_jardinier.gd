extends Node
## ControleJardinier : vérifie le combat du Jardinier, dans son jardin.
##
##   1. le héros avance : les ronces ferment la corniche, la scène d'entrée se joue ;
##   2. chaque attaque touche le héros resté devant, et rate celui qui s'écarte ;
##   3. il boit : les racines sortent, il se soigne. Le héros en tranche une avec sa
##      vraie épée : il est sonné, perd de la vie, et elle ne repousse pas ;
##   4. laissé libre une minute et demie, il rejoint le héros, varie ses attaques, et
##      ne se bloque pas ;
##   5. à sa mort ses ronces sèchent, la corniche s'ouvre, le portail et le coffre
##      arrivent, Vertombre est délivrée.
##
## LANCER, sans fenêtre et sans son, depuis le dossier du jeu :
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/controle_jardinier/controle_jardinier.tscn
## Avec `-- --captures` (en fenêtre, sans `--headless`), il fait seulement les
## images, dans `captures/jardinier/`.

const ESSAI: PackedScene = preload("res://scenes/outils/essai_ronciere/essai_ronciere.tscn")
const DOSSIER: String = "res://captures/jardinier/"
## [l'attaque, distance du héros, images avant qu'il s'écarte, où il va, images à attendre]
const ATTAQUES: Array[Array] = [
	[&"grande_fauche", 3.4, 50, Vector3(0, 0, 4.0), 40],
	[&"abattre", 4.6, 52, Vector3(3.0, 0, 0), 40],
	[&"moisson", 3.4, 40, Vector3(0, 0, 9.0), 200],
	[&"semer", 9.0, 50, Vector3(4.0, 0, 0), 120],
]

var _heros: Heros = null
var _boss: Jardinier = null
var _entree: EntreeDuJardinier = null
var _milieu: Vector3 = Vector3.ZERO
var _echecs: int = 0


func _ready() -> void:
	Heros.renait_tout_seul = true   # sans l'écran de défaite
	var jeu: Node = ESSAI.instantiate()
	add_child(jeu)
	while not Partie.zone_actuelle is Ronciere:
		await get_tree().process_frame
	var zone := Partie.zone_actuelle as Ronciere
	await _patienter(90)   # la carte des chemins, et le boss
	for maudit: Creature in zone.maudits:
		maudit.queue_free()
	for i: int in 2:
		zone.ronces[i].casser()
	_entree = zone.entree_du_boss()
	_boss = _entree.boss()
	for bete: Node in get_tree().get_nodes_in_group(&"ennemis"):
		if bete != _boss:
			bete.queue_free()
	_milieu = zone.milieu_du_jardin()
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if "--captures" in OS.get_cmdline_user_args():
		(jeu.get_node("Interface") as CanvasLayer).visible = false
		await _faire_les_captures()
	else:
		await _controler_l_entree(zone)
		await _controler_les_attaques()
		await _controler_les_racines()
		await _controler_le_combat()
		await _controler_la_victoire(zone)
		print("[controle] fini : ", "TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs)
	get_tree().quit(1 if _echecs > 0 else 0)


func _controler_l_entree(zone: Ronciere) -> void:
	var porte: Transform3D = zone._portes()[4]
	_heros.teleporter(porte.origin + Vector3.UP * 0.05, -porte.basis.z)
	await _patienter(30)
	_verifier("arrivé sur le palier, rien ne commence encore", not _heros.est_en_cinematique)
	_heros.teleporter(porte.origin - porte.basis.z * 4.5 + Vector3.UP * 0.05, -porte.basis.z)
	await _patienter(20)
	_verifier("il avance : la scène commence", _heros.est_en_cinematique and _boss.moment == Boss.Moment.ENTREE)
	await _patienter(60)
	_verifier("les ronces ferment la corniche", _est_fermee())
	var images: int = 0
	while _heros.est_en_cinematique and images < 1200:
		await get_tree().physics_frame
		images += 1
	_verifier("puis le combat commence, le héros est libre (%.1f s de scène)" % ((images + 80) / 60.0),
			_boss.moment == Boss.Moment.MARCHE and get_viewport().get_camera_3d().owner == _heros)
	var vers: Vector3 = (_heros.global_position - _boss.global_position) * Vector3(1, 0, 1)
	_verifier("il fait face au héros", _boss.direction_regard().dot(vers.normalized()) > 0.9)


# Un mur en travers de la corniche ?
func _est_fermee() -> bool:
	var pied: Vector3 = _entree._pied_des_ronces() + Vector3.UP * 1.5
	var sens: Vector3 = Ronciere._sens(EntreeDuJardinier.ANGLE_DES_RONCES)
	var rayon := PhysicsRayQueryParameters3D.create(pied - sens * 2.0, pied + sens * 2.0, 1)
	return not get_viewport().world_3d.direct_space_state.intersect_ray(rayon).is_empty()


func _controler_les_attaques() -> void:
	for cas: Array in ATTAQUES:
		for s_ecarte: bool in [false, true]:
			await _placer(_milieu, _milieu + Vector3.BACK * cas[1])
			_boss.call(&"_lancer_attaque", cas[0])
			await _patienter(cas[2])
			if s_ecarte:
				_heros.teleporter(_heros.global_position + cas[3], Vector3.FORWARD)
			await _patienter(cas[4])
			var perdus: int = _heros.points_de_vie_max - _heros.points_de_vie
			var avance: float = _boss.global_position.distance_to(_milieu)
			_verifier("%s : %d PV perdus, héros %s, il a avancé de %.1f m" % [cas[0], perdus, "écarté" if s_ecarte else "resté devant", avance],
					perdus == 0 if s_ecarte else perdus > 0)
			await _patienter(150)
			_boss.faner_son_jardin()


func _controler_les_racines() -> void:
	await _placer(_milieu, _milieu + Vector3.BACK * 9.0)
	_boss.points_de_vie = roundi(_boss.points_de_vie_max * 0.5)
	var racine: RacineNourriciere = _entree.racines()[0]
	_verifier("sous terre, une racine ne se touche pas", racine.collision_layer == 0 and not racine.is_in_group(&"ennemis"))
	_boss.call(&"_lancer_attaque", &"boire")
	await _patienter(100)
	_verifier("il boit : les quatre racines sont sorties", _boss.est_en_train_de_boire()
			and _entree.racines().all(func(r: RacineNourriciere) -> bool: return r.est_sortie and r.collision_layer != 0))
	var vie: int = _boss.points_de_vie
	await _patienter(180)
	_verifier("en trois secondes il regagne %d PV" % (_boss.points_de_vie - vie), _boss.points_de_vie > vie)
	# Le héros la tranche avec sa vraie épée (il commence toujours une zone à mains nues).
	_heros.combat().equiper(CombatHeros.NUMERO_EPEE)
	await _patienter(30)
	var vers: Vector3 = (_milieu - racine.global_position).normalized()
	_heros.teleporter(racine.global_position - vers.rotated(Vector3.UP, 1.2) * 2.0 + Vector3.UP * 0.05, vers.rotated(Vector3.UP, 1.2))
	await _patienter(10)
	vie = _boss.points_de_vie
	# Sans arrêt sur image : il se mesure en temps réel, et sans écran le boss
	# aurait fini de boire pendant que le héros est figé.
	Rythme.force_arret_image = 0.0
	var coups: int = 0
	var images: int = 0
	while not racine.est_mort and coups < 8:
		_heros.teleporter(_heros.global_position, racine.global_position - _heros.global_position)
		_appuyer(true)
		await _patienter(3)
		_appuyer(false)
		coups += 1
		images = 0
		while images < 600 and (images < 6 or _heros.combat().est_en_attaque):
			await get_tree().physics_frame
			images += 1
	_verifier("tranchée à l'épée en %d coups" % coups, racine.est_mort)
	Rythme.force_arret_image = 1.0
	await _patienter(12)
	_verifier("il est sonné", _boss.moment == Boss.Moment.A_GENOUX and not _boss.est_en_train_de_boire())
	_verifier("les autres rentrent sous terre", _entree.racines().all(func(r: RacineNourriciere) -> bool: return not r.est_sortie))
	await _patienter(int(Jardinier.DUREE_SONNE * 60.0) + 30)
	_verifier("puis il se relève", _boss.moment != Boss.Moment.A_GENOUX)
	await _placer(_milieu, _milieu + Vector3.BACK * 9.0)
	_boss.call(&"_lancer_attaque", &"boire")
	await _patienter(100)
	_verifier("la racine tranchée ne ressort pas : il en reste %d" % _boss.racines_entieres(), not racine.est_sortie and _boss.racines_entieres() == 3)
	# De tout près aussi, la lame doit la toucher.
	var autre: RacineNourriciere = _entree.racines()[1]
	var avant: int = autre.points_de_vie
	var de_pres: Vector3 = (_milieu - autre.global_position).normalized().rotated(Vector3.UP, 1.2)
	_heros.teleporter(autre.global_position - de_pres * 1.35 + Vector3.UP * 0.05, de_pres)
	await _patienter(20)
	_appuyer(true)
	await _patienter(3)
	_appuyer(false)
	await _patienter(40)
	_verifier("un coup donné de tout près la touche (%d PV sur %d)" % [autre.points_de_vie, avant], autre.points_de_vie < avant)
	_heros.teleporter(_milieu + Vector3.BACK * 9.0, Vector3.FORWARD)
	images = 175
	while _boss.moment == Boss.Moment.ATTAQUE and images < 60 * 20:
		await get_tree().physics_frame
		images += 1
	_verifier("laissé tranquille, il finit de boire et se relève (%.1f s)" % (images / 60.0), not _boss.est_en_train_de_boire() and images < 60 * 13)


func _controler_le_combat() -> void:
	_boss.points_de_vie = _boss.points_de_vie_max
	await _placer(_milieu + Vector3(0, 0, -8), _milieu + Vector3(0, 0, 9))
	_boss.commencer_le_combat()
	var attaques: Dictionary = {}
	var au_travail: bool = false
	var plus_loin: float = 0.0
	var plus_haut: float = 0.0
	var plus_long: float = 0.0
	for i: int in 60 * 90:
		await get_tree().physics_frame
		_heros.points_de_vie = _heros.points_de_vie_max
		# Toutes les six secondes le héros s'éloigne : le boss doit le rejoindre.
		if i % 360 == 0:
			var du_milieu: Vector3 = (_milieu - _boss.global_position) * Vector3(1, 0, 1)
			var vers: Vector3 = du_milieu.normalized() if du_milieu.length() > 2.0 else Vector3.RIGHT
			_heros.teleporter(_boss.global_position + vers.rotated(Vector3.UP, 0.6) * (4.0 if i % 720 == 0 else 11.0) + Vector3.UP * 0.02, -vers)
		if i == 60 * 30:
			_boss.points_de_vie = roundi(_boss.points_de_vie_max * 0.5)
			_boss.set("_demande_phase", true)
		var attaque: bool = _boss.moment == Boss.Moment.ATTAQUE
		if attaque and not au_travail:
			var nom: StringName = _boss.get("_derniere_attaque")
			attaques[nom] = attaques.get(nom, 0) + 1
		if _boss.moment == Boss.Moment.MARCHE:
			plus_long = maxf(plus_long, _boss.get("_temps_moment"))   # en temps de jeu : un coup reçu fige le combat
		au_travail = attaque
		var ecart: Vector3 = _boss.global_position - _milieu
		plus_loin = maxf(plus_loin, Vector2(ecart.x, ecart.z).length())
		plus_haut = maxf(plus_haut, absf(ecart.y))
	_verifier("en une minute et demie, %s, jamais sorti du jardin (%.1f m du milieu)" % [attaques, plus_loin],
			attaques.size() == 5 and plus_loin < 18.5 and plus_haut < 1.0)
	_verifier("il ne marche jamais plus de %.1f s sans attaquer" % plus_long, plus_long < 7.0)
	_verifier("il est en rage", _boss.phase == 2)


func _controler_la_victoire(zone: Ronciere) -> void:
	await _placer(_milieu, _milieu + Vector3(0, 0, 9))
	_boss.call(&"_lancer_attaque", &"semer")
	await _patienter(100)
	var coup := Coup.new()
	coup.degats = 9999
	coup.attaquant = _heros
	_boss.recevoir_coup(coup)
	await get_tree().create_timer(1.5).timeout   # le temps ralentit à sa mort
	_verifier("à sa mort, tout ce qu'il a semé sèche", _boss.est_mort and not zone.find_children("*", "RonceSemee", true, false).any(
			func(n: Node) -> bool: return n is RonceSemee))
	await _entree.sortie_ouverte
	await _patienter(120)
	_verifier("la corniche s'ouvre", not _est_fermee())
	var portail: Node3D = zone.get_node("PortailDuRetour")
	_verifier("le portail du retour est monté (à %.1f m du milieu)" % portail.global_position.distance_to(_milieu), portail.global_position.distance_to(_milieu) < 12.0)
	_verifier("son coffre garde le Fruit de Ronce", _entree.get_children().any(
			func(n: Node) -> bool: return n is Coffre and (n as Coffre).fruit_du_donjon == "ronce"))
	_verifier("la Roncière est vaincue, Vertombre sera délivrée", Partie.donjons_liberes.has(Vertombre.DONJON_A_LIBERER))


# Pose les deux combattants face à face, en pleine forme.
func _placer(place_du_boss: Vector3, place_du_heros: Vector3) -> void:
	_boss.call(&"_interrompre")   # il avait peut-être déjà lancé une attaque
	_boss.faner_son_jardin()
	_boss.attendre_en_coulisse()
	_boss.global_position = place_du_boss
	_heros.teleporter(place_du_heros + Vector3.UP * 0.02, place_du_boss - place_du_heros)
	_boss.cible = _heros
	await _patienter(90)
	_heros.points_de_vie = _heros.points_de_vie_max


# --- Les images ----------------------------------------------------------------

func _faire_les_captures() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	_entree.set("_est_lancee", true)   # sans la scène d'entrée
	_entree.call("_fermer_la_corniche")
	_heros.teleporter(_milieu + Vector3(0.8, 0.05, 5.2), Vector3.FORWARD)
	var camera := Camera3D.new()
	camera.fov = 60.0
	add_child(camera)
	camera.make_current()
	_boss.cible = _heros
	_boss.rotation.y = PI
	_boss.attendre_en_coulisse()
	# [l'image, l'attaque, secondes, la caméra, ce qu'elle regarde]
	for fiche: Array in [
			["1_garde", &"", 1.0, Vector3(3.2, 1.6, 7.6), Vector3(0, 2.2, 0)],
			["2_fauche", &"grande_fauche", 1.15, Vector3(-4.5, 1.6, 8.5), Vector3(0, 2.0, 1)],
			["3_abattre", &"abattre", 1.45, Vector3(7.5, 1.8, 6.0), Vector3(0, 1.6, 2.5)],
			["4_semer", &"semer", 2.2, Vector3(5.5, 2.4, 9.5), Vector3(0, 1.4, 3)],
			["5_boire", &"boire", 3.5, Vector3(9, 5.5, 15), Vector3(0, 1.0, -1)],
			["6_racine", &"", 1.5, Vector3(12.8, 1.7, 14.0), Vector3(5, 1.2, 4)]]:
		camera.look_at_from_position(_milieu + fiche[3], _milieu + fiche[4])
		if fiche[1] != &"":
			_boss.call(&"_interrompre")
			_boss.faner_son_jardin()
			_boss.global_position = _milieu
			_boss.call(&"_lancer_attaque", fiche[1])
		await get_tree().create_timer(fiche[2]).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(DOSSIER + fiche[0] + ".jpg", 0.9)
		print("[images] ", fiche[0])


func _appuyer(est_enfonce: bool) -> void:
	var appui := InputEventAction.new()
	appui.action = &"attaquer"
	appui.pressed = est_enfonce
	Input.parse_input_event(appui)


func _patienter(images: int) -> void:
	for i: int in images:
		await get_tree().physics_frame


func _verifier(quoi: String, est_bon: bool) -> void:
	if not est_bon:
		_echecs += 1
	print("[controle] %s %s" % ["ok   " if est_bon else "ÉCHEC", quoi])

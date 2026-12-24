extends Node
## ControleContremaitre : vérifie le combat du Contremaître, dans sa salle.
##
##   1. passé le seuil, la barrière ferme la salle et la scène d'entrée se joue ;
##   2. chaque attaque touche le héros resté devant, et rate celui qui s'écarte ;
##      de loin, sa chaîne le ramène, sauf s'il s'écarte ou se cache derrière un pilier ;
##   3. sa masse casse le pilier qui les sépare : il perd de la vie et reste sonné ;
##   4. laissé libre une minute, il rejoint le héros, l'attaque, et ne se bloque pas ;
##   5. sous la moitié de sa vie il ouvre les coulées, à sa mort elles refroidissent,
##      la barrière se lève, le portail et le coffre arrivent.
##
## LANCER, sans fenêtre et sans son, depuis le dossier du jeu :
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/controle_contremaitre/controle_contremaitre.tscn
## Avec `-- --captures` (en fenêtre, sans `--headless`), il fait seulement les
## images, dans `captures/contremaitre/`, sans le héros : il prendrait la souris.

const ESSAI: PackedScene = preload("res://scenes/outils/essai_brumefer/essai_brumefer.tscn")
const MINE: String = "res://scenes/zones/mine/mine.tscn"
const DOSSIER: String = "res://captures/contremaitre/"

var _heros: Heros = null
var _boss: Contremaitre = null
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
	await _patienter(5)   # la fonderie pose son boss
	for salle: SalleMine in mine.salles():
		salle.queue_free()
	_boss = mine.entree_du_boss().boss()
	for dormeur: Node in get_tree().get_nodes_in_group(&"ennemis"):
		if dormeur != _boss:
			dormeur.queue_free()
	await _patienter(10)
	if est_en_images:
		(jeu.get_node("Interface") as CanvasLayer).visible = false
		await _faire_les_captures(mine)
	else:
		_heros = get_tree().get_first_node_in_group(&"heros") as Heros
		await _patienter(60)
		await _controler_l_entree(mine)
		await _controler_les_attaques()
		await _controler_la_chaine(mine)
		await _controler_les_piliers(mine)
		await _controler_le_combat(mine)
		print("[controle] fini : ", "TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs)
	get_tree().quit(1 if _echecs > 0 else 0)


func _controler_l_entree(mine: Mine) -> void:
	var porte: Vector3 = Mine.FONDERIE + EntreeDuContremaitre.PORTE
	_heros.teleporter(porte + Vector3(0, 0.05, -3), Vector3.FORWARD)
	await _patienter(20)
	_verifier("passé le seuil, la scène commence", _heros.est_en_cinematique and _boss.moment == Boss.Moment.ENTREE)
	await _patienter(60)
	_verifier("la barrière ferme la porte", _est_fermee(porte))
	var images: int = 0
	while _heros.est_en_cinematique and images < 1200:
		await get_tree().physics_frame
		images += 1
	_verifier("puis le combat commence, le héros est libre (%.1f s de scène)" % ((images + 80) / 60.0),
			_boss.moment == Boss.Moment.MARCHE and get_viewport().get_camera_3d().owner == _heros)


# Un mur en travers de la porte ?
func _est_fermee(porte: Vector3) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(porte + Vector3(0, 1, -2), porte + Vector3(0, 1, 2), 1)
	return not get_viewport().world_3d.direct_space_state.intersect_ray(rayon).is_empty()


func _controler_les_attaques() -> void:
	for cas: Array in [[&"coup_de_masse", 3.7, Vector3(5, 0, 0)], [&"balayage", 3.0, Vector3(0, 0, -3.5)]]:
		for s_ecarte: bool in [false, true]:
			await _placer(Mine.FONDERIE, Mine.FONDERIE + Vector3.FORWARD * cas[1])
			_boss.call(&"_lancer_attaque", cas[0])
			await _patienter(88)
			if s_ecarte:
				_heros.teleporter(_heros.global_position + cas[2], Vector3.BACK)
			await _patienter(60)
			var perdus: int = _heros.points_de_vie_max - _heros.points_de_vie
			_verifier("%s : %d PV perdus, héros %s" % [cas[0], perdus, "écarté" if s_ecarte else "resté devant"],
					perdus == 0 if s_ecarte else perdus > 0)
			await _patienter(120)
	# Il suit le héros en levant sa masse : la zone rouge doit tourner avec lui.
	await _placer(Mine.FONDERIE, Mine.FONDERIE + Vector3.FORWARD * 3.7)
	_boss.call(&"_lancer_attaque", &"coup_de_masse")
	await _patienter(20)
	_heros.teleporter(_heros.global_position + Vector3(3, 0, 0), Vector3.BACK)
	await _patienter(75)
	var zone: Vector3 = (_boss.get("_zones")[0] as Node3D).global_position
	var frappe: Vector3 = _boss.global_position + _boss.direction_regard() * Contremaitre.MASSE_DEVANT
	_verifier("la zone rouge est là où il va frapper (%.2f m d'écart, elle a bougé de %.1f m)"
			% [Vector2(zone.x - frappe.x, zone.z - frappe.z).length(), zone.distance_to(Mine.FONDERIE + Vector3.FORWARD * 3.7)],
			Vector2(zone.x - frappe.x, zone.z - frappe.z).length() < 0.1 and _boss.rotation.y != 0.0)
	await _patienter(180)


func _controler_la_chaine(mine: Mine) -> void:
	var pilier: Vector3 = mine.piliers()[0].global_position
	for cas: Array in [
			["resté devant", Mine.FONDERIE, Mine.FONDERIE + Vector3(0, 0, 9), Vector3.ZERO, true],
			["écarté", Mine.FONDERIE, Mine.FONDERIE + Vector3(0, 0, 9), Vector3(2, 0, 0), false],
			["caché derrière un pilier", pilier + Vector3(6, 0, 0), pilier + Vector3(-2.4, 0, 0), Vector3.ZERO, false]]:
		await _placer(cas[1], cas[2])
		_boss.call(&"_lancer_attaque", &"lancer_chaine")
		await _patienter(int(Contremaitre.CHAINE_PART * 60.0) - 8)
		if cas[3] != Vector3.ZERO:
			_heros.teleporter(_heros.global_position + cas[3], cas[1] - cas[2])
		await _patienter(220 if cas[4] else 120)   # le temps ralentit quand le héros est blessé
		# Négatif : il serait passé derrière lui.
		var ecart: float = (_heros.global_position - _boss.global_position).dot((cas[2] - cas[1]).normalized())
		var perdus: int = _heros.points_de_vie_max - _heros.points_de_vie
		_verifier("chaîne : %d PV perdus, à %.1f m de lui, héros %s" % [perdus, ecart, cas[0]],
				perdus > 0 and ecart > 1.8 and ecart < 3.6 if cas[4] else perdus == 0 and ecart > 7.5)
		_verifier("la chaîne est rangée", _boss.get("_chaine") == null)


func _controler_les_piliers(mine: Mine) -> void:
	for cas: Array in [[0, &"coup_de_masse"], [1, &"balayage"]]:
		var pilier: PilierFonderie = mine.piliers()[cas[0]]
		var vers: Vector3 = (pilier.global_position - Mine.FONDERIE).normalized()
		await _placer(pilier.global_position - vers * 3.4, pilier.global_position + vers * 2.4)
		var vie: int = _boss.points_de_vie
		_boss.call(&"_lancer_attaque", cas[1])
		await _patienter(135)
		_verifier("%s : le pilier casse et le héros caché derrière n'a rien" % cas[1],
				pilier.est_casse and _heros.points_de_vie == _heros.points_de_vie_max)
		_verifier("les pierres lui coûtent %d PV et il est sonné" % (vie - _boss.points_de_vie),
				_boss.points_de_vie < vie and _boss.moment == Boss.Moment.A_GENOUX)
		await _patienter(int(Contremaitre.DUREE_SONNE * 60.0) + 30)
		_verifier("puis il se relève", _boss.moment != Boss.Moment.A_GENOUX)


func _controler_le_combat(mine: Mine) -> void:
	_boss.points_de_vie = _boss.points_de_vie_max
	await _placer(Mine.FONDERIE + Vector3(0, 0, -8), Mine.FONDERIE + Vector3(0, 0, 9))
	_boss.commencer_le_combat()
	var attaques: Dictionary = {}
	var au_travail: bool = false
	var plus_loin: float = 0.0
	# Toutes les six secondes le héros s'éloigne de cinq ou neuf mètres, vers le milieu de
	# la salle ou autour : le boss doit le rejoindre.
	for i: int in 60 * 60:
		await get_tree().physics_frame
		_heros.points_de_vie = _heros.points_de_vie_max
		if i % 360 == 0:
			var du_milieu: Vector3 = Mine.FONDERIE - _boss.global_position
			var vers: Vector3 = du_milieu.normalized() if du_milieu.length() > 2.0 else Vector3.RIGHT
			_heros.teleporter(_boss.global_position + vers.rotated(Vector3.UP, 0.6) * (5.0 if i % 720 == 0 else 9.0) + Vector3.UP * 0.02, -vers)
		if i == 60 * 25:
			_boss.set("_demande_phase", true)
		var attaque: bool = _boss.moment == Boss.Moment.ATTAQUE
		if attaque and not au_travail:
			var nom: StringName = _boss.get("_derniere_attaque")
			attaques[nom] = attaques.get(nom, 0) + 1
		au_travail = attaque
		var ecart: Vector3 = _boss.global_position - Mine.FONDERIE
		plus_loin = maxf(plus_loin, maxf(absf(ecart.x), absf(ecart.z)))
	_verifier("en une minute, %s, jamais sorti de la salle (%.1f m du milieu)" % [attaques, plus_loin],
			attaques.size() == 3 and attaques.values().reduce(func(a: int, b: int) -> int: return a + b) >= 8 and plus_loin < Mine.DEMI_FONDERIE)
	_verifier("phase 2 : les coulées sont ouvertes", _boss.phase == 2 and mine.coulees().all(func(c: CouleeMetal) -> bool: return c.est_brulante))
	var coup := Coup.new()
	coup.degats = 9999
	coup.attaquant = _heros
	_boss.recevoir_coup(coup)
	await _patienter(60)
	_verifier("à sa mort, les coulées refroidissent", _boss.est_mort and mine.coulees().all(func(c: CouleeMetal) -> bool: return not c.est_brulante))
	await mine.entree_du_boss().sortie_ouverte
	await _patienter(120)
	var entree: EntreeDuContremaitre = mine.entree_du_boss()
	_verifier("la barrière se lève, le portail et le coffre sont là",
			not _est_fermee(Mine.FONDERIE + EntreeDuContremaitre.PORTE)
			and entree.get_children().any(func(n: Node) -> bool: return n is PortailZone)
			and entree.get_children().any(func(n: Node) -> bool: return n is Coffre))
	_verifier("son coffre garde le Fruit de Givre", entree.get_children().any(
			func(n: Node) -> bool: return n is Coffre and (n as Coffre).fruit_du_donjon == "givre"))
	_verifier("la mine est libérée, Brumefer se rallumera", Partie.donjons_liberes.has(Brumefer.DONJON_A_LIBERER))


# Pose les deux combattants face à face, en pleine forme.
func _placer(place_du_boss: Vector3, place_du_heros: Vector3) -> void:
	_boss.call(&"_interrompre")   # il avait peut-être déjà lancé une attaque
	_boss.attendre_en_coulisse()
	_boss.global_position = place_du_boss
	_heros.teleporter(place_du_heros + Vector3.UP * 0.02, place_du_boss - place_du_heros)
	_boss.cible = _heros
	_boss.set("_attaques_depuis_repos", 0)
	await _patienter(90)
	_heros.points_de_vie = _heros.points_de_vie_max


func _faire_les_captures(mine: Mine) -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	var camera := Camera3D.new()
	camera.fov = 60.0
	add_child(camera)
	camera.make_current()
	var pilier: PilierFonderie = mine.piliers()[0]
	var vers: Vector3 = (pilier.global_position - Mine.FONDERIE).normalized()
	_boss.global_position = pilier.global_position - vers * 3.4
	_boss.rotation.y = atan2(-vers.x, -vers.z)
	camera.look_at_from_position(_boss.global_position - vers * 1.2 + Vector3(5.2, 1.5, 2.2), _boss.global_position + Vector3.UP * 2.0 + vers * 1.3)
	await _attendre(3.0)
	await _image("1_garde")
	_boss.call(&"_lancer_attaque", &"coup_de_masse")
	await _attendre(1.4)
	await _image("2_masse_levee")
	while not pilier.est_casse:
		await get_tree().process_frame
	await _attendre(0.25)
	await _image("3_pilier_touche")
	await _attendre(1.2)
	await _image("4_sonne")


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

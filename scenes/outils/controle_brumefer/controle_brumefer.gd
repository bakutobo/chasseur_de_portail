extends Node
## ControleBrumefer : vérifie tout seul Brumefer et sa mine.
##
## Il lance `essai_brumefer.tscn`, puis pilote le VRAI héros avec les vraies
## commandes (il « appuie » sur avancer et tourne la caméra vers le point
## suivant du navmesh) :
##   1. l'arrivée → le portail de la mine, qui doit nous emmener dans la mine ;
##   2. l'entrée de la mine → le milieu de la fonderie ;
##   3. une chute par chaque brèche du puits : le héros doit revenir au bord ;
##   4. la fonderie → le portail du retour, qui doit nous ramener à Brumefer,
##      devant l'entrée de la mine ;
##   5. la route du fort : le héros force la barrière, elle doit tenir ;
##   6. les trois habitants à qui l'on parle : le forgeron et le marchand de
##      potions ouvrent leur boutique, l'habitante dit sa phrase.
## Un trajet échoue si le héros n'avance presque plus pendant quelques secondes.
##
## LANCER, sans fenêtre et sans son, depuis le dossier du jeu :
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/controle_brumefer/controle_brumefer.tscn
## Ajouter `-- --sprint` pour refaire les trajets en courant, `-- --rallumee`
## pour la ville quand la forge brûle, `-- --marchands` pour l'étape 6 seulement.
##
## Avec `-- --captures` (en fenêtre, sans `--headless`), il fait seulement les
## images, dans `captures/brumefer/`. Le héros y est remplacé par une silhouette
## de 2 m : le vrai prendrait la souris de celui qui travaille à côté.

const ESSAI: PackedScene = preload("res://scenes/outils/essai_brumefer/essai_brumefer.tscn")
const BRUMEFER: String = "res://scenes/zones/brumefer/brumefer.tscn"
const MINE: String = "res://scenes/zones/mine/mine.tscn"
const DOSSIER_DES_CAPTURES: String = "res://captures/brumefer/"

const PAR_SECONDE: float = 60.0
## On passe au point suivant du chemin quand on est à cette distance.
const DISTANCE_ATTEINTE: float = 0.5
## Coincé : moins de tant de mètres parcourus pendant tant d'images.
const PROGRES_MINIMUM: float = 1.0
const IMAGES_SANS_PROGRES: int = 120
const IMAGES_MAX_D_UN_TRAJET: int = 60 * 180
const ATTENTE_MAX: int = 60 * 60

## Les brèches du puits : [où poser le héros, vers où il marche].
const BRECHES: Array[Array] = [
	[Vector3(-13.5, -1.9, -46), Vector3.RIGHT],
	[Vector3(6, -6.9, -59.5), Vector3.BACK],
	[Vector3(13.5, -9.9, -46), Vector3.LEFT],
	[Vector3(0, -12.9, -46), Vector3.RIGHT],
	[Vector3(0, -12.9, -46), Vector3.LEFT],
]

## Les images : [nom, zone, place de la caméra, point regardé, silhouette].
const VUES: Array[Array] = [
	["01_ville_depuis_l_arrivee", BRUMEFER, Vector3(0, 2.9, 54.8), Vector3(0, 6.5, 0), Vector3(0, 0, 50)],
	["02_ville_vue_de_haut", BRUMEFER, Vector3(50, 62, 62), Vector3(0, 4, -10), Vector3(0, 0, 50)],
	["03_ville_forge", BRUMEFER, Vector3(8, 9, 9), Vector3(-10, 7.5, -10), Vector3(-3, 5, -4)],
	["04_ville_route_du_fort", BRUMEFER, Vector3(8, 9, -16), Vector3(32, 6, -17), Vector3(22, 5, -17)],
	["05_ville_entree_de_la_mine", BRUMEFER, Vector3(0, 13.5, -39), Vector3(0, 17, -66), Vector3(0, 10, -48)],
	["06_mine_1_entree", MINE, Vector3(4.5, 4.5, 5.0), Vector3(-0.5, 1.8, -18), Vector3(0, 0, 0)],
	["07_mine_2_puits", MINE, Vector3(-14.5, 5.5, -31), Vector3(4, -9, -52), Vector3(-13.75, -1.2, -41)],
	["08_mine_2_puits_pont", MINE, Vector3(6, -7.5, -31.5), Vector3(-1, -12.5, -52), Vector3(0, -12.6, -41)],
	["09_mine_3_galerie_noire", MINE, Vector3(0.6, -11.4, -66), Vector3(0, -14.8, -84), Vector3(0, -15.2, -74)],
	["10_mine_4_grande_veine", MINE, Vector3(41, -13, -111.5), Vector3(20, -20, -140), Vector3(24, -20, -119)],
	["11_mine_5_fonderie", MINE, Vector3(26, -17, -167.6), Vector3(23.5, -25.5, -186), Vector3(24, -27, -176)],
]

var _jeu: Node = null
var _heros: Heros = null
var _echecs: int = 0
var _est_en_sprint: bool = false


func _ready() -> void:
	_est_en_sprint = "--sprint" in OS.get_cmdline_user_args()
	if "--captures" in OS.get_cmdline_user_args():
		await _faire_les_captures()
	else:
		await _controler()
	get_tree().quit(1 if _echecs > 0 else 0)


func _controler() -> void:
	_jeu = ESSAI.instantiate()
	add_child(_jeu)
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	print("[controle] allure : ", "sprint" if _est_en_sprint else "marche")
	await _attendre_la_zone(&"Brumefer")
	if "--marchands" in OS.get_cmdline_user_args():
		await _parler_a_tous()
		return
	_verifier("l'interface est là", _jeu.get_node("Interface").get_child_count() > 0)
	_verifier("le héros part de DepartHeros", _heros.global_position.distance_to(Vector3(0, 0, 50)) < 1.0)

	# 1. La ville, puis le portail.
	await _marcher_jusqu_a("Brumefer : arrivée → mine", Vector3(0, 10, -70), &"Mine")
	await _attendre_la_zone(&"Mine")
	await _attendre_d_etre_au_sol()
	_verifier("le portail de Brumefer mène à l'entrée de la mine",
			_zone() == &"Mine" and _heros.global_position.distance_to(Vector3.ZERO) < 1.5)

	# 2. Toute la mine, sans ses combats (ils ont leur contrôle : `controle_mine`).
	for salle: SalleMine in (Partie.zone_actuelle as Mine).salles():
		salle.queue_free()
	for dormeur: Node in get_tree().get_nodes_in_group(&"ennemis"):
		dormeur.queue_free()
	(Partie.zone_actuelle as Mine).entree_du_boss().queue_free()
	await _marcher_jusqu_a("Mine : entrée → fonderie", Mine.FONDERIE)

	# 3. Les chutes.
	for breche: Array in BRECHES:
		await _tomber(breche[0], breche[1])

	# 4. Le chemin inverse, depuis la fonderie.
	_heros.teleporter(Mine.FONDERIE + Vector3.UP * 0.1, Vector3.BACK)
	await _attendre_d_etre_au_sol()
	await _marcher_jusqu_a("Mine : fonderie → retour", Vector3(0, 0, 7), &"Brumefer")
	await _attendre_la_zone(&"Brumefer")
	await _attendre_d_etre_au_sol()
	_verifier("le portail du retour ramène devant l'entrée de la mine",
			_zone() == &"Brumefer" and _heros.global_position.distance_to(Vector3(0, 10, -57)) < 1.5)

	# 5. La barrière du fort.
	_heros.teleporter(Vector3(28, 5.1, -17), Vector3.RIGHT)
	await _attendre_d_etre_au_sol()
	await _pousser(Vector3.RIGHT, 180)
	_verifier("la route du fort est bien fermée (héros à x = %.1f)" % _heros.global_position.x,
			_heros.global_position.x > 30.0 and _heros.global_position.x < 33.0)

	# 6. Les habitants à qui l'on parle.
	await _parler_a_tous()

	print("[controle] fini : ", "TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs)


func _parler_a_tous() -> void:
	var trouves: int = 0
	for marchand: MarchandBrumefer in Partie.zone_actuelle.find_children("Marchand", "MarchandBrumefer", true, false):
		trouves += 1
		var habitant: Habitant = marchand.get_parent()
		# Devant lui, à deux mètres et demi, comme un joueur qui vient lui parler.
		var devant: Vector3 = habitant.global_position - habitant.global_basis.z.normalized() * 2.5
		_heros.teleporter(devant + Vector3.UP * 0.1, habitant.global_position - devant)
		await _attendre_d_etre_au_sol()
		await _patienter(20)
		_verifier("%s : le rappel [G] s'affiche" % habitant.name, (marchand.get("_rappel") as Label3D).visible)
		var touche := InputEventAction.new()
		touche.action = &"interagir"
		touche.pressed = true
		Input.parse_input_event(touche)
		await get_tree().process_frame
		await get_tree().process_frame
		if marchand.sorte == Marchand.Sorte.ARMURIER:
			var boutiques: Array = get_tree().root.get_children().filter(func(n: Node) -> bool: return n is Boutique)
			_verifier("%s : sa boutique s'ouvre (« %s »)" % [habitant.name,
					(boutiques[0] as Boutique).titre if boutiques.size() == 1 else "?"], boutiques.size() == 1)
			for boutique: Boutique in boutiques:
				boutique.fermer()
			await get_tree().create_timer(0.6, true, false, true).timeout
			_verifier("%s : la boutique se referme" % habitant.name, not get_tree().paused
					and get_tree().root.get_children().filter(func(n: Node) -> bool: return n is Boutique).is_empty())
		else:
			var bulle: Label3D = marchand.get("_bulle")
			_verifier("%s dit : « %s »" % [habitant.name, bulle.text], bulle.visible and bulle.text != "")
		touche.pressed = false
		Input.parse_input_event(touche)
	_verifier("trois habitants à qui parler", trouves == 3)


# Demande un chemin au navmesh, puis le fait parcourir au héros. Si
# `zone_attendue` est donnée, le trajet finit quand un portail nous y emmène.
func _marcher_jusqu_a(nom: String, but: Vector3, zone_attendue: StringName = &"") -> void:
	var carte: RID = _heros.get_world_3d().navigation_map
	var chemin: PackedVector3Array = NavigationServer3D.map_get_path(carte, _heros.global_position, but, true)
	var longueur: float = 0.0
	for i: int in range(1, chemin.size()):
		longueur += chemin[i - 1].distance_to(chemin[i])
	var est_relie: bool = not chemin.is_empty() and chemin[-1].distance_to(but) < 1.0
	_verifier("%s : le navmesh relie les deux bouts (%.0f m)" % [nom, longueur], est_relie)
	if not est_relie:
		return

	var depart: StringName = _zone()
	var images: int = 0
	var repere: Vector3 = _heros.global_position
	var etape: int = 1
	_avancer(true)
	while etape < chemin.size() and images < IMAGES_MAX_D_UN_TRAJET and _zone() == depart \
			and not _heros.est_en_cinematique:
		var vers: Vector3 = chemin[etape] - _heros.global_position
		vers.y = 0.0
		if vers.length() < DISTANCE_ATTEINTE:
			etape += 1
			continue
		_regarder(vers)
		await get_tree().physics_frame
		images += 1
		if images % IMAGES_SANS_PROGRES == 0:
			if _heros.global_position.distance_to(repere) < PROGRES_MINIMUM:
				break
			repere = _heros.global_position
	_avancer(false)
	if zone_attendue != &"":
		_verifier("%s : le héros entre dans le portail en %.1f s" % [nom, images / PAR_SECONDE],
				_heros.est_en_cinematique or _zone() == zone_attendue)
	else:
		_verifier("%s : arrivé en %.1f s, à %s" % [nom, images / PAR_SECONDE, _heros.global_position.snappedf(0.1)],
				_heros.global_position.distance_to(but) < 1.5)


func _tomber(point: Vector3, sens: Vector3) -> void:
	_heros.teleporter(point, sens)
	await _attendre_d_etre_au_sol()
	var hauteur: float = _heros.global_position.y
	var plus_bas: float = hauteur
	_regarder(sens)
	_avancer(true)
	for _image: int in 420:
		await get_tree().physics_frame
		plus_bas = minf(plus_bas, _heros.global_position.y)
		if plus_bas < hauteur - 3.0:
			_avancer(false)
			# Il a été ramené : il est remonté d'un coup.
			if _heros.global_position.y > plus_bas + 3.0:
				break
	_avancer(false)
	await _attendre_d_etre_au_sol()
	await _patienter(30)
	var ecart: float = absf(_heros.global_position.y - hauteur)
	_verifier("chute depuis %s : descendu à y = %.1f, ramené à %s" % [point, plus_bas, _heros.global_position.snappedf(0.1)],
			plus_bas < -20.0 and ecart < 2.5 and _heros.is_on_floor())


# Avance contre un obstacle en sautant de temps en temps.
func _pousser(sens: Vector3, images: int) -> void:
	_regarder(sens)
	_avancer(true)
	for image: int in images:
		if image % 40 == 0:
			Input.action_press("sauter")
			_heros.set("_temps_depuis_demande_saut", 0.0)
		elif image % 40 == 30:
			Input.action_release("sauter")
		await get_tree().physics_frame
	Input.action_release("sauter")
	_avancer(false)


func _avancer(oui: bool) -> void:
	for action: String in (["bouger_avant", "sprinter"] if _est_en_sprint else ["bouger_avant"]):
		if oui:
			Input.action_press(action)
		else:
			Input.action_release(action)


# La caméra derrière le héros, tournée vers `sens` : « avancer » y mène.
func _regarder(sens: Vector3) -> void:
	_heros.set("_angle_horizontal", atan2(-sens.x, -sens.z))


func _zone() -> StringName:
	return Partie.zone_actuelle.name if Partie.zone_actuelle != null else &""


# Attend que la zone soit là et que son navmesh soit prêt.
func _attendre_la_zone(nom: StringName) -> void:
	for _image: int in ATTENTE_MAX:
		await get_tree().physics_frame
		if _zone() != nom:
			continue
		var region: NavigationRegion3D = Partie.zone_actuelle.get_node("Navigation")
		if region.navigation_mesh.get_polygon_count() > 0 and not region.is_baking():
			await _patienter(10)   # le temps que la carte en tienne compte
			return
	_verifier("la zone %s arrive, avec son navmesh" % nom, false)


func _attendre_d_etre_au_sol() -> void:
	await _patienter(5)
	for _image: int in 300:
		if _heros.is_on_floor() and not _heros.est_en_cinematique:
			return
		await get_tree().physics_frame


func _patienter(images: int) -> void:
	for _image: int in images:
		await get_tree().physics_frame


func _verifier(quoi: String, est_bon: bool) -> void:
	print("[controle] ", "OK     " if est_bon else "ÉCHEC  ", quoi)
	if not est_bon:
		_echecs += 1


func _faire_les_captures() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER_DES_CAPTURES))
	_jeu = ESSAI.instantiate()
	var vrai_heros: Node = _jeu.get_node("Heros")
	_jeu.remove_child(vrai_heros)
	vrai_heros.free()
	add_child(_jeu)
	var silhouette := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.4
	capsule.height = 2.0
	silhouette.mesh = capsule
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.85, 0.3, 0.2)
	silhouette.material_override = matiere
	add_child(silhouette)
	var camera := Camera3D.new()
	camera.fov = 70.0
	camera.far = 600.0
	add_child(camera)
	camera.make_current()
	await _attendre_la_zone(&"Brumefer")
	for vue: Array in VUES:
		var nom_de_zone: StringName = &"Mine" if vue[1] == MINE else &"Brumefer"
		if _zone() != nom_de_zone:
			Partie.changer_zone(vue[1])
			await _attendre_la_zone(nom_de_zone)
		# L'interface seulement sur la première image : c'est ce que voit le joueur.
		(_jeu.get_node("Interface") as CanvasLayer).visible = vue == VUES[0]
		silhouette.global_position = vue[4] + Vector3.UP
		camera.look_at_from_position(vue[2], vue[3])
		await _patienter(40)
		await RenderingServer.frame_post_draw
		var chemin: String = DOSSIER_DES_CAPTURES + vue[0] + ".png"
		var erreur: Error = get_viewport().get_texture().get_image().save_png(chemin)
		_verifier("image " + ProjectSettings.globalize_path(chemin), erreur == OK)

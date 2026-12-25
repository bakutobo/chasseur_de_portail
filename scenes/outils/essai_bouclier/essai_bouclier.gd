extends Node
## EssaiBouclier : le bouclier fatigue-t-il le bras comme prévu (voir `FatigueBouclier`) ?
##
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/essai_bouclier/essai_bouclier.tscn
##
## `-- --essai=regles` (sans option, c'est celui-là) : des coups donnés un par un.
##     Combien le bras en tient, ce que le héros peut faire quand il a cédé, en
##     combien de temps il se repose, et ce qui ne le fatigue pas (la parade, la
##     Charge du Serment, un coup dans le dos).
## `-- --essai=duels` : les vraies créatures attaquent le héros pendant 40 secondes.
##     Il tient son bouclier levé sans arrêt, puis il recommence en le baissant
##     entre deux attaques. Ajouter `--sans-fatigue` pour mesurer comme avant, et
##     `--duel=3` pour un seul duel (0 à 4) : on peut les lancer côte à côte.
## `-- --essai=film --duel=4` : le même duel en plus court, pour le filmer (ajouter
##     `--write-movie film.avi` avant `--path`). Il dit à quelles images couper.
##     `--de-cote` : filmé de côté, pour voir le bras ; seulement bouclier toujours levé.
## `-- --photos=/un/dossier` : (avec une fenêtre) une image de chaque moment des règles.
##
## Le programme répond 1 si une vérification échoue.

const PRINCIPAL: PackedScene = preload("res://scenes/principal/principal.tscn")
const SALLE: String = "res://scenes/zones/salle_test/salle_test.tscn"
const A_ENLEVER: Array[String] = ["Mannequins", "PortailArene", "PortailDonjon", "Fruits"]
const ENNEMIS: String = "res://scenes/ennemis/"

## Les dégâts des vrais coups (voir les fiches des boss).
const COUP_DU_CONTREMAITRE: int = 22
const COMBO_DU_CHEVALIER: Array[int] = [18, 18, 27]
const COUP_D_UNE_OMBRE: int = 10

const DUREE_D_UN_DUEL: float = 40.0
const DUREE_D_UN_DUEL_FILME: float = 13.0
## Le temps que met un joueur à lever le bouclier quand l'ennemi prévient.
const REACTION: float = 0.35
## [nom, les créatures, la phase du boss]
const DUELS: Array[Array] = [
	["Un Garde maudit", ["garde_maudite/garde_maudite"], 0],
	["Un Colosse", ["colosse/colosse"], 0],
	["Un Rôdeur et une Ombre", ["rodeur/rodeur", "ombre_rapide/ombre_rapide"], 0],
	["Le Contremaître", ["contremaitre/contremaitre"], 1],
	["Le Chevalier du Néant", ["chevalier_neant/chevalier_neant"], 1],
]

var _heros: Heros
var _zone: Node3D
var _fatigue: FatigueBouclier
var _echecs: int = 0
var _dossier_photos: String = ""
var _est_sans_fatigue: bool = false
var _un_seul_duel: int = -1
var _est_filme_de_cote: bool = false
var _camera_de_cote: Camera3D = null
var _duree_d_un_duel: float = DUREE_D_UN_DUEL
var _pv_perdus: int = 0
var _bouclier_tenu: bool = false
var _blessures: Array[String] = []


func _ready() -> void:
	Heros.renait_tout_seul = true
	process_mode = Node.PROCESS_MODE_ALWAYS
	seed(7)
	var essai: String = "regles"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--essai="):
			essai = argument.get_slice("=", 1)
		if argument.begins_with("--photos="):
			_dossier_photos = argument.get_slice("=", 1)
		if argument.begins_with("--duel="):
			_un_seul_duel = int(argument.get_slice("=", 1))
		if argument == "--de-cote":
			_est_filme_de_cote = true
		if argument == "--sans-fatigue":
			_est_sans_fatigue = true
	get_viewport().disable_3d = _dossier_photos != "" or essai == "film"
	# Les arrêts sur image durent de vraies secondes, comme les ralentis : pas ici.
	Rythme.force_arret_image = 0.0
	var jeu: Node = PRINCIPAL.instantiate()
	jeu.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(jeu)
	await _patienter(2.0)
	Partie.changer_zone(SALLE)
	await _patienter(2.0)
	_zone = Partie.zone_actuelle
	for nom: String in A_ENLEVER:
		if _zone.has_node(nom):
			_zone.get_node(nom).queue_free()
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	_fatigue = _heros.combat().fatigue_bouclier
	Evenements.heros_blesse.connect(func(coup: Coup) -> void:
		_pv_perdus += coup.degats
		_blessures.append("%s %d" % [coup.nom, coup.degats]))
	if essai == "film":
		_duree_d_un_duel = DUREE_D_UN_DUEL_FILME
		await _essayer_les_duels()
	elif essai == "duels":
		await _essayer_les_duels()
	else:
		await _essayer_les_regles()
	print("[bouclier] fini : ", "TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs)
	get_tree().quit(1 if _echecs > 0 else 0)


# Les ralentis durent de vraies secondes : ici ils ne finiraient jamais.
func _process(_delta: float) -> void:
	Rythme.set("_temps_ralenti", 0.0)


func _physics_process(_delta: float) -> void:
	if _est_sans_fatigue and _fatigue != null:
		_fatigue.oublier()


# --- Les règles, coup par coup -------------------------------------------------------

func _essayer_les_regles() -> void:
	# Trois gros coups : le troisième est encore arrêté, mais le bras cède.
	await _se_preparer()
	await _photographier("1_bras_repose")
	await _frapper(COUP_DU_CONTREMAITRE)
	_verifier(not _fatigue.est_ouvert and _pv_perdus == 0, "le premier gros coup est arrêté (fatigue %.2f)" % _fatigue.fatigue)
	await _patienter(0.03)
	await _photographier("2_premier_coup")
	await _patienter(0.7)
	await _frapper(COUP_DU_CONTREMAITRE)
	_verifier(not _fatigue.est_ouvert and _fatigue.est_presque_a_bout, "au deuxième, le bras tremble (fatigue %.2f)" % _fatigue.fatigue)
	await _patienter(0.4)
	await _photographier("3_bras_tremble")
	await _patienter(0.3)
	await _frapper(COUP_DU_CONTREMAITRE)
	_verifier(_fatigue.est_ouvert and _pv_perdus == COUP_DU_CONTREMAITRE / 2,
			"au troisième, le bras cède et la moitié du coup passe (%d PV)" % _pv_perdus)
	_verifier(not _heros.combat().leve_le_bouclier, "le bouclier retombe, même bouton enfoncé")
	await _patienter(0.1)
	await _photographier("4_bras_cede")
	await _patienter(0.15)
	await _photographier("5_garde_ouverte")

	# Pendant ce temps-là : ni attaque, ni pouvoir. L'esquive revient avant le reste.
	_verifier(not _heros.peut_agir() and not _heros.combat().peut_attaquer, "le bras à bout, il ne peut ni frapper ni lancer un pouvoir")
	_appuyer(&"esquiver", true)
	await _patienter(0.05)
	_appuyer(&"esquiver", false)
	await _patienter(0.03)
	var est_parti_trop_tot: bool = _heros.est_en_esquive
	var attente: float = 0.0
	while not _heros.est_en_esquive and attente < 1.0:
		await get_tree().physics_frame
		attente += 1.0 / 60.0
	await _photographier("6_esquive")
	_verifier(not est_parti_trop_tot and _heros.est_en_esquive and _fatigue.est_ouvert,
			"une esquive demandée trop tôt part dès qu'il a repris ses appuis")

	# Un coup reçu pendant qu'il est ouvert le blesse, et le conseil le dit.
	await _se_preparer()
	for _i: int in 3:
		await _frapper(COUP_DU_CONTREMAITRE)
		await _patienter(0.3)
	_pv_perdus = 0
	var coup: Coup = await _frapper(COUP_D_UNE_OMBRE)
	_verifier(_pv_perdus == COUP_D_UNE_OMBRE, "le coup d'après passe (%d PV perdus)" % _pv_perdus)
	_verifier(NomsDesCoups.conseil(coup) == NomsDesCoups.BRAS_A_BOUT, "et le conseil parle du bras à bout")
	var duree: float = await _attendre_que(func() -> bool: return _heros.combat().leve_le_bouclier)
	_verifier(duree < FatigueBouclier.DUREE_OUVERT, "le bouclier remonte tout seul après une seconde")

	# Le combo entier du Chevalier du Néant, sur un bras reposé.
	await _se_preparer()
	for degats: int in COMBO_DU_CHEVALIER:
		await _frapper(degats)
		await _patienter(0.4)
	_verifier(not _fatigue.est_ouvert and _pv_perdus == 0, "un bras reposé tient les trois coups du Chevalier (fatigue %.2f)" % _fatigue.fatigue)
	var avant: float = _fatigue.fatigue
	await _patienter(2.0)
	_verifier(avant - _fatigue.fatigue < 0.25, "bouclier levé, il se repose à peine (%.2f en 2 s)" % (avant - _fatigue.fatigue))
	_tenir_le_bouclier(false)
	duree = await _attendre_que(func() -> bool: return _fatigue.fatigue <= 0.0)
	_verifier(duree < 2.5, "bouclier baissé, il est comme neuf en %.1f s" % duree)

	# Les petits coups fatiguent peu.
	await _se_preparer()
	for _i: int in 6:
		await _frapper(COUP_D_UNE_OMBRE)
		await _patienter(0.2)
	_verifier(not _fatigue.est_ouvert, "six petits coups de suite ne suffisent pas (fatigue %.2f)" % _fatigue.fatigue)

	# Ce qui ne fatigue pas.
	await _se_preparer()
	_tenir_le_bouclier(false)
	await _patienter(1.0)
	_tenir_le_bouclier(true)
	await _patienter(0.1)
	await _frapper(COUP_DU_CONTREMAITRE)
	_verifier(_fatigue.fatigue == 0.0 and _pv_perdus == 0, "une parade au bon moment ne fatigue pas")
	await _se_preparer()
	_heros.combat().bouclier_impose = true
	for _i: int in 5:
		await _frapper(COUP_DU_CONTREMAITRE)
	_verifier(_fatigue.fatigue == 0.0 and _pv_perdus == 0, "la Charge du Serment ne fatigue pas")
	_heros.combat().bouclier_impose = false
	await _se_preparer()
	await _frapper(COUP_D_UNE_OMBRE, true)
	_verifier(_fatigue.fatigue == 0.0 and _pv_perdus == COUP_D_UNE_OMBRE, "un coup dans le dos blesse, sans fatiguer le bras")

	# Quand il recommence à la porte, tout est oublié.
	await _se_preparer()
	for _i: int in 3:
		await _frapper(COUP_DU_CONTREMAITRE)
	_heros.renaitre(true)
	_verifier(_fatigue.fatigue == 0.0 and not _fatigue.est_ouvert, "à la porte de la salle, son bras est reposé")
	_tenir_le_bouclier(false)


# Le héros en bonne santé, au milieu, le bouclier levé et la garde passée.
func _se_preparer() -> void:
	_tenir_le_bouclier(false)
	await _patienter(1.5)
	_heros.renaitre(true)
	_heros.teleporter(Vector3(0, 0.02, 0), Vector3.FORWARD)
	_tenir_le_bouclier(true)
	await _patienter(1.2)
	_pv_perdus = 0
	_heros.set("_temps_intouchable", 0.0)
	_heros.est_intouchable = false


func _frapper(degats: int, est_dans_le_dos: bool = false) -> Coup:
	var coup := Coup.new()
	coup.degats = degats
	coup.direction = _heros.direction_regard() * (1.0 if est_dans_le_dos else -1.0)
	coup.force_recul = 6.0
	_heros.recevoir_coup(coup)
	await get_tree().physics_frame
	await get_tree().physics_frame
	return coup


# --- Les vraies créatures ---------------------------------------------------------------

func _essayer_les_duels() -> void:
	for duel: Array in DUELS:
		if _un_seul_duel >= 0 and duel != DUELS[_un_seul_duel]:
			continue
		for baisse_le_bouclier: bool in ([false] if _est_filme_de_cote else [false, true]):
			await _un_duel(duel, baisse_le_bouclier)


func _un_duel(duel: Array, baisse_le_bouclier: bool) -> void:
	_tenir_le_bouclier(false)
	_heros.teleporter(Vector3(0, 0.02, 0), Vector3.FORWARD)
	_fatigue.oublier()
	await _patienter(1.0)
	var creatures: Array[Creature] = []
	for nom: String in duel[1]:
		var creature: Creature = (load(ENNEMIS + nom + ".tscn") as PackedScene).instantiate() as Creature
		_zone.add_child(creature)
		creature.points_de_vie = 100000   # une parade blesse : il ne faut pas qu'elle meure
		creature.global_position = Vector3(creatures.size() * 2.0, 0, -4)
		creatures.append(creature)
		var boss: Boss = creature as Boss
		if boss != null:
			boss.cible = _heros
			boss.phase = duel[2]
	_pv_perdus = 0
	_blessures.clear()
	if _duree_d_un_duel == DUREE_D_UN_DUEL_FILME:
		# Le héros cible la créature : la caméra regarde le combat.
		_appuyer(&"cibler", true)
		await _patienter(0.1)
		_appuyer(&"cibler", false)
		get_viewport().disable_3d = false
		print("[bouclier] film : image %d" % Engine.get_frames_drawn())
	var ruptures: int = 0
	var etait_ouvert: bool = false
	var temps: float = 0.0
	var depuis_le_signe: float = 0.0
	while temps < _duree_d_un_duel:
		await get_tree().physics_frame
		var pas: float = get_physics_process_delta_time()
		temps += pas
		_heros.soigner(100000)
		var menace: Creature = null
		for creature: Creature in creatures:
			if _est_menacante(creature):
				menace = creature
		_regarder(menace if menace != null else creatures[0])
		if _est_filme_de_cote:
			_filmer_de_cote(creatures[0], pas)
		depuis_le_signe = depuis_le_signe + pas if menace != null else 0.0
		_tenir_le_bouclier(not baisse_le_bouclier or depuis_le_signe >= REACTION)
		if _fatigue.est_ouvert and not etait_ouvert:
			ruptures += 1
		etait_ouvert = _fatigue.est_ouvert
	print("[bouclier] %-26s bouclier %-28s : %3d PV perdus en %d s, le bras a cédé %d fois%s" % [duel[0],
			"baissé entre deux attaques" if baisse_le_bouclier else "toujours levé", _pv_perdus, _duree_d_un_duel, ruptures,
			"" if _blessures.is_empty() else " (%s)" % ", ".join(_blessures)])
	get_viewport().disable_3d = _duree_d_un_duel == DUREE_D_UN_DUEL_FILME
	for creature: Creature in creatures:
		creature.queue_free()
	await _patienter(0.5)


# Une caméra sur la gauche du héros, du côté du bouclier, qui suit sans à-coups.
func _filmer_de_cote(creature: Node3D, pas: float) -> void:
	var vers: Vector3 = _heros.global_position.direction_to(creature.global_position)
	var gauche: Vector3 = Vector3.UP.cross(vers).normalized()
	var place: Vector3 = _heros.global_position + gauche * 4.6 + vers * 1.2 + Vector3.UP * 1.6
	var regard: Vector3 = _heros.global_position + vers * 1.2 + Vector3.UP * 1.3
	if _camera_de_cote == null:
		_camera_de_cote = Camera3D.new()
		_camera_de_cote.fov = 50.0
		_zone.add_child(_camera_de_cote)
		_camera_de_cote.global_position = place
		_camera_de_cote.make_current()
	_camera_de_cote.global_position = _camera_de_cote.global_position.lerp(place, minf(1.0, 4.0 * pas))
	_camera_de_cote.look_at(regard)


func _est_menacante(creature: Creature) -> bool:
	var boss: Boss = creature as Boss
	if boss != null:
		return boss.moment == Boss.Moment.ATTAQUE
	return creature.etat != Creature.Etat.POURSUITE


func _regarder(creature: Node3D) -> void:
	var vers: Vector3 = creature.global_position - _heros.global_position
	_heros.set("_angle_modele", atan2(-vers.x, -vers.z))
	(_heros.get_node("Modele") as Node3D).rotation.y = atan2(-vers.x, -vers.z)


# --- Outils ------------------------------------------------------------------------------

func _verifier(est_bon: bool, quoi: String) -> void:
	if not est_bon:
		_echecs += 1
	print("[bouclier] ", "bon   " if est_bon else "ÉCHEC ", quoi)


# Deux images, le jeu en pause : comme le joueur le voit, puis de trois quarts
# devant. Entre deux photos, le décor n'est pas dessiné : c'est bien plus rapide.
func _photographier(nom: String) -> void:
	if _dossier_photos == "":
		return
	get_tree().paused = true
	get_viewport().disable_3d = false
	for _i: int in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dossier_photos.path_join(nom + "_jeu.png"))
	var camera := Camera3D.new()
	_zone.add_child(camera)
	camera.fov = 40.0
	var devant: Vector3 = _heros.direction_regard()
	camera.global_position = _heros.global_position + devant * 2.6 + devant.cross(Vector3.UP) * -1.3 + Vector3.UP * 1.5
	camera.look_at(_heros.global_position + Vector3.UP * 1.05)
	camera.make_current()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_dossier_photos.path_join(nom + "_devant.png"))
	_heros.camera().make_current()
	camera.queue_free()
	get_viewport().disable_3d = true
	get_tree().paused = false


# Répond combien de secondes il a fallu attendre (au plus 10).
func _attendre_que(est_vrai: Callable) -> float:
	var temps: float = 0.0
	while not est_vrai.call() and temps < 10.0:
		await get_tree().physics_frame
		temps += 1.0 / 60.0
	return temps


func _tenir_le_bouclier(est_leve: bool) -> void:
	if est_leve != _bouclier_tenu:
		_bouclier_tenu = est_leve
		_appuyer(&"contrer", est_leve)


# Un appui comme celui d'un vrai doigt.
func _appuyer(touche: StringName, est_enfoncee: bool) -> void:
	var appui := InputEventAction.new()
	appui.action = touche
	appui.pressed = est_enfoncee
	Input.parse_input_event(appui)


func _patienter(duree: float) -> void:
	for _i: int in int(duree * 60.0):
		await get_tree().physics_frame

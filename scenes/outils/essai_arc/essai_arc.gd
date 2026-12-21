extends Node
## EssaiArc : essaie l'arc du héros dans le vrai jeu, et dit ce qui marche.
##
## Sans image ni son, en quelques secondes :
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/essai_arc/essai_arc.tscn
## Pour jouer soi-même avec l'arc déjà acheté, dans la salle des mannequins :
##     godot --path . res://scenes/outils/essai_arc/essai_arc.tscn -- --jouer
## Pour filmer (une vingtaine de secondes) :
##     godot --audio-driver Dummy --fixed-fps 30 --write-movie captures/arc.avi --path . res://scenes/outils/essai_arc/essai_arc.tscn -- --film
##
## Il appuie sur les mêmes touches que le joueur. Chaque ligne commence par
## « OK » ou « RATÉ » ; la dernière donne le total.

const SALLE: String = "res://scenes/zones/salle_test/salle_test.tscn"
const RODEUR: PackedScene = preload("res://scenes/ennemis/rodeur/rodeur.tscn")
const ATTENTE_ARC_EN_MAIN: float = 1.0
const ATTENTE_ARC_BANDE: float = 1.4

var _heros: Heros = null
var _arc: ArcHeros = null
var _touches: Array[Coup] = []
var _bons: int = 0
var _rates: int = 0


func _ready() -> void:
	seed(2026)
	add_child((load("res://scenes/principal/principal.tscn") as PackedScene).instantiate())
	Partie.changer_zone(SALLE)
	await _attendre(0.5)
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	_arc = _heros.get_node(^"Modele/Arc")
	if "--jouer" in OS.get_cmdline_user_args():
		Partie.donner_l_arc()
		return
	if "--film" in OS.get_cmdline_user_args():
		await _filmer()
		get_tree().quit()
		return
	Evenements.coup_porte.connect(func(coup: Coup, _cible: Node3D) -> void: _touches.append(coup))
	await _essayer_l_achat()
	await _essayer_les_tirs()
	await _essayer_d_annuler()
	await _essayer_les_fleches()
	await _essayer_une_creature()
	await _essayer_les_autres_armes()
	print("[arc] %d essais réussis, %d ratés" % [_bons, _rates])
	get_tree().quit(1 if _rates > 0 else 0)


func _essayer_l_achat() -> void:
	_appuyer(&"equiper_katana")
	await _attendre(0.2)
	_verifier(_heros.combat().arme.nom == "Poings", "la touche 3 ne donne rien tant que l'arc n'est pas acheté")
	_verifier(not Partie.acheter_l_arc() and Partie.or_ == Partie.OR_DE_DEPART, "pas assez d'or : pas d'arc, pas d'or perdu")
	Partie.gagner_or(Partie.PRIX_ARC)
	_verifier(Partie.acheter_l_arc() and Partie.or_ == Partie.OR_DE_DEPART, "l'arc coûte %d or" % Partie.PRIX_ARC)
	_verifier(Partie.fleches == Partie.FLECHES_MAX, "le carquois est plein à l'achat")
	_appuyer(&"equiper_katana")
	await _attendre(ATTENTE_ARC_EN_MAIN)
	_verifier(_heros.combat().arme.nom == "Arc", "la touche 3 prend l'arc")


func _essayer_les_tirs() -> void:
	var mannequin: Ennemi = _mannequin("MannequinMilieu")
	# À fond, à plusieurs distances, en visant la poitrine.
	for distance: float in [1.2, 6.0, 12.0, 18.0]:
		_placer(mannequin.global_position + Vector3(0, 0.1, distance))
		await _viser(mannequin.global_position + Vector3.UP * 1.2)
		var avant: int = _touches.size()
		await _tirer(ATTENTE_ARC_BANDE)
		await _attendre(0.8)
		_verifier(_touches.size() == avant + 1, "une flèche à fond touche à %.1f m (%s)" % [distance, _dire_le_coup()])
		await _attendre(3.0)
	# Un clic rapide : une flèche faible, qui ne fait pas sursauter.
	_placer(mannequin.global_position + Vector3(0, 0.1, 6.0))
	await _viser(mannequin.global_position + Vector3.UP * 1.2)
	var avant_le_clic: int = _touches.size()
	await _tirer(0.05)
	await _attendre(1.5)
	_verifier(_touches.size() == avant_le_clic + 1 and _touches.back().est_sans_reaction,
			"un clic rapide tire une flèche faible (%s)" % _dire_le_coup())
	# Sur l'ennemi ciblé, sans viser soi-même.
	_appuyer(&"cibler")
	await _attendre(0.6)
	var avant_la_cible: int = _touches.size()
	await _tirer(ATTENTE_ARC_BANDE)
	await _attendre(0.8)
	_verifier(_heros.cible_verrouillee() != null and _touches.size() == avant_la_cible + 1,
			"la flèche va vers l'ennemi ciblé (%s)" % _dire_le_coup())
	if _heros.cible_verrouillee() != null:
		_appuyer(&"cibler")
	await _attendre(0.3)


func _essayer_d_annuler() -> void:
	for action: StringName in [&"contrer", &"esquiver"]:
		var fleches: int = Partie.fleches
		_presser(&"attaquer", true)
		await _attendre(1.0)
		_verifier(_arc.vise and Vector2(_heros.velocity.x, _heros.velocity.z).length() < 2.2, "il vise")
		_presser(action, true)
		await _attendre(0.15)
		_presser(action, false)
		_presser(&"attaquer", false)
		await _attendre(0.2)
		_verifier(not _arc.vise and Partie.fleches == fleches, "« %s » annule le tir sans perdre de flèche" % action)
		await _attendre(1.2)
	# En visant, il marche lentement et reste tourné vers sa cible.
	_presser(&"attaquer", true)
	await _attendre(0.8)
	for action: StringName in [&"bouger_avant", &"bouger_arriere", &"bouger_gauche", &"bouger_droite"]:
		_presser(action, true)
		await _attendre(0.5)
		var vitesse: float = Vector2(_heros.velocity.x, _heros.velocity.z).length()
		var ecart: float = rad_to_deg(_heros.direction_regard().angle_to(_arc.direction_de_visee()))
		_verifier(vitesse > 1.5 and vitesse < 2.3 and ecart < 8.0,
				"%s en visant : %.1f m/s, à %.0f° de la cible" % [action, vitesse, ecart])
		_presser(action, false)
	_heros.combat().annuler_attaque()
	_presser(&"attaquer", false)
	await _attendre(0.5)


func _essayer_les_fleches() -> void:
	# Une flèche dans le mur se plante, et se ramasse si elle est intacte.
	for vieille: Node in get_tree().get_nodes_in_group(Fleche.GROUPE):
		vieille.queue_free()
	_placer(Vector3(-14, 0.1, 6))
	await _viser(Vector3(-19.5, 1.4, 6))
	var plantees: int = 0
	var fleches: int = Partie.fleches
	for _tir: int in 6:
		await _tirer(ATTENTE_ARC_BANDE)
		await _attendre(0.5)
	plantees = get_tree().get_nodes_in_group(Fleche.GROUPE).size()
	_verifier(plantees == 6 and Partie.fleches == fleches - 6, "6 flèches tirées, 6 plantées dans le mur")
	for fleche: Fleche in get_tree().get_nodes_in_group(Fleche.GROUPE):
		_verifier(absf(fleche.global_position.x + 17.3) < 0.2, "plantée à x = %.2f, y = %.2f" % [
				fleche.global_position.x, fleche.global_position.y])
		break
	_placer(Vector3(-18.7, 0.1, 6))
	await _attendre(0.5)
	var ramassees: int = Partie.fleches - (fleches - 6)
	_verifier(ramassees > 0 and ramassees <= 6, "%d flèches ramassées sur 6 (les autres sont cassées)" % ramassees)
	# Plus de flèches : plus de tir. Un retour en ville remplit le carquois.
	while Partie.fleches > 0:
		Partie.utiliser_une_fleche()
	_placer(Vector3(0, 0.1, 6))
	_presser(&"attaquer", true)
	await _attendre(0.5)
	_verifier(not _arc.vise, "carquois vide : il ne tire pas")
	_presser(&"attaquer", false)
	Partie.remplir_le_carquois()


func _essayer_une_creature() -> void:
	var rodeur: Ennemi = RODEUR.instantiate()
	Partie.zone_actuelle.add_child(rodeur)
	rodeur.global_position = Vector3(-6, 0.2, -13)
	_placer(Vector3(-6, 0.1, 6))
	await _attendre(0.2)
	_ciblage()._changer_de_cible(rodeur)
	var depart: float = rodeur.global_position.distance_to(_heros.global_position)
	var tirs: int = 0
	while not rodeur.est_mort and tirs < 12:
		tirs += 1
		await _tirer(ATTENTE_ARC_BANDE)
		await _attendre(0.3)
		if is_instance_valid(rodeur) and not rodeur.est_mort:
			print("[arc]    le rôdeur est à %.1f m (départ %.1f), il lui reste %d PV" % [
					rodeur.global_position.distance_to(_heros.global_position), depart, rodeur.points_de_vie])
		_heros.soigner(100)
	_verifier(rodeur.est_mort, "le rôdeur est tombé après %d tirs" % tirs)
	await _attendre(1.0)


func _essayer_les_autres_armes() -> void:
	_appuyer(&"equiper_dague")
	await _attendre(1.2)
	_verifier(_heros.combat().arme.nom == "Epee" and _arc.visee == 0.0, "la touche 2 reprend l'épée")
	var mannequin: Ennemi = _mannequin("MannequinMilieu")
	_placer(mannequin.global_position + Vector3(0, 0.1, 1.5))
	await _attendre(0.2)
	var avant: int = _touches.size()
	_appuyer(&"attaquer")
	await _attendre(0.8)
	_verifier(_touches.size() > avant, "l'épée frappe toujours")
	for _tour: int in 3:
		_appuyer(&"equiper_arme_suivante")
		await _attendre(0.1)
	_verifier(_heros.combat().arme.nom == "Epee", "trois fois « arme suivante » : on a fait le tour")


# --- Le film -----------------------------------------------------------------

func _filmer() -> void:
	Partie.donner_l_arc()
	# Les socles des fruits passeraient devant la caméra.
	Partie.zone_actuelle.get_node("Fruits").queue_free()
	var mannequin: Ennemi = _mannequin("MannequinMilieu")
	_placer(Vector3(0, 0.1, 6))
	# 1. De près : il prend l'arc, tire deux fois, puis range l'arc.
	var camera := Camera3D.new()
	camera.fov = 45.0
	add_child(camera)
	camera.global_position = _heros.global_position + Vector3(3.0, 1.6, -2.4)
	camera.look_at(_heros.global_position + Vector3(0, 1.1, -0.2))
	camera.make_current()
	_ciblage()._changer_de_cible(mannequin)
	await _attendre(0.8)
	_appuyer(&"equiper_katana")
	await _attendre(1.6)
	await _tirer(1.7)
	await _attendre(0.4)
	camera.global_position = _heros.global_position + Vector3(-2.6, 1.7, -2.6)
	camera.look_at(_heros.global_position + Vector3(0, 1.2, -0.2))
	await _tirer(1.7)
	await _attendre(1.2)
	# 2. La vue du joueur : il court, vise en marchant, puis trois rôdeurs arrivent.
	_ciblage()._changer_de_cible(null)
	_heros._camera.make_current()
	_placer(Vector3(0, 0.1, 12))
	_presser(&"bouger_avant", true)
	await _attendre(1.2)
	_presser(&"bouger_avant", false)
	_presser(&"bouger_droite", true)
	_presser(&"attaquer", true)
	await _attendre(1.6)
	_presser(&"bouger_droite", false)
	_presser(&"attaquer", false)
	await _attendre(0.8)
	var rodeurs: Array[Ennemi] = []
	for i: int in 3:
		var rodeur: Ennemi = RODEUR.instantiate()
		Partie.zone_actuelle.add_child(rodeur)
		rodeur.global_position = Vector3(-7.0 + i * 1.5, 0.2, -12.0 - i * 2.0)
		rodeurs.append(rodeur)
	_placer(Vector3(-6, 0.1, 10))
	for rodeur: Ennemi in rodeurs:
		if is_instance_valid(rodeur) and not rodeur.est_mort:
			_ciblage()._changer_de_cible(rodeur)
			await _tirer(1.3)
			await _attendre(0.45)
	await _attendre(1.0)
	# 3. Un ennemi trop près : il range l'arc et reprend l'épée.
	_appuyer(&"equiper_dague")
	await _attendre(1.6)


func _ciblage() -> Ciblage:
	return _heros.get_node(^"Ciblage") as Ciblage


# --- Petits outils -----------------------------------------------------------

func _mannequin(nom: String) -> Ennemi:
	return Partie.zone_actuelle.get_node("Mannequins/" + nom) as Ennemi


func _placer(ou: Vector3) -> void:
	_heros.teleporter(ou, Vector3.FORWARD)


# Tourne la caméra jusqu'à ce que `point` soit au milieu de l'écran.
func _viser(point: Vector3) -> void:
	_presser(&"attaquer", true)
	await _attendre(0.5)
	for _essai: int in 40:
		var camera: Camera3D = get_viewport().get_camera_3d()
		var locale: Vector3 = camera.global_basis.inverse() * (point - camera.project_ray_origin(
				get_viewport().get_visible_rect().size * 0.5))
		_heros._angle_horizontal -= atan2(locale.x, -locale.z)
		_heros._angle_vertical += atan2(locale.y, -locale.z)
		await get_tree().physics_frame
		await get_tree().process_frame
	_heros.combat().annuler_attaque()
	_presser(&"attaquer", false)
	await _attendre(0.6)


func _tirer(duree: float) -> void:
	_presser(&"attaquer", true)
	await _attendre(duree)
	_presser(&"attaquer", false)
	await _attendre(0.1)


func _dire_le_coup() -> String:
	if _touches.is_empty():
		return "aucun coup"
	var coup: Coup = _touches.back()
	return "%d dégâts%s" % [coup.degats, ", à la tête" if coup.est_critique else ""]


func _verifier(est_vrai: bool, quoi: String) -> void:
	if est_vrai:
		_bons += 1
	else:
		_rates += 1
	print("[arc] %s : %s" % ["OK  " if est_vrai else "RATÉ", quoi])


func _attendre(duree: float) -> void:
	await get_tree().create_timer(duree, false, true).timeout


func _appuyer(action: StringName) -> void:
	_presser(action, true)
	_presser(action, false)


func _presser(action: StringName, appuye: bool) -> void:
	var evenement := InputEventAction.new()
	evenement.action = action
	evenement.pressed = appuye
	Input.parse_input_event(evenement)

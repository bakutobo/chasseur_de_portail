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
	Heros.renait_tout_seul = true   # sans l'écran de défaite
	seed(2026)
	add_child((load("res://scenes/principal/principal.tscn") as PackedScene).instantiate())
	Partie.changer_zone(SALLE)
	await _attendre(0.5)
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	_arc = _heros.get_node(^"Modele/Arc")
	if "--jouer" in OS.get_cmdline_user_args():
		Partie.donner_l_arc()
		return
	# Les socles des fruits sont sur le chemin du héros et de la caméra.
	Partie.zone_actuelle.get_node("Fruits").queue_free()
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
	# À fond, à plusieurs distances. On vise plus haut, de la chute de la flèche.
	for distance: float in [1.2, 6.0, 12.0, 18.0, 22.0]:
		_placer(mannequin.global_position + Vector3(0, 0.1, distance))
		await _viser(mannequin.global_position + Vector3.UP * (1.2 + ArcHeros.chute(distance, 1.0)))
		var avant: int = _touches.size()
		await _tirer(ATTENTE_ARC_BANDE)
		await _attendre(1.2)
		_verifier(_touches.size() == avant + 1, "une flèche à fond touche à %.1f m, en visant %.1f m plus haut (%s)" % [
				distance, ArcHeros.chute(distance, 1.0), _dire_le_coup()])
		await _attendre(3.0)
	# Sans viser plus haut, elle retombe avant : le jeu ne corrige rien.
	_placer(mannequin.global_position + Vector3(0, 0.1, 18.0))
	await _viser(mannequin.global_position + Vector3.UP * 1.2)
	var avant_trop_bas: int = _touches.size()
	for vieille: Node in get_tree().get_nodes_in_group(Fleche.GROUPE):
		vieille.queue_free()
	_presser(&"attaquer", true)
	await _attendre(ATTENTE_ARC_BANDE)
	var prevue: Vector3 = (_arc.courbe_prevue()["points"] as PackedVector3Array)[-1]
	_presser(&"attaquer", false)
	await _attendre(1.3)
	for fleche: Fleche in get_tree().get_nodes_in_group(Fleche.GROUPE):
		var pointe: Vector3 = fleche.global_position \
				- fleche.global_basis.z * (Fleche.LONGUEUR - Fleche.ENFONCEE_DANS_LE_DECOR)
		_verifier(pointe.distance_to(prevue) < 0.25, "la flèche arrive à %.2f m du bout de la courbe affichée" %
				pointe.distance_to(prevue))
	_verifier(_touches.size() == avant_trop_bas, "à 18 m, viser droit sur le mannequin ne le touche pas")
	await _essayer_le_bon_moment(mannequin)
	# Un clic rapide : une flèche faible, qui ne fait pas sursauter.
	_placer(mannequin.global_position + Vector3(0, 0.1, 6.0))
	await _viser(mannequin.global_position + Vector3.UP * (1.2 + ArcHeros.chute(6.0, ArcHeros.TENSION_MINIMALE)))
	var avant_le_clic: int = _touches.size()
	await _tirer(0.05)
	await _attendre(1.5)
	_verifier(_touches.size() == avant_le_clic + 1 and _touches.back().est_sans_reaction,
			"un clic rapide tire une flèche faible (%s)" % _dire_le_coup())
	# Sur un ennemi ciblé : le viseur se met sur lui, mais c'est à nous de le monter.
	for monte: bool in [false, true]:
		_placer(mannequin.global_position + Vector3(0, 0.1, 16.0))
		_ciblage()._changer_de_cible(mannequin)
		await _attendre(0.6)
		var avant_la_cible: int = _touches.size()
		var annonce: bool = await _tirer_sur_la_cible(ATTENTE_ARC_BANDE, monte)
		await _attendre(1.2)
		_verifier(annonce == monte, "la courbe %s" % ("devient verte sur l'ennemi" if monte else "s'arrête avant l'ennemi"))
		_verifier(_touches.size() == avant_la_cible + (1 if monte else 0), "ennemi ciblé à 16 m, viseur %s" % (
				"monté : touché (%s)" % _dire_le_coup() if monte else "laissé sur lui : raté"))
		_ciblage()._changer_de_cible(null)
		await _attendre(0.3)


# Lâcher pile quand l'arc arrive à fond, puis le garder trop longtemps.
func _essayer_le_bon_moment(mannequin: Ennemi) -> void:
	var parfaits: Array[int] = [0]
	Evenements.tir_parfait.connect(func() -> void: parfaits[0] += 1)
	_placer(mannequin.global_position + Vector3(0, 0.1, 6.0))
	await _viser(mannequin.global_position + Vector3.UP * (1.2 + ArcHeros.chute(6.0, 1.0)))
	_presser(&"attaquer", true)
	while not _arc.est_au_moment_parfait():
		await get_tree().physics_frame
	_presser(&"attaquer", false)
	await _attendre(1.0)
	_verifier(parfaits[0] == 1, "lâcher au bon moment donne un tir parfait (%s)" % _dire_le_coup())
	_presser(&"attaquer", true)
	await _attendre(ATTENTE_ARC_BANDE + 1.0)
	var au_debut: float = _arc.tremblement()
	await _attendre(3.5)
	var a_la_fin: float = _arc.tremblement()
	_presser(&"attaquer", false)
	await _attendre(1.0)
	_verifier(au_debut == 0.0 and a_la_fin >= ArcHeros.TREMBLEMENT_MAX and parfaits[0] == 1,
			"l'arc tenu trop longtemps fait trembler le bras (%.1f°), et le tir n'est plus parfait" % rad_to_deg(a_la_fin))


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
		await _tirer_sur_la_cible(ATTENTE_ARC_BANDE)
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
	var mannequin: Ennemi = _mannequin("MannequinMilieu")
	_placer(Vector3(0, 0.1, 6))
	# 1. De près : il prend l'arc et tire.
	var camera := Camera3D.new()
	camera.fov = 45.0
	add_child(camera)
	camera.global_position = _heros.global_position + Vector3(3.0, 1.6, -2.4)
	camera.look_at(_heros.global_position + Vector3(0, 1.1, -0.2))
	camera.make_current()
	var viseur: Control = find_child("ViseurArc", true, false)
	viseur.hide()
	_ciblage()._changer_de_cible(mannequin)
	await _attendre(0.8)
	_appuyer(&"equiper_katana")
	await _attendre(1.6)
	await _tirer(1.7)
	await _attendre(0.4)
	# 2. De profil, de loin : on voit la courbe de la flèche.
	_placer(Vector3(0, 0.1, 10))
	camera.fov = 66.0
	camera.global_position = Vector3(8.6, 2.6, 2.0)
	camera.look_at(Vector3(0, 1.8, 2.0))
	for monte: bool in [false, true]:
		_ciblage()._changer_de_cible(mannequin)
		await _tirer_sur_la_cible(ATTENTE_ARC_BANDE, monte)
		await _attendre(1.6)
	_ciblage()._changer_de_cible(null)
	# 3. La vue du joueur : trop bas, puis la courbe sur le mannequin.
	_heros.camera().make_current()
	viseur.show()
	for monte: bool in [false, true]:
		_ciblage()._changer_de_cible(mannequin)
		await _tirer_sur_la_cible(3.0 if monte else 2.2, monte)
		await _attendre(1.3)
	_ciblage()._changer_de_cible(null)
	# Il passe d'un mannequin à l'autre : rouge, vert, rouge...
	_placer(Vector3(0, 0.1, 6))
	_presser(&"attaquer", true)
	await _attendre(0.6)
	for image: int in 150:
		var x: float = -3.6 + 7.2 * smoothstep(0.0, 150.0, image)
		_rapprocher_le_viseur(Vector3(x, 1.1 + ArcHeros.chute(12.0, 1.0), -6.0), 0.15)
		await get_tree().physics_frame
	_presser(&"attaquer", false)
	await _attendre(0.8)
	# Un rôdeur arrive : il faut le suivre et remonter le viseur.
	var rodeur: Ennemi = RODEUR.instantiate()
	Partie.zone_actuelle.add_child(rodeur)
	rodeur.global_position = Vector3(-7, 0.2, -12)
	_placer(Vector3(-6, 0.1, 9))
	_ciblage()._changer_de_cible(rodeur)
	await _tirer_sur_la_cible(ATTENTE_ARC_BANDE)
	await _attendre(0.9)
	_ciblage()._changer_de_cible(null)
	# Il tient l'arc trop longtemps : le viseur tremble.
	_presser(&"attaquer", true)
	await _attendre(4.0)
	_presser(&"attaquer", false)
	await _attendre(0.8)
	# 4. Un ennemi trop près : il range l'arc et reprend l'épée.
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
		_rapprocher_le_viseur(point, 1.0)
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


# Comme un joueur : il garde le viseur sur l'ennemi ciblé, monté de la chute.
# Répond vrai si la courbe arrivait sur une créature au moment de lâcher.
func _tirer_sur_la_cible(duree: float, monte: bool = true) -> bool:
	_presser(&"attaquer", true)
	await _attendre(0.5)
	for _image: int in roundi((duree - 0.5) * Engine.physics_ticks_per_second):
		var cible: Ennemi = _heros.cible_verrouillee()
		if monte and cible != null:
			var distance: float = cible.global_position.distance_to(_heros.global_position)
			_rapprocher_le_viseur(_heros.point_de_la_cible() + Vector3.UP * ArcHeros.chute(distance, 1.0), 0.2)
		await get_tree().physics_frame
	var arrive_sur_un_ennemi: bool = _arc.courbe_prevue()["touche"] is Ennemi
	_presser(&"attaquer", false)
	await _attendre(0.1)
	return arrive_sur_un_ennemi


func _rapprocher_le_viseur(point: Vector3, part: float) -> void:
	var camera: Camera3D = _heros.camera()
	var locale: Vector3 = camera.global_basis.inverse() * (point - camera.project_ray_origin(
			get_viewport().get_visible_rect().size * 0.5))
	_heros._tourner_camera(-atan2(locale.x, -locale.z) * part, atan2(locale.y, -locale.z) * part)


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

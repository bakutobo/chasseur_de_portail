extends Node
## ControlePortes : vérifie le voyage d'une ville à l'autre par leurs portes.
##
## Il lance le vrai jeu et pilote le vrai héros, dans les deux sens :
##   1. à l'arrivée, la phrase « [G] Choisir où aller » n'est pas là ;
##   2. le héros marche jusqu'à la porte : elle s'affiche ;
##   3. G ouvre la fenêtre, la ville où l'on est ne se choisit pas, Échap ferme ;
##   4. G puis Entrée : on part, et on arrive à la porte de l'autre ville.
##
## LANCER, sans fenêtre et sans son, depuis le dossier du jeu :
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/controle_portes/controle_portes.tscn
##
## Avec `-- --captures` (en fenêtre, sans `--headless`), il fait seulement les
## images, dans `captures/portes/`, sans le héros : il prendrait la souris.

const PRINCIPAL: PackedScene = preload("res://scenes/principal/principal.tscn")
const DOSSIER: String = "res://captures/portes/"
const IMAGES_MAX: int = 60 * 60

## Les voyages : [ville de départ, ville d'arrivée, son `DepartHeros`].
const VOYAGES: Array[Array] = [
	["VilleAccueil", "Brumefer", Vector3(0, 0, 50)],
	["Brumefer", "VilleAccueil", Vector3(0, 0, 25)],
	["VilleAccueil", "Vertombre", Vector3(0, 0, 50)],   # le bourg, vu une deuxième fois
	["Vertombre", "Brumefer", Vector3(0, 0, 50)],
]
## Les images : [nom, ville, place de la caméra, point regardé, fenêtre ouverte].
const VUES: Array[Array] = [
	["bourg_porte", "VilleAccueil", Vector3(0.8, 2.4, 21.5), Vector3(0, 2.6, 29.6), false],
	["bourg_choix", "VilleAccueil", Vector3(0.8, 2.4, 21.5), Vector3(0, 2.6, 29.6), true],
	["brumefer_porte", "Brumefer", Vector3(0.8, 2.4, 49.5), Vector3(0, 2.8, 57.8), false],
	["brumefer_choix", "Brumefer", Vector3(0.8, 2.4, 49.5), Vector3(0, 2.8, 57.8), true],
	["vertombre_porte", "Vertombre", Vector3(0.8, 2.4, 49.5), Vector3(0, 2.8, 57.8), false],
	["vertombre_choix", "Vertombre", Vector3(0.8, 2.4, 49.5), Vector3(0, 2.8, 57.8), true],
]

var _heros: Heros = null
var _echecs: int = 0


func _ready() -> void:
	if "--captures" in OS.get_cmdline_user_args():
		await _faire_les_captures()
	else:
		await _controler()
	get_tree().quit(1 if _echecs > 0 else 0)


func _controler() -> void:
	# Le portail du bourg a déjà surgi : pas de tempête pendant l'essai.
	Partie.portail_de_la_ville_a_surgi = true
	add_child(PRINCIPAL.instantiate())
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	await _attendre(func() -> bool: return _ville() == "VilleAccueil")
	for voyage: Array in VOYAGES:
		await _voyager(voyage[0], voyage[1], voyage[2])
	print("[controle] fini : ", "TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs)


func _voyager(depart: String, arrivee: String, point_d_arrivee: Vector3) -> void:
	var porte := Partie.zone_actuelle.get_node("PorteDeVille") as PorteDeVille
	var rappel: Label3D = porte.get("_rappel")
	await _patienter(60)
	_verifier("%s : pas de phrase à l'arrivée" % depart, not rappel.visible)
	_verifier("%s : aucun objet sans sa matière (il serait blanc)" % depart, _objets_blancs() == 0,
			"%d objets blancs" % _objets_blancs())
	_verifier("%s : le héros peut bouger" % depart, not _heros.est_en_cinematique)

	# Demi-tour : la porte est dans son dos.
	Input.action_press(&"bouger_avant")
	await _attendre(func() -> bool:
		_heros.regarder_vers(porte.global_position + Vector3.UP * 1.5, 1.0)
		return rappel.visible, 60 * 10)
	Input.action_release(&"bouger_avant")
	_verifier("%s : la phrase s'affiche à %.1f m de la porte" % [depart,
			_heros.global_position.distance_to(porte.global_position)], rappel.visible)

	await _appuyer(&"interagir")
	var fenetre: ChoixDeVille = _fenetre()
	_verifier("%s : la fenêtre s'ouvre, le jeu attend" % depart, fenetre != null and get_tree().paused)
	if fenetre == null:
		return
	var ici := fenetre.find_child(depart, true, false) as Button
	var la_bas := fenetre.find_child(arrivee, true, false) as Button
	_verifier("%s : « Tu es ici » ne se choisit pas" % depart, ici.disabled and not la_bas.disabled)
	var choisie: Control = get_viewport().gui_get_focus_owner()
	_verifier("%s : une autre ville est choisie d'avance" % depart, choisie != null and choisie != ici
			and String(choisie.name) in Sauvegarde.VILLES)
	await _appuyer(&"ui_cancel")
	_verifier("%s : Échap ferme, on reste" % depart, _fenetre() == null and not get_tree().paused
			and _ville() == depart and rappel.visible)

	await _appuyer(&"interagir")
	await _choisir(arrivee)
	await _appuyer(&"ui_accept")
	_verifier("%s : Entrée lance le voyage" % depart, _fenetre() == null and _heros.est_en_cinematique)
	await _attendre(func() -> bool: return _ville() == arrivee and not _heros.est_en_cinematique)
	_verifier("%s → %s : arrivé à la porte" % [depart, arrivee], _ville() == arrivee
			and _heros.global_position.distance_to(point_d_arrivee) < 1.0, str(_heros.global_position))
	await _attendre(func() -> bool: return _voiles() == 0, 60 * 5)
	_verifier("%s → %s : l'écran noir s'en va" % [depart, arrivee], _voiles() == 0)


func _faire_les_captures() -> void:
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	for vue: Array in VUES:
		var zone: Node3D = (load(Sauvegarde.VILLES[vue[1]]) as PackedScene).instantiate() as Node3D
		add_child(zone)
		Partie.zone_actuelle = zone
		var camera := Camera3D.new()
		camera.fov = 70.0
		zone.add_child(camera)
		camera.look_at_from_position(vue[2], vue[3])
		camera.make_current()
		(zone.get_node("PorteDeVille").get("_rappel") as Label3D).visible = not vue[4]
		await get_tree().create_timer(2.5).timeout
		var fenetre: ChoixDeVille = null
		if vue[4]:
			fenetre = ChoixDeVille.new()
			get_tree().root.add_child(fenetre)
			await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg(DOSSIER + String(vue[0]) + ".jpg", 0.9)
		print("[images] ", vue[0])
		if fenetre != null:
			fenetre.fermer()
		Partie.zone_actuelle = null
		zone.queue_free()
		await get_tree().process_frame


# --- Petits outils ------------------------------------------------------------

func _ville() -> String:
	return String(Partie.zone_actuelle.name) if Partie.zone_actuelle != null else ""


func _fenetre() -> ChoixDeVille:
	for noeud: Node in get_tree().root.get_children():
		if noeud is ChoixDeVille and not noeud.is_queued_for_deletion():
			return noeud as ChoixDeVille
	return null


# Les petits objets qu'on peut pousser, dessinés sans aucune matière.
func _objets_blancs() -> int:
	var blancs: int = 0
	for objet: Node in get_tree().get_nodes_in_group(&"objets_physiques"):
		var maillage: Mesh = (objet.get_node("Dessin") as MeshInstance3D).mesh
		for i: int in maillage.get_surface_count():
			if maillage.surface_get_material(i) == null:
				blancs += 1
				break
	return blancs


func _voiles() -> int:
	return get_tree().root.get_children().filter(func(n: Node) -> bool: return n is VoileDeVoyage).size()


# Descend dans la liste, avec la flèche du bas, jusqu'à la ville voulue.
func _choisir(ville: String) -> void:
	for i: int in Sauvegarde.VILLES.size():
		var choisie: Control = get_viewport().gui_get_focus_owner()
		if choisie != null and choisie.name == ville:
			break
		await _appuyer(&"ui_down")
	var enfin: Control = get_viewport().gui_get_focus_owner()
	_verifier("la flèche du bas mène à %s" % ville, enfin != null and enfin.name == ville)


# Une vraie pression : la touche descend, puis remonte.
func _appuyer(action: StringName) -> void:
	for est_enfoncee: bool in [true, false]:
		var touche := InputEventAction.new()
		touche.action = action
		touche.pressed = est_enfoncee
		Input.parse_input_event(touche)
		for i: int in 3:
			await get_tree().process_frame


func _attendre(condition: Callable, images_max: int = IMAGES_MAX) -> void:
	for i: int in images_max:
		if condition.call():
			return
		await get_tree().physics_frame


func _patienter(images: int) -> void:
	for i: int in images:
		await get_tree().physics_frame


func _verifier(quoi: String, est_bon: bool, detail: String = "") -> void:
	if not est_bon:
		_echecs += 1
	print("[controle] %s %s%s" % ["ok   " if est_bon else "ÉCHEC", quoi,
			"" if est_bon or detail == "" else "  (%s)" % detail])

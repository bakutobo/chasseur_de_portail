extends "res://scenes/outils/captures_rapport/studio.gd"
## CapturesRapport : les captures du rapport de stage.
##
##     godot --audio-driver Dummy --fixed-fps 60 --disable-vsync --resolution 640x360 --path . \
##         res://scenes/outils/captures_rapport/captures_rapport.tscn -- --sortie=C:/dossier --serie=village1
##
## `--serie=` : une des fonctions `serie_...` ci-dessous. `--essai` : petites images rapides.
## `--zone=ville|brumefer|chateau|mine --vues=x,y,z,x,y,z,champ;...` : des vues libres, pour chercher un cadre.

const ZONES: Dictionary = {"ville": VILLE, "brumefer": BRUMEFER, "chateau": CHATEAU, "mine": MINE}

var _options: Dictionary = {}


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.contains("="):
			_options[argument.get_slice("=", 0).trim_prefix("--")] = argument.substr(argument.find("=") + 1)
	est_un_essai = "--essai" in OS.get_cmdline_user_args()
	if _options.has("vues"):
		await _vues_libres()
	else:
		await call("serie_" + _options["serie"])
	fermer()


func _vues_libres() -> void:
	await ouvrir(ZONES[_options["zone"]])
	garder_les_details_au_loin()
	heros.visible = false
	var numero: int = 0
	for vue: String in (_options["vues"] as String).split(";"):
		var n: PackedFloat64Array = vue.split_floats(",")
		cadrer(Vector3(n[0], n[1], n[2]), Vector3(n[3], n[4], n[5]), n[6] if n.size() > 6 else 60.0)
		await attendre(0.6)
		await photo("vue_%s_%02d" % [_options["zone"], numero], 15)
		numero += 1


# --- Les lieux -------------------------------------------------------------------

func _tenir(place: Vector3, regard: Vector3) -> void:
	heros.visible = true
	heros.teleporter(place, regard)
	await attendre(0.8)


func serie_village1() -> void:
	await ouvrir(VILLE)
	garder_les_details_au_loin()
	heros.visible = false
	cadrer(Vector3(15.5, 16.5, 31), Vector3(-4, 6, -14), 58)
	await photo("01_village1_plan_large")
	cadrer(Vector3(31, 25, 60), Vector3(-2, 7, -14), 48)
	await photo("01_village1_plan_large_b")
	cadrer(Vector3(-13.5, 14, 34), Vector3(4, 7, -14), 55)
	await photo("01_village1_plan_large_c")
	cadrer(Vector3(0, 6, -28.5), Vector3(0, 2.6, 10), 60)
	await photo("01_village1_depuis_la_ville_haute")
	cadrer(Vector3(0.6, 2.0, 27.5), Vector3(-0.6, 4.0, 0), 62)
	await photo("02_village1_rue")
	cadrer(Vector3(4.2, 1.6, 21.5), Vector3(-9, 2.6, 13.5), 58)
	await photo("02_village1_rue_b")
	await _tenir(Vector3(1.6, 0.1, 21.0), Vector3(-0.35, 0, -1))
	cadrer(Vector3(2.9, 1.95, 24.4), Vector3(-0.6, 2.2, 8), 58)
	await photo("03_village1_heros")
	montrer_l_interface(true)
	cadrer_comme_le_joueur()
	await photo("03_village1_heros_interface")


func serie_village2() -> void:
	await ouvrir(BRUMEFER)
	garder_les_details_au_loin()
	heros.visible = false
	cadrer(Vector3(-15, 19, 60), Vector3(3, 9, -12), 52)
	await photo("04_village2_plan_large")
	cadrer(Vector3(1.5, 14.5, -41.5), Vector3(-0.5, 7.5, 0), 58)
	await photo("04_village2_plan_large_b")
	cadrer(Vector3(1.5, 2.0, 50.0), Vector3(-1.0, 5.5, 5), 60)
	await photo("05_village2_rue")
	cadrer(Vector3(-3.5, 1.7, 32.0), Vector3(-11.5, 2.4, 45.0), 58)
	await photo("05_village2_rue_b")
	await _tenir(Vector3(0.6, 0.1, 26.5), Vector3(0, 0, -1))
	cadrer(Vector3(1.9, 1.5, 30.0), Vector3(-0.6, 3.6, 8), 58)
	await photo("06_village2_heros")
	await _tenir(Vector3(0.9, 10.1, -47.0), Vector3(-0.05, 0, -1))
	cadrer(Vector3(2.3, 11.5, -42.8), Vector3(-0.3, 13.0, -66), 58)
	await photo("06_village2_heros_b")
	cadrer(Vector3(1.0, 11.9, -44.5), Vector3(0, 15.5, -66), 62)
	heros.visible = false
	await photo("12_mine_entree")


func serie_chateau() -> void:
	await ouvrir(CHATEAU)
	garder_les_details_au_loin()
	heros.visible = false
	await attendre(4.0)   # Le nuage de poussière de l'arrivée retombe.
	cadrer(Vector3(-29, 4.0, 47), Vector3(0, 13, -8), 58)
	await photo("07_chateau_plan_large")
	await _tenir(Vector3(-0.6, 0.1, 33.0), Vector3(0.1, 0, -1))
	cadrer(Vector3(-3.0, 1.0, 39.5), Vector3(3.0, 9.5, 0), 58)
	await photo("07_chateau_plan_large_b")
	heros.visible = false
	cadrer(Vector3(-3.6, 0.5, 10.5), Vector3(1.2, 13.0, -6), 74)
	await photo("08_chateau_contre_plongee")
	cadrer(Vector3(7.5, 0.6, -6.5), Vector3(-3, 13.0, -31), 72)
	await photo("08_chateau_contre_plongee_b")
	await _tenir(Vector3(0.3, 0.3, 9.0), Vector3(0, 0, -1))
	cadrer(Vector3(1.6, 1.6, 14.2), Vector3(-0.2, 4.4, -2), 60)
	await photo("09_chateau_entree")
	await _tenir(Vector3(0.0, 6.5, -75.0), Vector3(0, 0, -1))
	cadrer(Vector3(1.5, 7.9, -70.0), Vector3(-0.8, 8.7, -92), 62)
	await photo("10_chateau_couloir")
	heros.visible = false
	cadrer(Vector3(-2.8, 7.3, -69.5), Vector3(1.5, 9.0, -92), 62)
	await photo("10_chateau_couloir_b")
	cadrer(Vector3(0.0, 2.4, -33.5), Vector3(0, 6.5, -62), 66)
	await photo("11_chateau_grand_hall")


func serie_mine() -> void:
	await ouvrir(MINE)
	garder_les_details_au_loin()
	await _tenir(Vector3(0.4, -15.0, -74.0), Vector3(0, 0, -1))
	cadrer(Vector3(0.9, -13.2, -69.5), Vector3(-0.3, -14.4, -86), 60)
	await photo("13_mine_galerie")
	await _tenir(Vector3(24.3, -18.9, -99.5), Vector3(0, 0, -1))
	cadrer(Vector3(24.9, -16.8, -94.2), Vector3(23.8, -18.4, -112), 60)
	await photo("13_mine_galerie_b")
	await _tenir(Vector3(0.2, -12.4, -39.5), Vector3(0, 0, -1))
	cadrer(Vector3(1.1, -10.2, -34.0), Vector3(-0.3, -13.0, -56), 62)
	await photo("13_mine_galerie_c")
	await _tenir(Vector3(24.0, -19.9, -118.5), Vector3(0, 0, -1))
	cadrer(Vector3(25.2, -17.8, -113.0), Vector3(23.4, -18.6, -140), 64)
	await photo("13_mine_grande_veine")


## Écrit où sont les feux, les habitants et les animaux (pour placer les photos).
func serie_reperes() -> void:
	await ouvrir(ZONES[_options["zone"]])
	for noeud: Node in Partie.zone_actuelle.find_children("*", "", true, false):
		var nom: String = noeud.name
		if noeud is Node3D and (noeud is OmniLight3D or noeud is Habitant or noeud is Cheval or noeud is Poule or noeud is Fruit
				or nom.begins_with("Brasero") or nom.begins_with("Enclume") or nom.begins_with("Rayon")):
			print("[repere] %s %s %.1v" % [nom if not noeud is OmniLight3D else "lumiere/" + noeud.get_parent().name,
					noeud.get_class(), (noeud as Node3D).global_position])


# --- Les personnages -------------------------------------------------------------

func tenir(action: StringName, est_appuye: bool) -> void:
	var evenement := InputEventAction.new()
	evenement.action = action
	evenement.pressed = est_appuye
	Input.parse_input_event(evenement)


## Cadre le héros de près. `cote` : où est la caméra autour de lui (x = sa droite, z = derrière lui).
func _autour_du_heros(cote: Vector3, visee: Vector3, champ: float, net: float = 0.0) -> void:
	var base := Basis.looking_at(heros.direction_regard(), Vector3.UP)
	cadrer(heros.global_position + base * cote, heros.global_position + base * visee, champ, net)


func _habitant(nom: String) -> Node3D:
	return Partie.zone_actuelle.find_child(nom, true, false) as Node3D


func _portrait(nom: String, qui: Node3D, distance: float, hauteur: float, angle: float, champ: float, vise: float) -> void:
	var devant: Vector3 = (-qui.global_basis.z).rotated(Vector3.UP, deg_to_rad(angle))
	cadrer(qui.global_position + devant * distance + Vector3.UP * hauteur, qui.global_position + Vector3.UP * vise,
			champ, distance + 1.2)
	await photo(nom, 25)


func serie_heros() -> void:
	await ouvrir(VILLE)
	garder_les_details_au_loin()
	await _tenir(Vector3(-2.6, 0.1, 13.0), Vector3(0.15, 0, 1))
	cadrer(Vector3(-2.0, 1.45, 17.0), Vector3(-1.75, 1.25, 13.0), 36, 6.0, 0.03)
	await photo("14_chevalier_face")
	cadrer(Vector3(-3.6, 1.0, 16.2), Vector3(-2.2, 1.2, 13.0), 38, 6.0, 0.03)
	await photo("14_chevalier_face_b")
	_autour_du_heros(Vector3(-0.5, 1.6, -1.7), Vector3(0.12, 1.6, 0), 36, 3.0)
	await photo("14_chevalier_face_gros_plan")
	await _tenir(Vector3(-1.4, 0.1, 9.5), Vector3(0.12, 0, -1))
	cadrer(Vector3(-0.1, 1.7, 13.2), Vector3(-0.7, 1.75, 9.0), 42, 8.0, 0.03)
	await photo("15_chevalier_dos")
	# Il traverse la place en courant.
	await _tenir(Vector3(-7.5, 0.1, 5.2), Vector3(1, 0, 0))
	Input.action_press(&"bouger_avant")
	Input.action_press(&"sprinter")
	await attendre(0.75)
	await rafale("16_chevalier_course", 9, 4, _autour_du_heros.bind(Vector3(2.7, 0.9, -2.4), Vector3(0, 1.05, -0.3), 44, 7.0))
	Input.action_release(&"bouger_avant")
	Input.action_release(&"sprinter")


func serie_habitants() -> void:
	await ouvrir(VILLE)
	garder_les_details_au_loin()
	heros.visible = false
	heros.teleporter(Vector3(0, 0.1, 38), Vector3(0, 0, -1))
	await _portrait("17_paysans", _habitant("PaysanGrandRue"), 3.0, 1.5, 30, 42, 1.25)
	await _portrait("17_paysans_b", _habitant("PaysanneFontaine"), 3.0, 1.5, -30, 42, 1.25)
	var a: Node3D = _habitant("CommereA")
	var b: Node3D = _habitant("CommereB")
	var milieu: Vector3 = (a.global_position + b.global_position) / 2.0
	var travers: Vector3 = (b.global_position - a.global_position).cross(Vector3.UP).normalized()
	for sens: float in [1.0, -1.0]:
		cadrer(milieu + travers * 3.3 * sens + Vector3.UP * 1.5, milieu + Vector3.UP * 1.2, 44, 4.6)
		await photo("17_paysans_commeres_%s" % ("a" if sens > 0 else "b"), 25)
	cadrer(Vector3(8.6, 1.7, 17.4), Vector3(6.0, 1.45, 14.4), 50)
	await photo("17_paysans_marchande", 25)
	cadrer(Vector3(-20.7, 1.6, 2.5), Vector3(-19.8, 1.15, 0.0), 50)
	await rafale("18_forgeron", 14, 5)
	cadrer(Vector3(21.6, 1.75, -2.1), Vector3(25.0, 1.4, -2.7), 48)
	await photo("19_animaux_cheval", 25)
	cadrer(Vector3(20.6, 1.8, -1.2), Vector3(25.0, 1.4, -4.0), 52)
	await photo("19_animaux_chevaux", 25)
	var poules: Array[Node] = Partie.zone_actuelle.find_children("Poule*", "", true, false)
	for i: int in 3:
		var place: Vector3 = (poules[i * 2] as Node3D).global_position
		cadrer(place + Vector3(0.9, 0.5, 1.7), place + Vector3.UP * 0.25, 46, 3.0)
		await photo("19_animaux_poules_%d" % i, 25)


# --- Les monstres et le boss ----------------------------------------------------

func _modele(genre: String) -> String:
	return "res://scenes/ennemis/%s/%s.tscn" % [genre, genre]


## Pose une créature, attend qu'elle soit entière, puis l'arrête à sa place.
func _creature(genre: String, place: Vector3, vers: Vector3) -> Creature:
	var creature: Creature = poser(_modele(genre), place, vers, false) as Creature
	await attendre(1.4)
	creature._changer_etat(Creature.Etat.POURSUITE)
	creature.set_physics_process(false)
	creature.global_position = place
	creature.rotation.y = atan2(-(vers - place).x, -(vers - place).z)
	creature._jouer(&"repos")
	return creature


## Une créature devant le décor : deux distances, au repos puis en menace.
func _portrait_de_monstre(nom: String, genre: String, place: Vector3, face: Vector3, taille: float, angle: float = 0.42) -> void:
	var creature: Creature = await _creature(genre, place, place + face)
	await attendre(0.7)
	var cote: Vector3 = face.normalized().rotated(Vector3.UP, angle)
	cadrer(place + cote * taille * 1.75 + Vector3.UP * taille * 0.55, place + Vector3.UP * taille * 0.52, 44, taille * 2.6)
	await photo(nom, 25)
	creature._changer_etat(Creature.Etat.PREPARATION)
	await rafale(nom + "_menace", 3, 12)
	creature.queue_free()
	await attendre(0.2)


func serie_monstres_chateau() -> void:
	await ouvrir(CHATEAU)
	garder_les_details_au_loin()
	heros.visible = false
	await _portrait_de_monstre("20_monstre_rodeur", "rodeur", Vector3(-9.3, 0, -50.5), Vector3(0.2, 0, 1), 1.8, -0.5)
	await _portrait_de_monstre("21_monstre_ombre_rapide", "ombre_rapide", Vector3(-9.3, 0, -50.5), Vector3(0.2, 0, 1), 1.8, 0.45)
	await _portrait_de_monstre("22_monstre_colosse", "colosse", Vector3(-1.5, 6.4, -85.0), Vector3(0.2, 0, 1), 2.7, -0.4)
	await _portrait_de_monstre("23_monstre_mage", "mage_neant", Vector3(-4.0, 6.4, -84.0), Vector3(0.3, 0, 1), 2.1, 0.42)
	await _portrait_de_monstre("24_monstre_garde", "garde_maudite", Vector3(-1.5, 6.4, -85.0), Vector3(0.2, 0, 1), 2.1, -0.5)


func serie_monstres_mine() -> void:
	await ouvrir(MINE)
	garder_les_details_au_loin()
	heros.visible = false
	await _portrait_de_monstre("25_monstre_piocheur", "piocheur", Vector3(0.0, 0, -9.0), Vector3(-0.2, 0, 1), 2.0)
	await _portrait_de_monstre("26_monstre_porte_lanterne", "porte_lanterne", Vector3(24.0, -20.0, -121.0), Vector3(0.2, 0, 1), 2.6)


func _devant_le_boss() -> Boss:
	await ouvrir(CHATEAU)
	garder_les_details_au_loin()
	heros.teleporter(Vector3(0.0, 0.2, -145.0), Vector3.FORWARD)
	await attendre(0.5)
	var chateau: Chateau = Partie.zone_actuelle as Chateau
	Partie.cinematique_du_boss_vue = true
	var entree: EntreeDuBoss = chateau.get_node("EntreeDuBoss") as EntreeDuBoss
	if not entree.est_en_cours:
		chateau._on_seuil_du_trone_franchi(heros)
	await attendre(1.5)
	entree._passer()
	while entree.est_en_cours:
		await get_tree().process_frame
	montrer_l_interface(false)
	heros.est_intouchable = true
	return get_tree().get_first_node_in_group(&"ennemis") as Boss


func serie_boss() -> void:
	var boss: Boss = await _devant_le_boss()
	boss.set_physics_process(false)
	boss.global_position = Vector3(0.9, 0, -171.6)
	boss.rotation.y = PI + 0.25
	boss.jouer_un_geste(&"repos")
	await _tenir(Vector3(-2.2, 0.1, -169.6), Vector3(0.85, 0, -0.5))
	cadrer(Vector3(-1.2, 0.8, -162.8), Vector3(-0.3, 2.9, -171.0), 52)
	await photo("27_boss_plan_large")
	cadrer(Vector3(-3.6, 1.4, -164.6), Vector3(-0.4, 2.3, -171.0), 50)
	await photo("27_boss_plan_large_b")
	heros.visible = false
	boss.global_position = Vector3(-3.4, 0, -170.6)
	boss.rotation.y = PI
	cadrer(Vector3(-1.9, 2.0, -165.8), Vector3(-3.3, 2.4, -170.6), 46)
	await photo("27_boss_portrait")
	boss.jouer_un_geste(&"rugissement")
	await rafale("27_boss_rugit", 6, 12)


# --- Les combats -----------------------------------------------------------------

func _comme_le_joueur() -> void:
	cadrer_comme_le_joueur()


## Un coup d'épée : dans la galerie avec l'interface, puis dans le grand hall.
func serie_combat_epee() -> void:
	await ouvrir(CHATEAU)
	garder_les_details_au_loin()
	for essai: int in 2:
		var ici: Vector3 = Vector3(-1.2, 6.4, -83.3) if essai == 0 else Vector3(-9.2, 0, -50.2)
		await _tenir(ici + Vector3.UP * 0.1, Vector3(0.5, 0, -1) if essai == 0 else Vector3(0, 0, -1))
		heros.est_intouchable = true
		var a: Creature = await _creature("rodeur", ici + Vector3(-0.1, 0, -1.9), ici)
		var b: Creature = await _creature("rodeur", ici + (Vector3(2.4, 0, -4.0) if essai == 0 else Vector3(1.3, 0, -4.6)), ici)
		var c: Creature = await _creature("ombre_rapide", ici + (Vector3(-2.6, 0, -4.4) if essai == 0 else Vector3(-1.4, 0, -4.2)), ici)
		a._changer_etat(Creature.Etat.PREPARATION)
		b._changer_etat(Creature.Etat.PREPARATION)
		montrer_l_interface(essai == 0)
		var nom: String = "28_combat_epee_" + ("interface" if essai == 0 else "cine")
		if essai == 1:
			cadrer(ici + Vector3(-1.9, 1.15, 1.7), ici + Vector3(0.25, 1.1, -1.3), 54)
		for coup: int in 2:
			appuyer(&"attaquer")
			await rafale("%s_%d" % [nom, coup], 14, 2, _comme_le_joueur if essai == 0 else Callable())
		for creature: Creature in [a, b, c]:
			if is_instance_valid(creature):
				creature.queue_free()
		await attendre(1.0)


func serie_combat_esquive() -> void:
	await ouvrir(MINE)
	garder_les_details_au_loin()
	heros.est_intouchable = true
	for essai: int in 2:
		await _tenir(Vector3(24.0, -19.9, -118.0), Vector3(0, 0, -1))
		heros.est_intouchable = true
		var a: Creature = await _creature("piocheur", Vector3(24.1, -20, -120.0), heros.global_position)
		var b: Creature = await _creature("piocheur", Vector3(27.0, -20, -122.5), heros.global_position)
		var c: Creature = await _creature("porte_lanterne", Vector3(21.5, -20, -124.5), heros.global_position)
		a._changer_etat(Creature.Etat.PREPARATION)
		await attendre(0.55)
		montrer_l_interface(essai == 0)
		if essai == 1:
			cadrer(Vector3(21.6, -18.9, -115.0), Vector3(24.6, -19.1, -119.2), 58)
		Input.action_press(&"bouger_droite")
		await get_tree().physics_frame
		appuyer(&"esquiver")
		a._changer_etat(Creature.Etat.ATTAQUE)
		a._jouer(&"attaque")
		await rafale("29_combat_esquive_%s" % ("interface" if essai == 0 else "cine"), 14, 3, _comme_le_joueur if essai == 0 else Callable())
		Input.action_release(&"bouger_droite")
		for creature: Creature in [a, b, c]:
			creature.queue_free()
		await attendre(1.0)


func serie_combat_boss() -> void:
	var boss: Boss = await _devant_le_boss()
	for essai: int in 3:
		boss.set_physics_process(false)
		boss.global_position = Vector3(0, 0, -168.0)
		await _tenir(Vector3(0.2, 0.1, -163.8), Vector3(0.5, 0, -1) if essai == 0 else Vector3(0, 0, -1))
		heros.est_intouchable = true
		boss.look_at(Vector3(heros.global_position.x, 0, heros.global_position.z), Vector3.UP)
		montrer_l_interface(essai == 0)
		if essai == 1:
			cadrer(Vector3(4.6, 1.2, -161.4), Vector3(-0.3, 1.9, -166.6), 60)
		elif essai == 2:
			cadrer(Vector3(-4.9, 0.8, -163.4), Vector3(0.4, 2.0, -166.4), 62)
		boss.set_physics_process(true)
		boss._lancer_attaque(&"balayage")
		var nom: String = "30_combat_boss_" + ["interface", "cine", "cine_b"][essai]
		await attendre(0.35)
		appuyer(&"attaquer")
		await rafale(nom, 20, 4, _comme_le_joueur if essai == 0 else Callable())
		await attendre(1.2)


func serie_combat_arc() -> void:
	Partie.possede_l_arc = true
	Partie.fleches = 20
	await ouvrir(CHATEAU)
	garder_les_details_au_loin()
	heros.combat().equiper(2)
	await _tenir(Vector3(1.0, 0.1, -20.0), Vector3(0, 0, -1))
	var a: Creature = await _creature("colosse", Vector3(-0.6, 0, -27.0), heros.global_position)
	a._changer_etat(Creature.Etat.PREPARATION)
	tenir(&"attaquer", true)
	Input.action_press(&"attaquer")
	await attendre(1.3)
	cadrer(Vector3(2.7, 1.55, -18.4), Vector3(0.1, 1.45, -23.5), 52)
	await photo("31_combat_arc", 25)
	cadrer(Vector3(-1.1, 1.3, -22.6), Vector3(1.1, 1.4, -19.9), 50, 4.5)
	await photo("31_combat_arc_b", 25)
	cadrer(Vector3(2.4, 1.6, -18.6), Vector3(0.2, 1.5, -23.5), 54)
	tenir(&"attaquer", false)
	Input.action_release(&"attaquer")
	await rafale("31_combat_arc_tir", 10, 2)


# --- Les objets, la magie, le menu -----------------------------------------------

func serie_objets() -> void:
	Partie.fruits_trouves.assign(["seuil", "echo", "braise", "ronce", "serment"])
	await ouvrir(VILLE)
	garder_les_details_au_loin()
	var autels: Node3D = Partie.zone_actuelle.get_node("AutelsDesFruits") as Node3D
	var fruits: Array[Node] = autels.find_children("*", "", true, false).filter(func(n: Node) -> bool: return n is Fruit)
	heros.visible = false
	var milieu: Vector3 = Vector3.ZERO
	for fruit: Fruit in fruits:
		print("[repere] fruit ", fruit.pouvoir, " ", fruit.global_position, " dans autels ", fruit.position)
		milieu += fruit.global_position / fruits.size()
	for vue: Array in [["33_objets_fruits", Vector3(0, 1.8, 6.2), 33], ["33_objets_fruits_b", Vector3(0, 2.4, 4.2), 44], ["33_objets_fruits_c", Vector3(0.5, 1.6, 8.0), 28]]:
		cadrer(autels.global_position + autels.global_basis * (vue[1] as Vector3), milieu + Vector3.UP * 0.95, vue[2])
		await photo(vue[0])
	for fruit: Fruit in fruits:
		var la: Vector3 = fruit.global_position + Vector3.UP * 1.25
		var vers: Vector3 = (milieu + autels.global_basis.z * 3.0 - fruit.global_position).normalized()
		cadrer(la + vers * 1.5 + Vector3.UP * 0.25, la, 36, 2.2)
		await photo("33_objets_fruit_" + str(fruit.pouvoir), 25)
	await _tenir(Vector3(-2.6, 0.1, 13.0), Vector3(0.15, 0, 1))
	tenir(&"contrer", true)
	Input.action_press(&"contrer")
	await attendre(0.12)
	_autour_du_heros(Vector3(-0.7, 1.35, -2.3), Vector3(0.0, 1.15, 0), 44, 4.0)
	await rafale("32_objets_epee_bouclier", 5, 6)
	tenir(&"contrer", false)
	Input.action_release(&"contrer")
	await attendre(5.0)
	_autour_du_heros(Vector3(0.9, 1.45, 1.7), Vector3(0.05, 1.0, 0), 44, 3.4)
	await photo("32_objets_bouclier_dos")
	_autour_du_heros(Vector3(1.5, 0.8, -1.5), Vector3(0.3, 0.7, -0.1), 40, 3.0)
	await photo("32_objets_epee")


func serie_magie() -> void:
	await ouvrir(VILLE)
	garder_les_details_au_loin()
	await _tenir(Vector3(-0.8, 0.1, 5.4), Vector3(0.12, 0, -1))
	cadrer(Vector3(1.6, 0.6, 9.2), Vector3(-0.1, 2.5, 0), 58)
	await photo("34_magie_portail")
	cadrer(Vector3(-2.4, 1.2, 8.2), Vector3(0.3, 2.2, 0), 58)
	await photo("34_magie_portail_b")


func serie_pouvoir() -> void:
	await ouvrir(CHATEAU)
	garder_les_details_au_loin()
	heros.pouvoirs().manger("braise")
	for essai: int in 2:
		await _tenir(Vector3(0.0, 0.1, -20.0), Vector3(0, 0, -1))
		heros.est_intouchable = true
		var betes: Array[Creature] = []
		for ou: Vector3 in [Vector3(-2.6, 0, -22.4), Vector3(2.6, 0, -22.6), Vector3(0.3, 0, -24.0)]:
			betes.append(await _creature("rodeur", ou, heros.global_position))
		heros.pouvoirs().remplir_la_jauge()
		if essai == 0:
			cadrer(Vector3(1.9, 1.2, -15.4), Vector3(-0.1, 1.6, -21.0), 56)
		else:
			cadrer(Vector3(-2.6, 1.2, -17.8), Vector3(0.3, 1.3, -21.0), 50)
		appuyer(&"ultime" if essai == 0 else &"pouvoir")
		await rafale("35_magie_braise_" + ("ultime" if essai == 0 else "lame"), 14, 3)
		if essai == 1:
			appuyer(&"attaquer")
			await rafale("35_magie_braise_lame_coup", 12, 2)
		for bete: Creature in betes:
			if is_instance_valid(bete):
				bete.queue_free()
		await attendre(2.5)


## Le vrai écran titre. La sauvegarde est seulement lue.
func serie_titre() -> void:
	dossier = _options["sortie"]
	DirAccess.make_dir_recursive_absolute(dossier)
	_laisser_le_clavier_et_la_souris()
	_fabriquer_l_appareil()
	_regler_au_plus_haut()
	get_viewport().disable_3d = true
	camera.queue_free()
	image.own_world_3d = true
	image.add_child((load("res://scenes/titre/titre.tscn") as PackedScene).instantiate())
	filmer(true)
	await attendre(3.0)
	await photo("36_menu_titre")


## En plus des autres : le modèle du Contremaître, dont le combat n'est pas encore dans le jeu.
func serie_contremaitre() -> void:
	await ouvrir(MINE)
	garder_les_details_au_loin()
	heros.visible = false
	var modele: Node3D = (load("res://assets/modeles/monstres/contremaitre.glb") as PackedScene).instantiate() as Node3D
	Partie.zone_actuelle.add_child(modele)
	modele.global_position = (Partie.zone_actuelle.find_child("BossSol", true, false) as Node3D).global_position
	print("[repere] contremaitre ", modele.global_position)
	var lecteur: AnimationPlayer = modele.find_children("*", "AnimationPlayer", true, false)[0]
	var ici: Vector3 = modele.global_position
	for vue: Array in [["bonus_contremaitre_a", Vector3(1.6, 1.1, 3.9), 0.35], ["bonus_contremaitre_b", Vector3(2.4, 1.0, 3.6), 0.6],
			["bonus_contremaitre_c", Vector3(-2.0, 1.0, 3.7), 0.2], ["bonus_contremaitre_d", Vector3(-2.0, 1.0, 3.7), 0.85]]:
		lecteur.play(&"coup_de_masse")
		lecteur.seek(lecteur.current_animation_length * (vue[2] as float), true)
		lecteur.pause()
		cadrer(ici + (vue[1] as Vector3), ici + Vector3.UP * 1.5, 48)
		await photo(vue[0])

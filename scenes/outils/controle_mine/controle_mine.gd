extends Node
## ControleMine : un héros piloté traverse toute la mine en se battant.
##
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/controle_mine/controle_mine.tscn -- --mine
##
## Il vérifie :
##   - le navmesh de l'entrée à la fonderie ;
##   - dans chaque salle : les barrières tombent, personne n'apparaît dans son
##     dos ni contre lui, tout le monde est battu, les barrières se relèvent ;
##   - une créature poussée dans le vide remonte au bord et se bat encore ;
##   - le héros qui tombe pendant un combat y revient ;
##   - le portail du retour ramène à Brumefer.
## Options, après `--` : `--graine=7` (le hasard des combats).
## Le programme répond 1 si un contrôle échoue.

const ESSAI: PackedScene = preload("res://scenes/outils/essai_brumefer/essai_brumefer.tscn")
const PAR_SECONDE: float = 60.0
const DUREE_MAX: float = 150.0
const PORTEE: float = 2.1
const ECART_ENTRE_APPUIS: float = 0.12

var _heros: Heros
var _mine: Mine
var _echecs: int = 0
var _chutes_du_heros: int = 0
var _morts: int = 0
var _pv_perdus: int = 0
var _vues: Dictionary = {}
var _surprises: PackedStringArray = []
var _fonce: bool = false


func _ready() -> void:
	Heros.renait_tout_seul = true   # sans l'écran de défaite
	seed(7)
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--graine="):
			seed(argument.trim_prefix("--graine=").to_int())
	add_child(ESSAI.instantiate())
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	Evenements.heros_mort.connect(func() -> void: _morts += 1)
	Evenements.heros_blesse.connect(func(coup: Coup) -> void: _pv_perdus += coup.degats)
	for i: int in 600:
		await get_tree().physics_frame
		if Partie.zone_actuelle is Mine and not (Partie.zone_actuelle.get_node("Navigation") as NavigationRegion3D).is_baking() \
				and not _heros.est_en_cinematique:
			break
	_mine = Partie.zone_actuelle as Mine
	if _mine == null:
		_verifier(false, "la mine est chargée (lancer avec `-- --mine`)")
		get_tree().quit(1)
		return
	await _images(20)
	_heros.combat().equiper(1)
	var chemin: PackedVector3Array = _chemin_vers(Mine.FONDERIE)
	_verifier(not chemin.is_empty() and chemin[-1].distance_to(Mine.FONDERIE) < 1.0, "le navmesh va de l'entrée à la fonderie")

	for salle: SalleMine in _mine.salles():
		await _faire_la_salle(salle)
	_mine.entree_du_boss().queue_free()   # son combat a son contrôle : `controle_contremaitre`
	await _marcher_jusqu_a(Mine.FONDERIE, 60.0)
	_verifier(_heros.global_position.distance_to(Mine.FONDERIE) < 2.0, "il arrive au milieu de la fonderie")
	_verifier(_surprises.is_empty(), "personne n'est sorti d'une galerie contre lui (3 m), ni dans son dos au bord du vide" if _surprises.is_empty()
			else "apparitions injustes : " + ", ".join(_surprises))
	print("[mine]        en tout : %d PV perdus, %d fois à terre, %d chutes" % [_pv_perdus, _morts, _chutes_du_heros])
	_heros.teleporter(Vector3(0, 0.1, 3), Vector3.BACK)
	await _images(30)
	await _marcher_jusqu_a(Vector3(0, 0, 7), 10.0)
	for i: int in 400:
		await _images(1)
		if Partie.zone_actuelle.name == &"Brumefer":
			break
	_verifier(Partie.zone_actuelle.name == &"Brumefer", "le portail du retour ramène à Brumefer")
	print("[mine] fini : ", "TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs)
	get_tree().quit(1 if _echecs > 0 else 0)


func _faire_la_salle(salle: SalleMine) -> void:
	var depart: int = Engine.get_physics_frames()
	var pv: int = _pv_perdus
	var morts: int = _morts
	var essai_de_chute: bool = false
	var chute_du_heros: bool = false
	var prochain_appui: int = 0
	var ennemi_tombe: Creature = null
	var a_ferme: bool = false
	var vus: int = 0
	var chemin: PackedVector3Array = []
	var etape: int = 1
	var refaire: int = 0
	while not salle.est_nettoyee():
		var maintenant: int = Engine.get_physics_frames()
		if (maintenant - depart) / PAR_SECONDE > DUREE_MAX:
			break
		await _images(1)
		if not a_ferme and salle.est_en_combat() and salle.get("_est_ouverte"):
			a_ferme = true
			var solides: int = 0
			for herse: StaticBody3D in salle.get("_herses"):
				if herse.visible and not (herse.get_child(0) as CollisionShape3D).disabled:
					solides += 1
			_verifier(solides == (salle.get("_herses") as Array).size(), "%s : %d barrière(s) fermée(s)" % [salle.nom, solides])
		vus += _surveiller_les_apparitions()
		if _heros.est_mort:
			_avancer(false)
			continue
		var proie: Creature = _la_plus_proche()
		# Une fois, dans le puits, on jette une créature puis le héros dans le vide.
		if salle.numero == 2 and proie != null and not essai_de_chute:
			essai_de_chute = true
			ennemi_tombe = proie
			var d_ou: Vector3 = proie.global_position
			proie.global_position = Vector3(-8.0, d_ou.y + 0.2, -46.0)
			var plus_bas: float = 0.0
			for i: int in 300:
				await _images(1)
				if is_instance_valid(proie):
					plus_bas = minf(plus_bas, proie.global_position.y)
					if plus_bas > -20.0:
						continue
				if not is_instance_valid(proie) or proie.global_position.y > -15.0:
					break
			_verifier(is_instance_valid(proie) and not proie.est_mort and absf(proie.global_position.y - d_ou.y) < 3.0 and plus_bas < -20.0,
					"un ennemi tombé dans le vide est remonté au bord, à %s" % proie.global_position.snappedf(0.1))
			continue
		if salle.numero == 2 and essai_de_chute and not chute_du_heros and vus >= 3:
			chute_du_heros = true
			var d_ou: Vector3 = _heros.global_position
			_heros.global_position = Vector3(-8.0, d_ou.y + 0.2, -46.0)
			_avancer(false)
			var plus_bas: float = 0.0
			for i: int in 300:
				await _images(1)
				if i % 30 == 0 and "--trace" in OS.get_cmdline_user_args():
					print("[mine]        chute ", i, " ", _heros.global_position, " mort ", _heros.est_mort, " vitesse ", _heros.velocity)
				plus_bas = minf(plus_bas, _heros.global_position.y)
				if plus_bas > -20.0:
					continue
				if _heros.global_position.y > -15.0 and _heros.is_on_floor():
					break
			_chutes_du_heros += 1
			_verifier(absf(_heros.global_position.y - d_ou.y) < 4.5 and plus_bas < -20.0 and salle.est_en_combat(),
					"le héros tombé en plein combat est revenu au bord, à %s" % _heros.global_position.snappedf(0.1))
			continue
		var but: Vector3 = proie.global_position if proie != null else Mine.FONDERIE
		var vers: Vector3 = (but - _heros.global_position) * Vector3(1, 0, 1)
		if proie != null and vers.length() < PORTEE and absf(but.y - _heros.global_position.y) < 1.5:
			_avancer(vers.length() > 1.3)
			_regarder(vers)
			if maintenant >= prochain_appui:
				prochain_appui = maintenant + roundi(ECART_ENTRE_APPUIS * PAR_SECONDE)
				_frapper()
			continue
		if refaire <= 0:
			refaire = 20
			chemin = _chemin_vers(but)
			etape = 1
		refaire -= 1
		while etape < chemin.size() and ((chemin[etape] - _heros.global_position) * Vector3(1, 0, 1)).length() < 0.4:
			etape += 1
		if etape < chemin.size():
			_regarder(chemin[etape] - _heros.global_position)
			_avancer(true)
		else:
			_avancer(false)
	_avancer(false)
	_verifier(salle.est_nettoyee(), "%s : nettoyée en %.0f s, %d créatures vues, %d PV perdus, %d fois à terre" % [salle.nom,
			(Engine.get_physics_frames() - depart) / PAR_SECONDE, vus, _pv_perdus - pv, _morts - morts])
	if not salle.est_nettoyee():
		for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
			print("[mine]        reste ", noeud.name, " à ", (noeud as Node3D).global_position, " état ", noeud.get("etat"))
		print("[mine]        héros à ", _heros.global_position, " à venir ", salle.get("_a_venir"), " en vie ", salle.get("_en_vie"))
	await _images(120)
	var ouvertes: int = 0
	for herse: StaticBody3D in salle.get("_herses"):
		if not herse.visible and (herse.get_child(0) as CollisionShape3D).disabled:
			ouvertes += 1
	_verifier(ouvertes == (salle.get("_herses") as Array).size(), "%s : les barrières sont relevées" % salle.nom)


# Note chaque créature nouvelle : est-elle apparue contre le héros, ou derrière lui ?
func _surveiller_les_apparitions() -> int:
	var nouvelles: int = 0
	for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var creature: Creature = noeud as Creature
		if creature == null or _vues.has(creature) or creature.etat != Creature.Etat.APPARITION \
				or not creature.is_physics_processing():
			continue
		_vues[creature] = true
		nouvelles += 1
		var ecart: Vector3 = creature.global_position - _heros.global_position
		print("[mine]        %s arrive à %.1f m" % [creature.name, ecart.length()])
		var devant: float = (-get_viewport().get_camera_3d().global_basis.z * Vector3(1, 0, 1)).angle_to(ecart * Vector3(1, 0, 1))
		# Les mineurs endormis sont sous ses yeux depuis le début : ils ne comptent pas.
		if creature.has_meta(&"dormeur"):
			continue
		var au_bord_du_vide: bool = _heros.global_position.z < -30.0 and _heros.global_position.z > -62.0
		if ecart.length() < 3.0 or (au_bord_du_vide and ecart.length() < 6.0 and devant > deg_to_rad(120.0)):
			_surprises.append("%s à %.1f m" % [creature.name, ecart.length()])
	return nouvelles


func _la_plus_proche() -> Creature:
	var proie: Creature = null
	var distance: float = 60.0
	for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var creature: Creature = noeud as Creature
		if creature == null or creature.est_mort or not creature.is_physics_processing():
			continue
		var ecart: float = creature.global_position.distance_to(_heros.global_position)
		if ecart < distance:
			distance = ecart
			proie = creature
	return proie


func _marcher_jusqu_a(but: Vector3, duree: float) -> void:
	var chemin: PackedVector3Array = _chemin_vers(but)
	var etape: int = 1
	var depart: StringName = Partie.zone_actuelle.name
	for i: int in roundi(duree * PAR_SECONDE):
		if etape >= chemin.size() or Partie.zone_actuelle.name != depart or _heros.est_en_cinematique:
			break
		var vers: Vector3 = (chemin[etape] - _heros.global_position) * Vector3(1, 0, 1)
		if vers.length() < 0.4:
			etape += 1
			continue
		_regarder(vers)
		_avancer(true)
		await _images(1)
	_avancer(false)


func _chemin_vers(but: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(_heros.get_world_3d().navigation_map, _heros.global_position, but, true)


func _regarder(sens: Vector3) -> void:
	_heros.set("_angle_horizontal", atan2(-sens.x, -sens.z))


func _avancer(oui: bool) -> void:
	if oui == _fonce:
		return
	_fonce = oui
	if oui:
		Input.action_press("bouger_avant")
	else:
		Input.action_release("bouger_avant")


func _frapper() -> void:
	for est_appuye: bool in [true, false]:
		var appui := InputEventAction.new()
		appui.action = &"attaquer"
		appui.pressed = est_appuye
		Input.parse_input_event(appui)


func _images(nombre: int) -> void:
	for i: int in nombre:
		await get_tree().physics_frame


func _verifier(juste: bool, texte: String) -> void:
	print("[mine] ", "OK     " if juste else "ÉCHEC  ", texte)
	if not juste:
		_echecs += 1

extends Node
## EssaiFruits : vérifie tout seul les fruits de pouvoir, le coffre du château
## et les autels de la ville, dans le vrai jeu.
##
##   1. salle de test : chaque pouvoir des Fruits de Braise et du Serment, sur
##      un rôdeur, un Colosse et le boss ; le changement de fruit et la mort du
##      héros pendant un pouvoir ; les deux anciens fruits ; Givre et Ronce ;
##   2. le coffre du château, ouvert cinq fois : la Braise d'abord (pas mangée),
##      puis les trois autres, puis seulement l'or ; jamais le Givre ni la Ronce,
##      que seuls les coffres de la mine et de la Roncière donnent ;
##   3. les autels de la ville : vides, puis remplis, et le changement de fruit.
##
## Chaque vérification écrit « [essai] ok » ou « [essai] RATÉ ». Des images de
## chaque pouvoir sont posées dans `captures/essai_fruits/` (sauf en --headless).
##
##     godot --audio-driver Dummy --resolution 960x540 --path . res://scenes/outils/essai_fruits/essai_fruits.tscn
## Option, après `--` : `--partie=pouvoirs` (ou `givre`, `ronce`, `changements`, `coffre`),
## pour n'en faire qu'une.

const SALLE: String = "res://scenes/zones/salle_test/salle_test.tscn"
const CHATEAU: String = "res://scenes/zones/chateau/chateau.tscn"
const VILLE: String = "res://scenes/zones/ville_accueil/ville_accueil.tscn"
const RODEUR: String = "res://scenes/ennemis/rodeur/rodeur.tscn"
const COLOSSE: String = "res://scenes/ennemis/colosse/colosse.tscn"
const BOSS: String = "res://scenes/ennemis/chevalier_neant/chevalier_neant.tscn"
const SAUVEGARDE_D_ESSAI: String = "user://essai_fruits_sauvegarde.json"
const DOSSIER: String = "res://captures/essai_fruits/"
const A_ENLEVER: Array[String] = ["Mannequins", "PortailArene", "PortailDonjon", "Fruits"]
## Là où le héros se tient dans la salle de test, et où il regarde.
const PLACE: Vector3 = Vector3(0.0, 0.1, 4.0)
const PV_DE_L_ESSAI: int = 300

var _heros: Heros = null
var _camera: Camera3D = null
var _reussies: int = 0
var _ratees: int = 0
var _partie: String = ""


# L'essai ne doit ni prendre la souris ou le clavier de celui qui travaille à
# côté, ni les écouter : la fenêtre ne prend pas la main, et les touches sont
# débranchées (`_appuyer` envoie les actions directement).
func _laisser_le_clavier_et_la_souris() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for action: StringName in InputMap.get_actions():
		InputMap.action_erase_events(action)


func _ready() -> void:
	Heros.renait_tout_seul = true   # sans l'écran de défaite
	Sauvegarde.chemin = SAUVEGARDE_D_ESSAI   # jamais celle du joueur
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--partie="):
			_partie = argument.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	var jeu: Node = (load("res://scenes/principal/principal.tscn") as PackedScene).instantiate()
	add_child(jeu)
	_laisser_le_clavier_et_la_souris()
	await _attendre(2.0)
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	_heros.combat().equiper(1)
	_camera = Camera3D.new()
	_camera.fov = 55.0
	add_child(_camera)
	if _partie != "coffre":
		await _essayer_les_pouvoirs()
	if _partie in ["", "coffre"]:
		await _essayer_le_coffre_et_les_autels()
	print("[essai] FINI : %d vérifications réussies, %d ratées" % [_reussies, _ratees])
	get_tree().quit()


# --- 1. Les pouvoirs ----------------------------------------------------------

func _essayer_les_pouvoirs() -> void:
	await _ouvrir_la_salle()
	_heros.points_de_vie_max = 5000
	_heros.points_de_vie = 5000
	if _partie in ["", "pouvoirs"]:
		await _essayer_la_braise()
		await _essayer_le_serment()
		await _essayer_les_anciens()
	if _partie in ["", "givre"]:
		await _essayer_le_givre()
	if _partie in ["", "ronce"]:
		await _essayer_la_ronce()
	if _partie in ["", "changements"]:
		await _essayer_les_changements()
	_heros.points_de_vie_max = 100
	_heros.points_de_vie = 100


# R une deuxième fois pendant que la lame brûle : la Percée.
func _essayer_la_percee() -> void:
	for chemin: String in [RODEUR, COLOSSE, BOSS]:
		var quoi: String = chemin.get_file().get_basename()
		await _preparer("braise")
		_heros.combat().equiper(1)
		var premier: Ennemi = await _poser(chemin, 3.0)
		premier.set_physics_process(false)
		var second: Ennemi = null
		if chemin == RODEUR:
			second = await _poser(chemin, 5.0)
			second.set_physics_process(false)
		_appuyer(&"pouvoir")
		await _attendre(0.9)
		var depart: Vector3 = _heros.global_position
		var avant: int = premier.points_de_vie
		_appuyer(&"pouvoir")
		await _attendre(0.32)
		await _photo("braise_percee_" + quoi)
		await _attendre(0.5)
		var trajet: float = depart.distance_to(_heros.global_position)
		_verifier("Percée blesse et enflamme %s" % quoi, premier.points_de_vie < avant and Brulure.sur(premier) != null,
				"%d PV" % (avant - premier.points_de_vie))
		if second != null:
			_verifier("la Percée traverse les deux ennemis", trajet > 5.5 and Brulure.sur(second) != null, "%.1f m" % trajet)
			var ici: Vector3 = _heros.global_position
			_appuyer(&"pouvoir")
			await _attendre(0.5)
			_verifier("une seule Percée par Lame ardente", ici.distance_to(_heros.global_position) < 1.2)
		else:
			_verifier("la Percée s'arrête devant %s" % quoi, trajet < 3.0, "%.1f m" % trajet)
	# Sans l'épée en main, R ne fait rien de plus.
	await _preparer("braise")
	_heros.combat().equiper(0)
	_appuyer(&"pouvoir")
	await _attendre(0.9)
	var place: Vector3 = _heros.global_position
	_appuyer(&"pouvoir")
	await _attendre(0.5)
	_verifier("pas de Percée sans l'épée", place.distance_to(_heros.global_position) < 0.3)
	_heros.combat().equiper(1)
	# Le mur du fond l'arrête.
	await _preparer("braise")
	_heros.teleporter(Vector3(5.0, 0.1, 17.5), Vector3.BACK)
	_appuyer(&"pouvoir")
	await _attendre(0.9)
	_appuyer(&"pouvoir")
	await _attendre(0.7)
	_verifier("un mur arrête la Percée", _heros.global_position.z < 20.0, "z = %.1f" % _heros.global_position.z)


func _essayer_la_braise() -> void:
	for chemin: String in [RODEUR, COLOSSE, BOSS]:
		var quoi: String = chemin.get_file().get_basename()
		# Le passif : trois coups d'épée.
		await _preparer("braise")
		var ennemi: Ennemi = await _poser(chemin, 1.9)
		ennemi.set_physics_process(false)   # Il ne recule pas : les trois coups portent.
		await _enchainer_trois_coups()
		# Sur un PC chargé, le troisième coup touche un peu plus tard.
		for _pas: int in 30:
			if Brulure.sur(ennemi) != null:
				break
			await get_tree().physics_frame
		_verifier("Embrasement sur %s" % quoi, Brulure.sur(ennemi) != null)
		var avant: int = ennemi.points_de_vie
		await _attendre(2.5)
		_verifier("la brûlure fait des dégâts à %s" % quoi, ennemi.points_de_vie < avant,
				"%d PV en 2,5 s" % (avant - ennemi.points_de_vie))
		await _photo("braise_passif_" + quoi)
		await _attendre(3.0)
		_verifier("la brûlure s'arrête toute seule (%s)" % quoi, Brulure.sur(ennemi) == null)
		# La Ruée : l'ennemi est sur le côté du chemin.
		await _preparer("braise")
		ennemi = await _poser(chemin, 3.0, 0.8)
		var depart: Vector3 = _heros.global_position
		_appuyer(&"competence")
		await _attendre(0.15)
		await _photo("braise_ruee_a_" + quoi)
		await _attendre(0.45)
		_verifier("la Ruée avance (%s)" % quoi, depart.distance_to(_heros.global_position) > 2.0,
				"%.1f m" % depart.distance_to(_heros.global_position))
		_verifier("la Ruée laisse du feu et enflamme %s" % quoi, Brulure.sur(ennemi) != null,
				"%d foyers" % get_tree().get_nodes_in_group(FeuAuSol.GROUPE).size())
		await _photo("braise_ruee_b_" + quoi)
		# Le Brasier.
		await _preparer("braise")
		ennemi = await _poser(chemin, 3.0)
		_heros.pouvoirs().remplir_la_jauge()
		avant = ennemi.points_de_vie
		var place: Vector3 = ennemi.global_position
		_appuyer(&"ultime")
		await _attendre(0.32)
		await _photo("braise_brasier_a_" + quoi)
		await _attendre(0.25)
		await _photo("braise_brasier_b_" + quoi)
		_verifier("Brasier blesse et enflamme %s" % quoi, ennemi.points_de_vie < avant and Brulure.sur(ennemi) != null,
				"%d PV, recul %.1f m" % [avant - ennemi.points_de_vie, place.distance_to(ennemi.global_position)])
		await _attendre(0.7)
		await _photo("braise_brasier_c_" + quoi)
	# La Lame ardente frappe plus fort.
	await _preparer("braise")
	_appuyer(&"pouvoir")
	await _attendre(0.8)
	await _photo("braise_lame_repos")
	_verifier("Lame ardente : dégâts x1,5", is_equal_approx(_heros.combat().multiplicateur_degats, 1.5))
	_appuyer(&"attaquer")
	await _attendre(0.22)
	await _photo("braise_lame_coup")
	_heros.combat().equiper(0)
	await _attendre(0.8)
	await _photo("braise_lame_autre_arme")
	_heros.combat().equiper(1)
	await _attendre(6.0)
	_verifier("Lame ardente : finie après 7 s", is_equal_approx(_heros.combat().multiplicateur_degats, 1.0))
	await _essayer_la_percee()
	# Le feu saute à la mort, une seule fois.
	await _preparer("braise")
	var premier: Ennemi = await _poser(RODEUR, 3.0)
	var deuxieme: Ennemi = await _poser(RODEUR, 4.5, 2.0)
	var troisieme: Ennemi = await _poser(RODEUR, 4.5, 5.0)
	for rodeur: Ennemi in [premier, deuxieme, troisieme]:
		rodeur.set_physics_process(false)
	deuxieme.global_position = premier.global_position + Vector3(2.5, 0, 0)
	troisieme.global_position = premier.global_position + Vector3(5.5, 0, 0)
	await _attendre(0.2)
	Brulure.enflammer(premier, _heros.combat())
	premier.points_de_vie = 1
	await _attendre(1.3)
	_verifier("le feu saute sur le voisin", premier.est_mort and Brulure.sur(deuxieme) != null)
	deuxieme.points_de_vie = 1
	await _attendre(1.3)
	_verifier("pas de réaction en chaîne", deuxieme.est_mort and Brulure.sur(troisieme) == null)
	# Le mur du fond arrête la Ruée.
	await _preparer("braise")
	_heros.teleporter(Vector3(5.0, 0.1, 17.5), Vector3.BACK)
	await _attendre(0.2)
	_appuyer(&"competence")
	await _attendre(0.6)
	_verifier("la Ruée ne traverse pas les murs", _heros.global_position.z < 20.0, "z = %.1f" % _heros.global_position.z)


func _essayer_le_serment() -> void:
	for chemin: String in [RODEUR, COLOSSE, BOSS]:
		var quoi: String = chemin.get_file().get_basename()
		# La Charge.
		await _preparer("serment")
		var ennemi: Ennemi = await _poser(chemin, 4.0)
		var avant: int = ennemi.points_de_vie
		var place: Vector3 = ennemi.global_position
		_filmer_de_gauche()
		_appuyer(&"competence")
		await _attendre(0.16)
		await _photo("serment_charge_a_" + quoi)
		await _attendre(0.15)
		await _photo("serment_charge_b_" + quoi)
		await _attendre(0.4)
		_verifier("la Charge touche %s" % quoi, ennemi.points_de_vie < avant, "%d PV, poussé de %.1f m, étourdi : %s" % [
				avant - ennemi.points_de_vie, place.distance_to(ennemi.global_position), ennemi.est_etourdi])
		_verifier("le bouclier redescend (%s)" % quoi, not _heros.combat().bouclier_impose)
		# Le Jugement.
		await _preparer("serment")
		ennemi = await _poser(chemin, 3.5)
		_heros.pouvoirs().remplir_la_jauge()
		avant = ennemi.points_de_vie
		_appuyer(&"ultime")
		await _attendre(0.35)
		await _photo("serment_jugement_a_" + quoi)
		await _attendre(0.45)
		await _photo("serment_jugement_b_" + quoi)
		await _attendre(0.5)
		_verifier("le Jugement touche %s" % quoi, ennemi.points_de_vie < avant, "%d PV" % (avant - ennemi.points_de_vie))
		# La parade, puis la Riposte.
		await _preparer("serment")
		ennemi = await _poser(chemin, 1.9)
		ennemi.set_physics_process(false)
		_appuyer(&"contrer")
		await _attendre_la_garde()
		_heros.recevoir_coup(_coup_contre_le_heros(ennemi, 10))
		await _attendre(0.1)
		_verifier("la parade prépare la Riposte (%s)" % quoi,
				is_equal_approx(_heros.combat().bonus_prochain_geste, 2.0))
		if chemin == RODEUR:
			await _photo("serment_riposte")
		ennemi.global_position = _heros.global_position + _heros.direction_regard() * 1.6
		await _attendre(0.5)
		avant = ennemi.points_de_vie
		_appuyer(&"attaquer")
		await _attendre(0.7)
		_verifier("la Riposte part au coup suivant (%s)" % quoi, ennemi.points_de_vie < avant
				and is_equal_approx(_heros.combat().bonus_prochain_geste, 1.0), "%d PV" % (avant - ennemi.points_de_vie))
	# Le Rempart : moitié moins de dégâts.
	await _preparer("serment")
	var agresseur: Ennemi = await _poser(RODEUR, 6.0)
	agresseur.set_physics_process(false)
	_appuyer(&"pouvoir")
	await _attendre(0.7)
	await _photo("serment_rempart")
	var vie: int = _heros.points_de_vie
	_heros.est_intouchable = false
	_heros.recevoir_coup(_coup_contre_le_heros(agresseur, 20))
	await get_tree().process_frame
	await _photo("serment_rempart_choc")
	_verifier("Rempart : 20 dégâts deviennent 10", vie - _heros.points_de_vie == 10, "%d" % (vie - _heros.points_de_vie))
	await _attendre(6.0)
	vie = _heros.points_de_vie
	_heros.est_intouchable = false
	_heros.recevoir_coup(_coup_contre_le_heros(agresseur, 20))
	_verifier("Rempart fini : 20 dégâts font 20", vie - _heros.points_de_vie == 20, "%d" % (vie - _heros.points_de_vie))
	# Avec une arme sans bouclier (les poings, puis l'arme suivante).
	for numero: int in [0, 2]:
		await _preparer("serment")
		_heros.combat().equiper(numero)
		await _attendre(0.8)
		_filmer_de_gauche()
		_appuyer(&"competence")
		await _attendre(0.18)
		await _photo("serment_charge_arme_%d" % numero)
		await _attendre(0.5)
	_heros.combat().equiper(1)


func _essayer_le_givre() -> void:
	for chemin: String in [RODEUR, COLOSSE, BOSS]:
		var quoi: String = chemin.get_file().get_basename()
		var gele: bool = chemin == RODEUR   # Une grosse bête est seulement ralentie.
		# Le passif : le 3e coup gèle, le suivant brise.
		await _preparer("givre")
		var ennemi: Ennemi = await _poser(chemin, 1.7)
		ennemi.set_physics_process(false)   # Il ne recule pas : les coups portent.
		_appuyer(&"attaquer")
		await _attendre(0.5)
		_verifier("Engelure : un coup refroidit %s" % quoi, Gel.sur(ennemi) != null and not ennemi.est_gelee)
		await _preparer("givre")
		ennemi = await _poser(chemin, 1.7)
		ennemi.set_physics_process(false)
		await _enchainer_trois_coups()
		_verifier("Engelure : le 3e coup %s %s" % ["gèle" if gele else "ne gèle pas", quoi], ennemi.est_gelee == gele)
		await _photo("givre_passif_" + quoi)
		if gele:
			var avant_le_bris: int = ennemi.points_de_vie
			for _pas: int in 90:
				_appuyer(&"attaquer")
				await get_tree().physics_frame
				if ennemi.points_de_vie < avant_le_bris:
					break
			await _attendre(0.1)
			_verifier("le coup suivant brise la glace, double dégâts", not ennemi.est_gelee
					and avant_le_bris - ennemi.points_de_vie >= 2, "%d PV" % (avant_le_bris - ennemi.points_de_vie))
		# La Lance : elle traverse les petits et casse sur les gros.
		await _preparer("givre")
		ennemi = await _poser(chemin, 3.0)
		var second: Ennemi = await _poser(RODEUR, 7.0)
		_appuyer(&"pouvoir")
		await _attendre(0.75)
		_verifier("la Lance blesse %s" % quoi, ennemi.points_de_vie < PV_DE_L_ESSAI, "%d PV" % (PV_DE_L_ESSAI - ennemi.points_de_vie))
		_verifier("la Lance %s %s" % ["gèle" if gele else "ne gèle pas", quoi], ennemi.est_gelee == gele)
		_verifier("la Lance %s" % ("traverse et gèle le suivant" if gele else "casse sur %s" % quoi), second.est_gelee == gele)
		await _photo("givre_lance_" + quoi)
		if gele:
			var ici: Vector3 = ennemi.global_position
			await _attendre(0.8)
			_verifier("gelé, il ne bouge plus", ici.distance_to(ennemi.global_position) < 0.1)
			await _attendre(1.6)
			_verifier("la glace fond toute seule", not ennemi.est_gelee)
			await _attendre(3.5)
			_verifier("il ne reste plus de froid sur lui", Gel.sur(ennemi) == null)
		# La Muraille, puis les Éclats.
		await _preparer("givre")
		ennemi = await _poser(chemin, 5.5)
		_heros.est_intouchable = false
		_appuyer(&"competence")
		await _attendre(0.4)
		var murs: Array[Node] = _murs()
		_verifier("la Muraille sort de terre (%s)" % quoi, murs.size() == 1)
		var vie: int = _heros.points_de_vie
		await _attendre(2.0)
		_verifier("la Muraille arrête %s" % quoi, ennemi.global_position.z < PLACE.z - 2.4 or absf(ennemi.global_position.x) > 2.4,
				"à %.1f m, héros -%d PV" % [PLACE.z - ennemi.global_position.z, vie - _heros.points_de_vie])
		await _photo("givre_muraille_" + quoi)
		var avant: int = ennemi.points_de_vie
		_heros.teleporter(PLACE, Vector3.FORWARD)
		_appuyer(&"competence")
		await _attendre(0.15)
		await _photo("givre_eclats_" + quoi)
		await _attendre(0.4)
		_verifier("les Éclats blessent %s" % quoi, ennemi.points_de_vie < avant, "%d PV" % (avant - ennemi.points_de_vie))
		_verifier("le mur n'est plus là", _murs().is_empty())
		_appuyer(&"competence")
		await _attendre(0.4)
		_verifier("la Muraille se recharge", _murs().is_empty())
		# Le Grand Froid.
		await _preparer("givre")
		ennemi = await _poser(chemin, 4.0)
		_heros.pouvoirs().remplir_la_jauge()
		_appuyer(&"ultime")
		await _attendre(1.2)
		_verifier("le Grand Froid %s %s" % ["gèle" if gele else "ne gèle pas", quoi], ennemi.est_gelee == gele)
		await _photo("givre_grand_froid_a_" + quoi)
		await _attendre(2.0)
		_verifier("puis tout casse et blesse %s" % quoi, ennemi.points_de_vie < PV_DE_L_ESSAI and not ennemi.est_gelee,
				"%d PV" % (PV_DE_L_ESSAI - ennemi.points_de_vie))
		await _photo("givre_grand_froid_b_" + quoi)
	# Sans second appui, le mur fond tout seul ; et un changement de zone le range.
	await _preparer("givre")
	_appuyer(&"competence")
	await _attendre(9.0)
	_verifier("la Muraille fond toute seule", _murs().all(func(mur: Node) -> bool: return mur.get("_est_tombe")))
	await _preparer("givre")
	_appuyer(&"competence")
	await _attendre(0.5)
	await _ouvrir_la_salle()
	_verifier("changer de zone range la Muraille", _murs().is_empty())
	await _preparer("givre")
	_appuyer(&"competence")
	await _attendre(0.5)
	_verifier("... et on peut en refaire une", _murs().size() == 1)


func _essayer_la_ronce() -> void:
	for chemin: String in [RODEUR, COLOSSE, BOSS]:
		var quoi: String = chemin.get_file().get_basename()
		var tient: bool = chemin == RODEUR   # Une grosse bête est seulement ralentie.
		# Le passif : au 3e coup, des racines prennent les jambes et boivent.
		await _preparer("ronce")
		var ennemi: Ennemi = await _poser(chemin, 1.7)
		ennemi.set_physics_process(false)   # Il ne recule pas : les coups portent.
		await _enchainer_trois_coups()
		_verifier("Sève volée : des racines prennent %s" % quoi, Etreinte.sur(ennemi) != null and not ennemi.est_retenue)
		await _photo("ronce_passif_" + quoi)
		ennemi.set_physics_process(true)
		_affaiblir_le_heros()
		await _attendre(2.2)
		_verifier("Sève volée : elles soignent le héros", _heros.points_de_vie > 50, "+%d PV" % (_heros.points_de_vie - 50))
		await _attendre(2.5)
		_verifier("Sève volée : elles lâchent %s" % quoi, Etreinte.sur(ennemi) == null)
		# La Branche vorace : elle transperce les petits et s'arrête sur les gros.
		await _preparer("ronce")
		ennemi = await _poser(chemin, 3.0)
		var second: Ennemi = await _poser(RODEUR, 7.0)
		_affaiblir_le_heros()
		_appuyer(&"pouvoir")
		await _attendre(0.8)
		_verifier("la Branche blesse %s" % quoi, ennemi.points_de_vie < PV_DE_L_ESSAI, "%d PV" % (PV_DE_L_ESSAI - ennemi.points_de_vie))
		_verifier("la Branche %s %s" % ["tient" if tient else "ne tient pas", quoi], ennemi.est_retenue == tient)
		_verifier("la Branche %s" % ("transperce aussi le suivant" if tient else "s'arrête sur %s" % quoi),
				(second.points_de_vie < PV_DE_L_ESSAI) == tient)
		await _photo("ronce_branche_" + quoi)
		if tient:
			var ici: Vector3 = ennemi.global_position
			await _attendre(0.5)
			_verifier("tenu, il ne bouge plus", ici.distance_to(ennemi.global_position) < 0.1)
		await _attendre(0.6)
		_verifier("la Branche soigne le héros", _heros.points_de_vie > 50, "+%d PV" % (_heros.points_de_vie - 50))
		if tient:
			await _attendre(1.5)
			_verifier("la Branche le lâche toute seule", not ennemi.est_retenue)
		# L'Étreinte, puis Empaler.
		await _preparer("ronce")
		ennemi = await _poser(chemin, 6.0)
		_affaiblir_le_heros()
		_appuyer(&"competence")
		await _attendre(0.5)
		_verifier("l'Étreinte prend %s" % quoi, Etreinte.sur(ennemi) != null and ennemi.est_retenue == tient)
		await _photo("ronce_etreinte_" + quoi)
		await _attendre(1.0)
		var avant: int = ennemi.points_de_vie
		_affaiblir_le_heros()
		_appuyer(&"competence")
		await _attendre(0.3)
		await _photo("ronce_empaler_" + quoi)
		_verifier("Empaler blesse %s" % quoi, avant - ennemi.points_de_vie >= 5, "%d PV" % (avant - ennemi.points_de_vie))
		_verifier("la prise est finie", Etreinte.sur(ennemi) == null and not ennemi.est_retenue)
		await _attendre(0.9)
		_verifier("Empaler soigne le héros", _heros.points_de_vie > 50, "+%d PV" % (_heros.points_de_vie - 50))
		_appuyer(&"competence")
		await _attendre(0.4)
		_verifier("l'Étreinte se recharge", Etreinte.sur(ennemi) == null)
		# La Forêt vivante.
		await _preparer("ronce")
		ennemi = await _poser(chemin, 4.0)
		_affaiblir_le_heros()
		_heros.pouvoirs().remplir_la_jauge()
		_appuyer(&"ultime")
		await _attendre(1.5)
		_verifier("la Forêt prend %s" % quoi, Etreinte.sur(ennemi) != null and ennemi.est_retenue == tient)
		await _photo("ronce_foret_a_" + quoi)
		var pendant: int = ennemi.points_de_vie
		await _attendre(1.9)
		_verifier("puis elle empale %s" % quoi, pendant - ennemi.points_de_vie >= 5,
				"%d PV" % (PV_DE_L_ESSAI - ennemi.points_de_vie))
		_verifier("la Forêt soigne le héros", _heros.points_de_vie > 50, "+%d PV" % (_heros.points_de_vie - 50))
		await _photo("ronce_foret_b_" + quoi)
	# Personne à prendre : l'Étreinte ne part pas, elle reste prête.
	await _preparer("ronce")
	_appuyer(&"competence")
	await _attendre(0.4)
	_verifier("sans ennemi, l'Étreinte ne prend rien", _etreintes().is_empty())
	var proie: Ennemi = await _poser(RODEUR, 5.0)
	_appuyer(&"competence")
	await _attendre(0.4)
	_verifier("... et reste prête", Etreinte.sur(proie) != null)
	await _attendre(3.6)
	_verifier("sans second appui, elle lâche toute seule", _etreintes().is_empty() and not proie.est_retenue)
	# Une proie qui meurt, ou une zone qui s'en va, ne bloque pas la touche.
	await _preparer("ronce")
	proie = await _poser(RODEUR, 5.0)
	_appuyer(&"competence")
	await _attendre(0.5)
	var fatal := Coup.new()
	fatal.degats = 99999
	fatal.attaquant = _heros
	proie.recevoir_coup(fatal)
	await _attendre(0.5)
	_verifier("sa proie morte, l'Étreinte finit", _etreintes().is_empty())
	await _preparer("ronce")
	proie = await _poser(RODEUR, 5.0)
	_appuyer(&"competence")
	await _attendre(0.5)
	await _ouvrir_la_salle()
	_verifier("changer de zone range l'Étreinte", _etreintes().is_empty())
	await _preparer("ronce")
	proie = await _poser(RODEUR, 5.0)
	_appuyer(&"competence")
	await _attendre(0.5)
	_verifier("... et on peut en refaire une", _etreintes().size() == 1)


# Changer de fruit, ou mourir, au milieu d'un pouvoir : rien ne doit rester.
func _essayer_les_changements() -> void:
	for cas: Array in [["braise", "seuil"], ["serment", "braise"], ["givre", "echo"], ["ronce", "givre"]]:
		for touche: StringName in [&"pouvoir", &"competence", &"ultime"]:
			for mort: bool in [false, true]:
				await _preparer(cas[0])
				var ennemi: Ennemi = await _poser(RODEUR, 3.0)
				_heros.pouvoirs().remplir_la_jauge()
				_appuyer(touche)
				await _attendre(0.12)
				if mort:
					_heros.est_intouchable = false
					_heros.multiplicateur_degats_recus = maxf(1.0, _heros.multiplicateur_degats_recus)
					var fatal: Coup = _coup_contre_le_heros(ennemi, 99999)
					fatal.est_imparable = true   # Sinon le bouclier levé de la Charge l'arrête.
					_heros.recevoir_coup(fatal)
				else:
					_heros.manger_un_fruit(cas[1])
				await _attendre(1.5)
				var combat: CombatHeros = _heros.combat()
				_verifier("%s pendant %s de %s : tout est remis" % ["mort" if mort else "changement", touche, cas[0]],
						is_equal_approx(combat.multiplicateur_degats, 1.0) and not combat.bouclier_impose
						and is_equal_approx(_heros.multiplicateur_degats_recus, 1.0)
						and is_equal_approx(combat.bonus_prochain_geste, 1.0) and _heros.est_mort == mort)
				_verifier("... et aucun mur de glace ne reste", _murs().all(
						func(mur: Node) -> bool: return mort or mur.get("_est_tombe")))
				_verifier("... et rien ne tient plus l'ennemi", _etreintes().is_empty() or mort)
				if mort:
					await get_tree().create_timer(2.5, true, false, true).timeout
					await _attendre(1.0)
					_verifier("le héros renaît", not _heros.est_mort)


func _essayer_les_anciens() -> void:
	for nom: String in ["seuil", "echo"]:
		for touche: StringName in [&"pouvoir", &"competence", &"ultime"]:
			await _preparer(nom)
			var ennemi: Ennemi = await _poser(RODEUR, 2.5)
			_heros.pouvoirs().remplir_la_jauge()
			var avant: int = ennemi.points_de_vie
			await _enchainer_trois_coups()
			_heros.pouvoirs().remplir_la_jauge()
			_appuyer(touche)
			await _attendre(2.0)
			_verifier("ancien fruit %s, touche %s" % [nom, touche], ennemi.points_de_vie < avant,
					"%d PV" % (avant - ennemi.points_de_vie))


# --- 2 et 3. Le coffre et les autels --------------------------------------------

func _essayer_le_coffre_et_les_autels() -> void:
	Partie.fruits_trouves.clear()
	_heros.points_de_vie = _heros.points_de_vie_max
	await _aller(VILLE)
	var autels: AutelsDesFruits = Partie.zone_actuelle.get_node("AutelsDesFruits") as AutelsDesFruits
	_verifier("aucun fruit en ville au début", _fruits_dans(autels).is_empty())
	await _photo_des_autels(autels, "autels_vides")
	var trouves: Array[String] = []
	# Le château donne quatre fruits ; le Givre et la Ronce ont leur propre donjon.
	for victoire: int in range(1, 6):
		await _aller(CHATEAU)
		_heros.teleporter(Vector3(-2.6, 0.2, -153.3), Vector3(-0.35, 0, -1))
		Partie.zone_actuelle.get("_entree_du_boss").emit_signal(&"boss_vaincu")
		await _attendre(5.0)
		var coffre: Coffre = null
		for enfant: Node in Partie.zone_actuelle.get_children():
			if enfant is Coffre:
				coffre = enfant
		if coffre == null:
			_verifier("le coffre est là", false)
			return
		_heros.teleporter(coffre.global_position + coffre.global_basis.z * 1.5 + Vector3.UP * 0.1, -coffre.global_basis.z)
		Partie.or_du_donjon = 100
		var or_avant: int = Partie.or_
		await _attendre(0.5)
		_appuyer(&"interagir")
		await _attendre(0.9)
		if victoire == 1:
			await _photo_du_coffre(coffre, "coffre_a")
		await _attendre(1.2)
		if victoire <= 2:
			await _photo_du_coffre(coffre, "coffre_b%d" % victoire)
		var sortis: Array[Fruit] = _fruits_dans(coffre)
		_verifier("victoire %d : l'or est donné" % victoire, Partie.or_ == or_avant + 100)
		if victoire == 5:
			_verifier("tous trouvés : plus de fruit, seulement l'or", sortis.is_empty())
			break
		if sortis.size() != 1:
			_verifier("victoire %d : un fruit sort" % victoire, false, "%d" % sortis.size())
			return
		var nom: String = sortis[0].pouvoir
		_verifier("victoire %d : un fruit nouveau" % victoire, not trouves.has(nom) and Partie.fruits_trouves.has(nom)
				and (victoire > 1 or nom == "braise"), nom)
		trouves.append(nom)
		var porte: String = _heros.pouvoirs().fruit
		if victoire == 1:
			_verifier("le fruit n'est pas mangé tout seul", porte != "braise", "porté : « %s »" % porte)
			# On repart sans le manger : il attend en ville.
			await _aller(VILLE)
			autels = Partie.zone_actuelle.get_node("AutelsDesFruits") as AutelsDesFruits
			var en_ville: Array[Fruit] = _fruits_dans(autels)
			_verifier("le fruit pas mangé est en ville", en_ville.size() == 1 and en_ville[0].pouvoir == "braise")
			await _photo_des_autels(autels, "autels_un_fruit")
			await _manger_a_l_autel(en_ville[0])
			_verifier("la Braise se mange à l'autel", _heros.pouvoirs().fruit == "braise")
		else:
			_appuyer(&"interagir")
			await _attendre(1.0)
			_verifier("victoire %d : [G] fait manger le fruit" % victoire, _heros.pouvoirs().fruit == nom)
	await _aller(VILLE)
	autels = Partie.zone_actuelle.get_node("AutelsDesFruits") as AutelsDesFruits
	var tous: Array[Fruit] = _fruits_dans(autels)
	_verifier("quatre autels remplis, le château n'a donné ni le Givre ni la Ronce", tous.size() == 4
			and not Partie.fruits_trouves.has("givre") and not Partie.fruits_trouves.has("ronce"))
	await _essayer_le_coffre_d_un_donjon("la mine", EntreeDuContremaitre.FRUIT_DE_LA_MINE)
	await _essayer_le_coffre_d_un_donjon("la Roncière", EntreeDuJardinier.FRUIT_DE_LA_RONCIERE)
	await _aller(VILLE)
	autels = Partie.zone_actuelle.get_node("AutelsDesFruits") as AutelsDesFruits
	tous = _fruits_dans(autels)
	_verifier("six autels remplis", tous.size() == 6)
	await _photo_des_autels(autels, "autels_pleins")
	for fruit: Fruit in tous:
		if fruit.pouvoir == _heros.pouvoirs().fruit:
			_verifier("l'autel du fruit porté est vide", not (fruit.get_node("Support") as Node3D).visible)
			continue
		var ancien: String = _heros.pouvoirs().fruit
		await _manger_a_l_autel(fruit)
		var revenu: bool = false
		for autre: Fruit in tous:
			if autre.pouvoir == ancien:
				revenu = (autre.get_node("Support") as Node3D).visible
		_verifier("autel : %s remplace %s, qui revient à sa place" % [fruit.pouvoir, ancien],
				_heros.pouvoirs().fruit == fruit.pouvoir and revenu)


# Le coffre d'un donjon qui a son propre fruit le donne, une seule fois.
func _essayer_le_coffre_d_un_donjon(donjon: String, nom: String) -> void:
	for fois: int in [1, 2]:
		var coffre := Coffre.new()
		coffre.fruit_du_donjon = nom
		Partie.zone_actuelle.add_child(coffre)
		coffre.global_position = _heros.global_position + Vector3(0, 0, -6)
		coffre.ouvrir()
		_verifier("coffre de %s : son fruit est retenu dès l'ouverture" % donjon, Partie.fruits_trouves.count(nom) == 1)
		await _attendre(1.6)
		if fois == 1:
			await _photo_du_coffre(coffre, "coffre_du_" + nom)
		var sortis: Array[Fruit] = _fruits_dans(coffre)
		if fois == 1:
			_verifier("le bon fruit sort du coffre", sortis.size() == 1 and sortis[0].pouvoir == nom, nom)
		else:
			_verifier("la deuxième fois, seulement l'or", sortis.is_empty())
		coffre.queue_free()


func _manger_a_l_autel(fruit: Fruit) -> void:
	var centre: Vector3 = (fruit.get_parent() as Node3D).global_position
	var vers: Vector3 = (fruit.global_position - centre).normalized()
	_heros.teleporter(fruit.global_position - vers * 1.2 + Vector3.UP * 0.1, vers)
	await _attendre(0.5)
	_appuyer(&"interagir")
	await _attendre(1.2)


func _fruits_dans(parent: Node) -> Array[Fruit]:
	var fruits: Array[Fruit] = []
	for enfant: Node in parent.get_children():
		if enfant is Fruit:
			fruits.append(enfant)
	return fruits


# Les effets sont accrochés à côté du héros, pas dans la zone.
func _etreintes() -> Array[Node]:
	return get_tree().get_nodes_in_group(Etreinte.GROUPE)


func _murs() -> Array[Node]:
	return _heros.get_parent().find_children("*", "MurDeGlace", true, false)


# --- Les outils de l'essai --------------------------------------------------------

func _verifier(quoi: String, est_bon: bool, detail: String = "") -> void:
	if est_bon:
		_reussies += 1
	else:
		_ratees += 1
	print("[essai] %s : %s%s" % ["ok" if est_bon else "RATÉ", quoi, "" if detail == "" else " (" + detail + ")"])


func _attendre(duree: float) -> void:
	await get_tree().create_timer(duree, false).timeout


func _aller(zone: String) -> void:
	await _attendre_les_prechargements()
	Partie.changer_zone(zone)
	await _attendre(2.0)
	await _attendre_les_prechargements()
	if _heros.est_en_cinematique:
		_heros.finir_cinematique()


# La salle de test sans ses mannequins, ses fruits ni ses portails. On les
# enlève AVANT de la poser : ses deux portails préchargent leur zone en même
# temps, et ces deux lectures se bloquent l'une l'autre (défaut déjà là avant
# les fruits) ; charger un rôdeur après ça fige le jeu.
func _ouvrir_la_salle() -> void:
	await _attendre_les_prechargements()
	var salle: Node3D = (load(SALLE) as PackedScene).instantiate()
	for nom: String in A_ENLEVER:
		var noeud: Node = salle.get_node_or_null(nom)
		if noeud != null:
			noeud.free()
	Partie.zone_actuelle.queue_free()
	Partie._conteneur_zone.add_child(salle)
	Partie.zone_actuelle = salle
	Evenements.zone_changee.emit(salle)
	await _attendre(1.5)


# Les portails lisent la zone d'arrivée en arrière-plan (`Partie.precharger`).
# Demander au même moment les mêmes créatures ou les mêmes scripts peut figer
# Godot : les deux lectures s'attendent. On laisse donc finir la première.
func _attendre_les_prechargements() -> void:
	await _attendre(0.5)
	for zone: String in DirAccess.get_directories_at("res://scenes/zones"):
		var chemin: String = "res://scenes/zones/%s/%s.tscn" % [zone, zone]
		while ResourceLoader.load_threaded_get_status(chemin) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await _attendre(0.2)


# Une salle vide, le héros à sa place, un fruit tout neuf.
func _preparer(fruit: String) -> void:
	for noeud: Node in Partie.zone_actuelle.find_children("*", "Ennemi", true, false):
		noeud.queue_free()
	await _attendre(0.3)
	_heros.immobiliser()
	_heros.points_de_vie = _heros.points_de_vie_max
	_heros.teleporter(PLACE, Vector3.FORWARD)
	_heros.pouvoirs().manger(fruit)
	_camera.look_at_from_position(PLACE + Vector3(5.5, 2.6, 2.2), PLACE + Vector3(0, 0.9, -2.0))
	_camera.make_current()
	await _attendre(0.4)


# Le bouclier est au bras gauche : on ne le voit que de ce côté.
func _filmer_de_gauche() -> void:
	_camera.look_at_from_position(PLACE + Vector3(-4.0, 1.9, -0.5), PLACE + Vector3(0, 0.9, -2.2))


# Un ennemi solide, `devant` mètres devant le héros.
func _poser(chemin: String, devant: float, cote: float = 0.0) -> Ennemi:
	var ennemi: Ennemi = (load(chemin) as PackedScene).instantiate() as Ennemi
	ennemi.position = PLACE + Vector3(cote, 0.0, -devant)
	Partie.zone_actuelle.add_child(ennemi)
	await get_tree().physics_frame
	ennemi.points_de_vie = PV_DE_L_ESSAI
	return ennemi


# Peu de vie, et aucun coup ne porte : on voit ce que le fruit lui rend.
func _affaiblir_le_heros() -> void:
	_heros.points_de_vie = 50
	_heros.est_intouchable = true


func _enchainer_trois_coups() -> void:
	for _numero: int in 3:
		_appuyer(&"attaquer")
		await _attendre(0.55)


func _coup_contre_le_heros(ennemi: Ennemi, degats: int) -> Coup:
	var coup := Coup.new()
	coup.degats = degats
	coup.direction = (_heros.global_position - ennemi.global_position).normalized()
	coup.attaquant = ennemi
	return coup


# Quand le PC accroche, plusieurs pas de physique passent avant que la touche
# soit lue : le coup arriverait sur un héros qui n'est pas encore en garde.
func _attendre_la_garde() -> void:
	for _pas: int in 60:
		if _heros.combat().est_en_garde:
			return
		await get_tree().physics_frame


# Une touche appuyée puis relâchée, comme si le joueur l'avait fait.
func _appuyer(action: StringName) -> void:
	for appuye: bool in [true, false]:
		var evenement := InputEventAction.new()
		evenement.action = action
		evenement.pressed = appuye
		Input.parse_input_event(evenement)


func _photo_du_coffre(coffre: Coffre, nom: String) -> void:
	_camera.look_at_from_position(coffre.global_position + coffre.global_basis * Vector3(2.2, 1.9, 3.4),
			coffre.global_position + Vector3.UP * 1.1)
	_camera.make_current()
	await _photo(nom)


func _photo_des_autels(autels: Node3D, nom: String) -> void:
	_heros.teleporter(autels.global_position + autels.global_basis.x * 1.2 + Vector3.UP * 0.1, -autels.global_basis.z)
	_camera.look_at_from_position(autels.global_position + autels.global_basis * Vector3(-0.6, 2.4, 4.6),
			autels.global_position + Vector3.UP * 0.9)
	_camera.make_current()
	await _attendre(1.0)
	await _photo(nom)
	_camera.look_at_from_position(autels.global_position + Vector3(0, 24, 0.1), autels.global_position)
	await _photo(nom + "_dessus")


func _photo(nom: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(DOSSIER + nom + ".png")

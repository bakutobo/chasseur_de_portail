extends Node
## EssaiSauvegarde : vérifie tout seul l'écran titre et la sauvegarde, dans le
## vrai jeu, SANS toucher à la vraie partie (il écrit dans un autre fichier,
## `CHEMIN`, et contrôle que la vraie n'a pas bougé).
##
##     godot --headless --audio-driver Dummy --path . res://scenes/outils/essai_sauvegarde/essai_sauvegarde.tscn
##
## Une sauvegarde ne se vérifie qu'en fermant le jeu et en le relançant. Lancé
## sans option, il ouvre donc le jeu une fois par étape (`ETAPES`), l'une après
## l'autre, chacune dans un programme à part, puis il fait le total :
##   - `debut` : pas de sauvegarde, nouvelle partie, achat, fruit, montée de
##     niveau, arrivée à Brumefer, fermeture de la fenêtre ;
##   - `reprise` : tout est revenu ; le boss du château meurt, et on quitte en
##     plein donjon ;
##   - `apres_le_donjon` : reprise dans la dernière ville, avec l'or du boss ;
##     le coffre ne le double pas ; le boss de la mine meurt, Brumefer se rallume ;
##   - `rallumee` : Brumefer est encore rallumée après avoir relancé le jeu ;
##   - `abime` : fichiers coupés, vides, trafiqués ;
##   - `nouvelle_partie` : la confirmation, puis tout repart de zéro ;
##   - `outil` : `principal.tscn` ouvert directement ne lit ni n'écrit rien.
##
## Option, après `--` : `--etape=abime` pour n'en faire qu'une (elle se sert de
## ce que les étapes d'avant ont laissé). `--etape=photos`, avec une vraie
## fenêtre, pose des images dans `captures/essai_sauvegarde/`.

const ETAPES: Array[String] = ["debut", "reprise", "apres_le_donjon", "rallumee", "abime",
		"nouvelle_partie", "outil"]
const SCENE: String = "res://scenes/outils/essai_sauvegarde/essai_sauvegarde.tscn"
const TITRE: String = "res://scenes/titre/titre.tscn"
const PRINCIPAL: String = "res://scenes/principal/principal.tscn"
const VILLE: String = "res://scenes/zones/ville_accueil/ville_accueil.tscn"
const BRUMEFER: String = "res://scenes/zones/brumefer/brumefer.tscn"
const CHATEAU: String = "res://scenes/zones/chateau/chateau.tscn"
const MINE: String = "res://scenes/zones/mine/mine.tscn"
const BOSS: String = "res://scenes/ennemis/chevalier_neant/chevalier_neant.tscn"
const CHEMIN: String = "user://essai_sauvegarde.json"
## Ce que l'étape d'avant a noté, pour comparer après avoir relancé le jeu.
const ATTENDU: String = "user://essai_sauvegarde_attendu.json"
## Ce que chaque programme écrit : on le relit ici, avec ses accents.
const JOURNAL: String = "user://essai_sauvegarde.log"
const DOSSIER: String = "res://captures/essai_sauvegarde/"

var _reussies: int = 0
var _ratees: int = 0
var _niveaux_annonces: int = 0


func _ready() -> void:
	var etape: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--etape="):
			etape = argument.get_slice("=", 1)
	if etape == "":
		_tout_essayer()
		get_tree().quit(0 if _ratees == 0 else 1)
		return
	Sauvegarde.chemin = CHEMIN
	Evenements.niveau_gagne.connect(func(_niveau: int) -> void: _niveaux_annonces += 1)
	await get_tree().process_frame
	await call("_essayer_" + etape)
	await _attendre_les_prechargements()
	print("[essai] FINI %s : %d réussies, %d ratées" % [etape, _reussies, _ratees])
	get_tree().quit()


# --- Le chef d'orchestre : un programme par étape -------------------------------

func _tout_essayer() -> void:
	var vraie: Array = _etat_de_la_vraie_sauvegarde()
	_effacer_les_fichiers_de_l_essai()
	for etape: String in ETAPES:
		OS.execute(OS.get_executable_path(), ["--headless", "--audio-driver", "Dummy",
				"--log-file", ProjectSettings.globalize_path(JOURNAL),
				"--path", ProjectSettings.globalize_path("res://"), SCENE, "--", "--etape=" + etape])
		var est_finie: bool = false
		for ligne: String in FileAccess.get_file_as_string(JOURNAL).split("\n"):
			if ligne.begins_with("[essai] ok"):
				_reussies += 1
			elif ligne.begins_with("[essai] RATÉ"):
				_ratees += 1
			est_finie = est_finie or ligne.begins_with("[essai] FINI")
			if ligne.begins_with("[essai]") or "ERROR" in ligne or "WARNING" in ligne \
					or ligne.strip_edges().begins_with("at:"):
				print(ligne.strip_edges(false, true))
		DirAccess.remove_absolute(JOURNAL)
		if not est_finie:
			_verifier("l'étape %s va jusqu'au bout" % etape, false)
	_effacer_les_fichiers_de_l_essai()
	_verifier("la vraie sauvegarde n'a pas bougé", vraie == _etat_de_la_vraie_sauvegarde(), str(vraie))
	print("[essai] TOTAL : %d vérifications réussies, %d ratées" % [_reussies, _ratees])


func _etat_de_la_vraie_sauvegarde() -> Array:
	var etat: Array = []
	for fin: String in ["", Sauvegarde.FIN_DE_LA_COPIE, Sauvegarde.FIN_DU_BROUILLON, Sauvegarde.FIN_DU_FICHIER_ABIME]:
		var ou: String = Sauvegarde.CHEMIN_NORMAL + fin
		etat.append([FileAccess.get_modified_time(ou), FileAccess.get_md5(ou)] if FileAccess.file_exists(ou) else "absent")
	return etat


func _effacer_les_fichiers_de_l_essai() -> void:
	for ou: String in [ATTENDU, JOURNAL, CHEMIN, CHEMIN + Sauvegarde.FIN_DE_LA_COPIE,
			CHEMIN + Sauvegarde.FIN_DU_BROUILLON, CHEMIN + Sauvegarde.FIN_DU_FICHIER_ABIME]:
		if FileAccess.file_exists(ou):
			DirAccess.remove_absolute(ou)


# --- Les étapes -------------------------------------------------------------------

func _essayer_debut() -> void:
	var titre: Titre = await _ouvrir_le_titre()
	_verifier("sans sauvegarde : pas de « Continuer »", titre._bouton_continuer == null)
	_verifier("la souris est visible", Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	_verifier("« Nouvelle partie » est choisi d'avance", titre._bouton_nouvelle.has_focus())
	_appuyer(&"ui_accept")
	await _attendre_la_zone("VilleAccueil")
	_verifier("l'écran titre a laissé la place au jeu", get_tree().current_scene.name == &"Principal")
	_verifier("l'arrivée en ville sauve", _or_du_fichier() == Partie.OR_DE_DEPART)
	var message: Label = Sauvegarde._message._texte
	_verifier("le message s'affiche", message.text == "Partie sauvegardée")

	# Un achat dans la vraie boutique (le jeu est en pause).
	var boutique := Boutique.new()
	get_tree().root.add_child(boutique)
	boutique._acheter_potion()
	await _images(3)
	_verifier("un achat sauve, or et potion", _or_du_fichier() == 25 and _lu("partie", "potions") == 2,
			"%s or, %s potions" % [_or_du_fichier(), _lu("partie", "potions")])
	boutique.fermer()

	# Deux sauvegardes rapprochées : le message ne s'éteint pas entre les deux.
	await _attendre(0.5)
	var plus_bas: float = message.modulate.a
	for _fois: int in 3:
		Sauvegarde.demander()
		for _image: int in 6:
			await get_tree().process_frame
			plus_bas = minf(plus_bas, message.modulate.a)
	_verifier("le message ne clignote pas", plus_bas > 0.95, "au plus bas : %.2f" % plus_bas)
	await _attendre(3.5)
	_verifier("le message s'efface", message.modulate.a < 0.01)

	_heros().manger_un_fruit("ronce")
	await _images(3)
	_verifier("un fruit mangé en ville sauve", _lu("heros", "fruit") == "ronce")

	# Une partie bien avancée, avec les vraies fonctions du jeu.
	Partie.gagner_experience(400)
	Partie.gagner_or(1234)
	Partie.renforcer_l_epee()
	Partie.renforcer_l_epee()
	Partie.points_de_competence += 3
	Partie.fruits_trouves.append_array(["braise", "ronce"])
	Partie.donjons_liberes.append("DonjonVille")
	Partie.portail_de_la_ville_a_surgi = true
	Partie.cinematique_du_boss_vue = true
	if "possede_l_arc" in Partie:
		Partie.set("possede_l_arc", true)
	_heros().pouvoirs().victoires = {"ronce": 7, "seuil": 2}
	_heros().pouvoirs().boss_vaincus = {"ronce": true}
	await _aller(BRUMEFER)
	_verifier("l'arrivée à Brumefer sauve", _lu("", "derniere_ville") == "Brumefer")
	_verifier("Brumefer est éteinte", (Partie.zone_actuelle as Brumefer).etat == Brumefer.ETEINTE)
	# Brumefer remplit peut-être le carquois un jour : on règle les flèches après.
	if "fleches" in Partie:
		Partie.set("fleches", 7)
	Partie.gagner_or(5)
	_verifier("de l'or gagné n'est pas encore écrit", _or_du_fichier() == Partie.or_ - 5)
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	_verifier("fermer la fenêtre en ville sauve", _or_du_fichier() == Partie.or_)
	_noter()


func _essayer_reprise() -> void:
	var attendu: Dictionary = _notes()
	var titre: Titre = await _ouvrir_le_titre()
	_verifier("« Continuer » est là, choisi d'avance",
			titre._bouton_continuer != null and titre._bouton_continuer.has_focus())
	_verifier("le résumé donne le niveau et l'or", titre._resume() == "Niveau %d  ·  %d pièces d'or" % [
			attendu["partie"]["niveau"], attendu["partie"]["or_"]], titre._resume())
	# On regarde au moment précis où le héros arrive dans la zone.
	var a_l_arrivee: Array = []
	Evenements.zone_changee.connect(func(_zone: Node3D) -> void:
		a_l_arrivee.append(_photo_de_la_partie())
		a_l_arrivee.append(_textes_des_barres()), CONNECT_ONE_SHOT)
	_appuyer(&"ui_accept")
	await _attendre_la_zone("Brumefer")
	_comparer(attendu, a_l_arrivee[0])
	var heros: Heros = _heros()
	var barres: String = "%d / %d | Niveau %d  ·  Rang %s  ·  %d / %d | %d | %d / %d  [C] | Fruit de Ronce  ·  Sève volée" % [
			heros.points_de_vie_max, heros.points_de_vie_max, Partie.niveau, Partie.rang_du_chasseur(),
			Partie.experience, Partie.xp_pour_niveau_suivant(), Partie.or_, Partie.potions, Partie.POTIONS_MAX]
	_verifier("les barres sont justes avant l'arrivée", a_l_arrivee[1] == barres, a_l_arrivee[1])
	await _attendre(1.0)
	_verifier("les barres le restent", _textes_des_barres() == barres, _textes_des_barres())
	_verifier("le héros a toute sa vie", heros.points_de_vie == heros.points_de_vie_max)
	_verifier("aucune montée de niveau annoncée", _niveaux_annonces == 0)

	# Le boss du château. Son or est mis de côté, mais compté dans le fichier.
	await _aller(CHATEAU)
	Partie.potions = 0
	_verifier("dans le donjon, rien n'est écrit", _lu("partie", "potions") == attendu["partie"]["potions"])
	var or_avant: int = Partie.or_
	await _tuer_le_boss()
	_verifier("l'or du boss est mis de côté", Partie.or_du_donjon == 150 and Partie.or_ == or_avant,
			"%d" % Partie.or_du_donjon)
	_verifier("la mort du boss sauve, avec son or", _or_du_fichier() == or_avant + 150)
	_verifier("le château est libéré", _lu("partie", "donjons_liberes") == ["DonjonVille", "Chateau"])
	_verifier("la dernière ville reste Brumefer", _lu("", "derniere_ville") == "Brumefer")
	_verifier("la victoire compte pour le fruit", _lu("heros", "victoires")["ronce"] == 8)
	# Fermer la fenêtre dans le donjon n'écrit rien de plus.
	Partie.or_ += 1000
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	_verifier("fermer dans le donjon n'écrit pas", _or_du_fichier() == or_avant + 150)
	Partie.or_ -= 1000
	_noter()


func _essayer_apres_le_donjon() -> void:
	var attendu: Dictionary = _notes()
	await _ouvrir_le_titre()
	_appuyer(&"ui_accept")
	await _attendre_la_zone("Brumefer")
	_verifier("parti en plein donjon : reprise dans la dernière ville", Partie.zone_actuelle is Brumefer)
	_comparer(attendu, _photo_de_la_partie())
	_verifier("plus d'or en attente", Partie.or_du_donjon == 0)

	# Le même combat jusqu'au coffre : l'or n'est donné qu'une fois.
	var or_avant: int = Partie.or_
	await _aller(CHATEAU)
	await _tuer_le_boss()
	_verifier("mort du boss : + 150 dans le fichier", _or_du_fichier() == or_avant + 150)
	var coffre := Coffre.new()
	coffre.donne_un_fruit = true
	Partie.zone_actuelle.add_child(coffre)
	coffre.ouvrir()
	await _images(3)
	_verifier("le coffre ne double pas l'or", Partie.or_ == or_avant + 150 and _or_du_fichier() == or_avant + 150,
			"%d dans le jeu, %d dans le fichier, %d attendu" % [Partie.or_, _or_du_fichier(), or_avant + 150])
	_verifier("le fruit du coffre est sauvé", (_lu("partie", "fruits_trouves") as Array).size() == 3)
	await _aller(VILLE)
	_verifier("retour en ville : toujours le même or", Partie.or_ == or_avant + 150 and _or_du_fichier() == or_avant + 150)
	_verifier("un donjon n'est noté qu'une fois", Partie.donjons_liberes == (["DonjonVille", "Chateau"] as Array[String]))

	# La mine : son boss n'existe pas encore, on y met celui du château.
	await _aller(BRUMEFER)
	_verifier("Brumefer encore éteinte avant la mine", (Partie.zone_actuelle as Brumefer).etat == Brumefer.ETEINTE)
	await _aller(MINE)
	await _tuer_le_boss()
	_verifier("la mine est libérée", "Mine" in (_lu("partie", "donjons_liberes") as Array))
	await _aller(BRUMEFER)
	_verifier_brumefer_rallumee()
	_verifier("l'or de la mine arrive en sortant", Partie.or_ == or_avant + 300 and _or_du_fichier() == or_avant + 300)


func _essayer_rallumee() -> void:
	await _ouvrir_le_titre()
	_appuyer(&"ui_accept")
	await _attendre_la_zone("Brumefer")
	_verifier_brumefer_rallumee()
	Brumefer.etat_impose = Brumefer.ETEINTE
	await _aller(BRUMEFER)
	_verifier("`etat_impose` passe avant", (Partie.zone_actuelle as Brumefer).etat == Brumefer.ETEINTE)


func _essayer_abime() -> void:
	var bon: String = FileAccess.get_file_as_string(CHEMIN)
	var bonnes: Dictionary = Sauvegarde.lire()
	var copie: String = CHEMIN + Sauvegarde.FIN_DE_LA_COPIE
	var abimes: Dictionary = {
		"coupé au milieu": bon.left(bon.length() / 2), "vide": "", "du charabia": "\u0001{{{ ]]",
		"une liste": "[1, 2]", "un nombre": "3", "sans contenu": "{\"version\": 1}",
		"d'une version plus récente": bon.replace("\"version\": 1", "\"version\": 99"),
	}
	for sorte: String in abimes:
		_ecrire(CHEMIN, abimes[sorte])
		_ecrire(copie, bon)
		_verifier("fichier %s : on lit la copie" % sorte, Sauvegarde.lire() == bonnes)
		_ecrire(copie, abimes[sorte])
		_verifier("les deux %s : rien à reprendre" % sorte, Sauvegarde.lire().is_empty() and not Sauvegarde.continuer())
	DirAccess.remove_absolute(CHEMIN)
	_ecrire(copie, bon)
	_verifier("fichier disparu : on lit la copie", Sauvegarde.lire() == bonnes)

	# Un fichier lisible, mais avec n'importe quoi dedans.
	_ecrire(CHEMIN, JSON.stringify({"version": 1, "derniere_ville": "Atlantide",
			"partie": {"or_": -50, "potions": 400, "palier_epee": "trois", "niveau": 3.0, "experience": 1e300,
				"points_de_competence": null, "fruits_trouves": ["braise", "kiwi", 4, "braise", "echo"],
				"portail_de_la_ville_a_surgi": "oui", "cinematique_du_boss_vue": true, "donjons_liberes": {"a": 1}},
			"heros": {"points_de_vie_max": -3, "force": [], "fruit": "kiwi",
				"victoires": {"ronce": -4, "kiwi": 9}, "boss_vaincus": {"ronce": 1, "echo": true}}}))
	var lu: Dictionary = Sauvegarde.lire()
	var partie: Dictionary = lu["partie"]
	_verifier("ville inconnue : ville de départ", lu["derniere_ville"] == "VilleAccueil")
	_verifier("nombres ramenés dans leurs bornes", partie["or_"] == 3 * Partie.PRIX_POTION and partie["potions"] == Partie.POTIONS_MAX
			and partie["palier_epee"] == 0 and partie["niveau"] == 3 and partie["points_de_competence"] == 0
			and partie["experience"] == Partie.xp_pour_niveau_suivant(3) - 1, str(partie))
	_verifier("les potions en trop sont remboursées, une seule fois", lu["potions_remboursees"] == 3
			and Sauvegarde.lire() == lu)
	_verifier("des entiers, pas des nombres à virgule", partie["niveau"] is int and partie["or_"] is int)
	_verifier("fruits inconnus et doublons ignorés", partie["fruits_trouves"] == (["braise", "echo"] as Array[String])
			and (partie["fruits_trouves"] as Array).get_typed_builtin() == TYPE_STRING)
	_verifier("vrai/faux et listes vérifiés", partie["portail_de_la_ville_a_surgi"] == false
			and partie["cinematique_du_boss_vue"] == true and (partie["donjons_liberes"] as Array).is_empty())
	_verifier("héros vérifié", lu["heros"] == {"points_de_vie_max": 1, "force": 3, "fruit": "",
			"victoires": {"ronce": 0}, "boss_vaincus": {"echo": true}}, str(lu["heros"]))

	# Les deux abîmés : l'écran titre marche, et une nouvelle partie aussi.
	_ecrire(CHEMIN, "{abîmé")
	_ecrire(copie, "{abîmé")
	var titre: Titre = await _ouvrir_le_titre()
	_verifier("deux fichiers abîmés : pas de « Continuer »", titre._bouton_continuer == null)
	titre.queue_free()
	# Fichier abîmé, copie bonne : on continue, et la bonne copie n'est pas perdue.
	_ecrire(copie, bon)
	await _ouvrir_le_titre()
	_appuyer(&"ui_accept")
	await _attendre_la_zone("Brumefer")
	_verifier("on continue depuis la copie", Partie.or_ == bonnes["partie"]["or_"])
	_verifier("la bonne copie n'est pas écrasée par le fichier abîmé", FileAccess.get_file_as_string(copie) == bon)
	_verifier("le fichier est réparé", _or_du_fichier() == Partie.or_)
	_verifier("le fichier abîmé est mis de côté",
			FileAccess.get_file_as_string(CHEMIN + Sauvegarde.FIN_DU_FICHIER_ABIME) == "{abîmé")


func _essayer_nouvelle_partie() -> void:
	var avant: String = FileAccess.get_file_as_string(CHEMIN)
	var titre: Titre = await _ouvrir_le_titre()
	_appuyer(&"ui_down")
	await _images(2)
	_verifier("les flèches changent de choix", titre._bouton_nouvelle.has_focus())
	_appuyer(&"ui_accept")
	await _images(2)
	_verifier("une confirmation est demandée", titre._confirmation.visible and titre._bouton_annuler.has_focus())
	_appuyer(&"ui_cancel")
	await _images(2)
	_verifier("Échap annule", not titre._confirmation.visible and titre._bouton_nouvelle.has_focus())
	_appuyer(&"ui_accept")
	await _images(2)
	_appuyer_sur_la_manette(JOY_BUTTON_B)
	await _images(2)
	_verifier("B annule (manette)", not titre._confirmation.visible)
	_verifier("annuler n'efface rien", FileAccess.get_file_as_string(CHEMIN) == avant)
	_appuyer(&"ui_accept")
	await _images(2)
	_appuyer(&"ui_right")
	await _images(2)
	_verifier("on passe sur « Commencer »", titre._bouton_commencer.has_focus())
	_appuyer(&"ui_accept")
	await _attendre_la_zone("VilleAccueil")
	var neuve: Dictionary = _photo_de_la_partie()
	_verifier("nouvelle partie : valeurs de départ", neuve["partie"] == Sauvegarde._valeurs_de_depart()
			and Partie.or_ == 60 and Partie.potions == 1 and Partie.niveau == 1, str(neuve["partie"]))
	_verifier("nouvelle partie : héros de départ", neuve["heros"] == {"points_de_vie_max": 100, "force": 1,
			"fruit": "", "victoires": {}, "boss_vaincus": {}}, str(neuve["heros"]))
	_verifier("le fichier est remplacé", _or_du_fichier() == 60 and _lu("", "derniere_ville") == "VilleAccueil")


func _essayer_outil() -> void:
	# Une sauvegarde bien différente du départ : si l'outil la lisait, on le verrait.
	_ecrire(CHEMIN, FileAccess.get_file_as_string(CHEMIN).replace("\"or_\": 60", "\"or_\": 777"))
	_verifier("la sauvegarde de l'essai a 777 or", _or_du_fichier() == 777)
	var avant: Array = [FileAccess.get_md5(CHEMIN), FileAccess.get_md5(CHEMIN + Sauvegarde.FIN_DE_LA_COPIE)]
	add_child((load(PRINCIPAL) as PackedScene).instantiate())
	await _attendre_la_zone("VilleAccueil")
	_verifier("un outil ne lit pas la sauvegarde", Partie.or_ == 60 and not Sauvegarde.est_active)
	Partie.acheter_une_potion()
	_heros().manger_un_fruit("echo")
	Evenements.coffre_ouvert.emit()
	Evenements.boss_vaincu.emit()
	await _aller(BRUMEFER)
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	await _images(3)
	_verifier("un outil n'écrit pas la sauvegarde", avant == [FileAccess.get_md5(CHEMIN),
			FileAccess.get_md5(CHEMIN + Sauvegarde.FIN_DE_LA_COPIE)])
	_verifier("un outil n'affiche pas le message", Sauvegarde._message == null)


# Avec une vraie fenêtre : l'écran titre, la confirmation, la ville et son message.
func _essayer_photos() -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	for action: StringName in InputMap.get_actions():
		InputMap.action_erase_events(action)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	_effacer_les_fichiers_de_l_essai()
	var titre: Titre = await _ouvrir_le_titre()
	await _attendre(1.5)
	await _photo("titre_sans_sauvegarde")
	titre.free()
	_ecrire(CHEMIN, JSON.stringify({"version": 1, "derniere_ville": "VilleAccueil", "partie": {"or_": 320,
			"potions": 3, "niveau": 4, "experience": 21, "palier_epee": 1, "fruits_trouves": ["braise"],
			"portail_de_la_ville_a_surgi": true}, "heros": {"points_de_vie_max": 160, "force": 4, "fruit": "braise"}}))
	titre = await _ouvrir_le_titre()
	await _attendre(1.5)
	await _photo("titre")
	titre._demander_une_nouvelle_partie()
	await _attendre(0.3)
	await _photo("titre_confirmation")
	titre._fermer_la_confirmation()
	titre._continuer()
	await _attendre_la_zone("VilleAccueil")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _attendre(2.0)
	Sauvegarde.demander()
	await _attendre(0.8)
	await _photo("ville_message")
	_effacer_les_fichiers_de_l_essai()


# --- Les outils de l'essai ----------------------------------------------------------

func _verifier(quoi: String, est_bon: bool, detail: String = "") -> void:
	if est_bon:
		_reussies += 1
	else:
		_ratees += 1
	print("[essai] %s : %s%s" % ["ok" if est_bon else "RATÉ", quoi, "" if detail == "" else " (" + detail + ")"])


# L'écran titre devient la scène en cours, comme au vrai lancement : c'est elle
# que le jeu remplacera, et l'essai reste à côté.
func _ouvrir_le_titre() -> Titre:
	var titre: Titre = (load(TITRE) as PackedScene).instantiate()
	get_tree().root.add_child(titre)
	get_tree().current_scene = titre
	await _images(3)
	return titre


func _heros() -> Heros:
	return get_tree().get_first_node_in_group(&"heros") as Heros


func _attendre(duree: float) -> void:
	await get_tree().create_timer(duree, true, false, true).timeout


func _images(nombre: int) -> void:
	for _image: int in nombre:
		await get_tree().process_frame


func _attendre_la_zone(nom: String) -> void:
	var limite: int = Time.get_ticks_msec() + 60000
	while Partie.zone_actuelle == null or String(Partie.zone_actuelle.name) != nom:
		if Time.get_ticks_msec() > limite:
			_verifier("la zone %s s'ouvre" % nom, false)
			return
		await get_tree().process_frame
	await _images(3)


func _aller(zone: String) -> void:
	await _attendre_les_prechargements()
	Partie.changer_zone(zone)
	await _attendre(1.0)
	await _attendre_les_prechargements()


# Voir `essai_fruits.gd` : deux lectures en même temps peuvent figer Godot.
func _attendre_les_prechargements() -> void:
	await _attendre(0.3)
	for zone: String in DirAccess.get_directories_at("res://scenes/zones"):
		var chemin: String = "res://scenes/zones/%s/%s.tscn" % [zone, zone]
		while ResourceLoader.load_threaded_get_status(chemin) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await _attendre(0.2)


# Un vrai boss, posé à côté du héros, reçoit un coup mortel du héros.
func _tuer_le_boss() -> void:
	var boss: Ennemi = (load(BOSS) as PackedScene).instantiate() as Ennemi
	Partie.zone_actuelle.add_child(boss)
	boss.global_position = _heros().global_position + Vector3(2.0, 0.0, 0.0)
	await get_tree().physics_frame
	boss.points_de_vie = 1
	var coup := Coup.new()
	coup.degats = 9999
	coup.attaquant = _heros().combat()
	boss.recevoir_coup(coup)
	_verifier("le boss est mort", boss.est_mort)
	await _images(3)


func _verifier_brumefer_rallumee() -> void:
	var ville: Brumefer = Partie.zone_actuelle as Brumefer
	_verifier("Brumefer est rallumée, avec ses habitants", ville.etat == Brumefer.RALLUMEE
			and ville.has_node(^"Habitants/SiRallumee") and not ville.has_node(^"Habitants/SiEteinte"))


# Tout ce qui doit revenir, tel que c'est dans le jeu (pas dans le fichier).
func _photo_de_la_partie() -> Dictionary:
	var partie: Dictionary = {}
	for champ: String in Sauvegarde.CHAMPS_DE_PARTIE:
		if champ in Partie:
			partie[champ] = Partie.get(champ)
	var heros: Heros = _heros()
	return {"partie": partie.duplicate(true), "heros": {
			"points_de_vie_max": heros.points_de_vie_max, "force": heros.combat().force,
			"fruit": heros.pouvoirs().fruit, "victoires": heros.pouvoirs().victoires.duplicate(),
			"boss_vaincus": heros.pouvoirs().boss_vaincus.duplicate()}}


func _comparer(attendu: Dictionary, trouve: Dictionary) -> void:
	for groupe: String in ["partie", "heros"]:
		for champ: String in attendu[groupe]:
			var voulu: Variant = attendu[groupe][champ]
			var lu: Variant = trouve[groupe][champ]
			_verifier("revenu : " + champ, typeof(voulu) == typeof(lu) and voulu == lu, "%s" % [lu])


# On note en format Godot (`var_to_str`), pas en JSON : les types sont gardés.
func _noter() -> void:
	var photo: Dictionary = _photo_de_la_partie()
	photo["partie"]["or_"] += Partie.or_du_donjon
	_ecrire(ATTENDU, var_to_str(photo))


func _notes() -> Dictionary:
	return str_to_var(FileAccess.get_file_as_string(ATTENDU))


func _textes_des_barres() -> String:
	var interface: Node = get_tree().root.find_child("Interface", true, false)
	return " | ".join([(interface.get_node("BarreVie/Texte") as Label).text,
			(interface.get_node("BarreXp/Texte") as Label).text,
			interface.get_node("Bourse")._or.text, interface.get_node("Bourse")._potions.text,
			interface.get_node("BarreCompetences")._titre.text])


# Une valeur telle qu'elle est dans le fichier ; `groupe` vide : tout en haut.
func _lu(groupe: String, champ: String) -> Variant:
	var fichier: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CHEMIN))
	return fichier[champ] if groupe == "" else fichier[groupe][champ]


func _or_du_fichier() -> int:
	return int(_lu("partie", "or_"))


func _ecrire(ou: String, texte: String) -> void:
	var fichier: FileAccess = FileAccess.open(ou, FileAccess.WRITE)
	fichier.store_string(texte)
	fichier.close()


# Une touche appuyée puis relâchée, comme si le joueur l'avait fait.
func _appuyer(action: StringName) -> void:
	for appuye: bool in [true, false]:
		var evenement := InputEventAction.new()
		evenement.action = action
		evenement.pressed = appuye
		Input.parse_input_event(evenement)


func _appuyer_sur_la_manette(bouton: JoyButton) -> void:
	for appuye: bool in [true, false]:
		var evenement := InputEventJoypadButton.new()
		evenement.button_index = bouton
		evenement.pressed = appuye
		Input.parse_input_event(evenement)


func _photo(nom: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(DOSSIER + nom + ".png")

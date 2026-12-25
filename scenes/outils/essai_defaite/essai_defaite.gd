extends Node
## EssaiDefaite : fait tomber le héros encore et encore, et vérifie qu'on peut
## toujours recommencer.
##
##     godot --headless --audio-driver Dummy --fixed-fps 60 --path . res://scenes/outils/essai_defaite/essai_defaite.tscn -- --donjon=Chateau --etape=2 --chutes=20
##
## `--donjon=` : Chateau, Mine ou Ronciere (toute seule, sans autre option). `--etape=` : la salle (1 à 4) ou le boss (5).
## À chaque chute, le héros passe la porte, attend d'être frappé, et tombe pour
## de vrai. On appuie sur « Recommencer », puis on vérifie : debout à la porte,
## toute sa vie, les potions et les flèches de la porte, l'or gardé, personne des
## salles d'avant, celles-ci ouvertes, le boss reposé, la bonne musique, et des
## objets qui ne s'accumulent pas.
##
## Il vérifie aussi le ralenti de la chute (`ChuteAuRalenti`) : le héros et celui
## qui l'a frappé sont à l'image, la caméra n'est pas dans un mur, et le joueur
## retrouve sa caméra, son interface et la vitesse normale. `--photos=/dossier`
## (sans `--headless`) en garde des images, pour les regarder : le coup, la chute, la fin.
##
## `--partout` : il tombe n'importe où dans la salle, pas seulement près de la porte
## (dans un coin, contre un mur, derrière un pilier).
##
## `--essai=parcours` : tout le reste, dans un seul donjon : la porte notée quand
## une salle est nettoyée, la rentrée en ville et le retour à la même porte, la
## partie sauvegardée et relue, le coffre qui attend si l'on quitte avant de
## l'ouvrir, le boss et le héros qui tombent ensemble, le donjon fini qui repart
## du début.
##
## Le programme répond 1 si un contrôle échoue.

const PRINCIPAL: PackedScene = preload("res://scenes/principal/principal.tscn")
const DONJONS: Dictionary = {
	"Chateau": "res://scenes/zones/chateau/chateau.tscn",
	"Mine": "res://scenes/zones/mine/mine.tscn",
	"Ronciere": "res://scenes/zones/ronciere/ronciere.tscn",
}
const DUREE_MAX_D_UNE_CHUTE: float = 60.0
## Avec `--partout`.
const ENDROITS_ESSAYES: int = 5
const DUREE_MAX_A_UN_ENDROIT: float = 15.0
const POTIONS: int = 3
const FLECHES: int = 13
const OR_MIS_DE_COTE: int = 57
const IMAGE: float = 1.0 / 60.0
## Cette fois-là, on passe le ralenti.
const CHUTE_PASSEE: String = "chute 3"
## Les moments photographiés, en images depuis le coup mortel.
const PHOTOS: Dictionary = { "1_coup": 20, "2_chute": 145, "3_fin": 215 }
## Il faut quelques images pour que le brouillard et les ombres se posent.
const IMAGES_AVANT_LA_PHOTO: int = 4

var _heros: Heros
var _ecran: EcranDefaite
var _donjon: String = "Chateau"
# La sauvegarde d'essai : une par donjon, pour lancer les deux en même temps.
var _fichier: String = ""
var _echecs: int = 0
var _coups: Dictionary = {}
var _coup_mortel: Coup = null
var _ralenti: float = 0.0
var _dossier_des_photos: String = ""
var _partout: bool = false
# Ce que la caméra du ralenti a montré, et combien de fois.
var _vues: Dictionary = {}


func _ready() -> void:
	var options: Dictionary = {}
	for argument: String in OS.get_cmdline_user_args():
		var morceaux: PackedStringArray = argument.trim_prefix("--").split("=")
		options[morceaux[0]] = morceaux[1] if morceaux.size() > 1 else ""
	seed(int(options.get("graine", "7")))
	_donjon = options.get("donjon", "Chateau")
	_dossier_des_photos = options.get("photos", "")
	get_viewport().disable_3d = _dossier_des_photos != ""
	_partout = options.has("partout")
	_fichier = "user://essai_defaite_%s.json" % _donjon
	add_child(PRINCIPAL.instantiate())
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	_ecran = find_children("*", "EcranDefaite", true, false)[0]
	Evenements.heros_blesse.connect(func(coup: Coup) -> void: _coup_mortel = coup)
	await _attendre_la_zone("VilleAccueil")
	Partie.portail_de_la_ville_a_surgi = true
	if _donjon == "Ronciere":
		await _le_jardin()   # Pas de salles fermées dans l'arbre : son essai est à part.
	elif options.get("essai", "") == "parcours":
		await _parcours()
	else:
		await _chutes(int(options.get("etape", "1")), int(options.get("chutes", "20")))
	print("[défaite] fini : ", "TOUT EST BON" if _echecs == 0 else "%d ÉCHEC(S)" % _echecs)
	get_tree().quit(1 if _echecs > 0 else 0)


# Les ralentis durent de vraies secondes : ici le jeu va bien plus vite que
# l'horloge, ils ne finiraient jamais. On compte le temps en images.
func _process(_delta: float) -> void:
	_ralenti = maxf(0.0, maxf(_ralenti, Rythme.get("_temps_ralenti")) - IMAGE)
	Rythme.set("_temps_ralenti", _ralenti)


# --- Les chutes à répétition ---------------------------------------------------

func _chutes(etape: int, nombre: int) -> void:
	var echecs_avant: int = _echecs
	var plus_long: float = 0.0
	await _entrer(etape)
	Partie.potions = POTIONS
	Partie.possede_l_arc = true
	Partie.fleches = FLECHES
	_verifier_la_porte(etape, "à l'arrivée")
	var objets: Array[int] = []
	for i: int in nombre:
		var essai: String = "chute %d" % (i + 1)
		if not await _tomber(etape, essai):
			break
		Partie.or_du_donjon = OR_MIS_DE_COTE
		var or_avant: int = Partie.or_
		var debut: int = Time.get_ticks_msec()
		_appuyer(&"ui_accept")
		await _attendre_que(func() -> bool: return not get_tree().paused and not _heros.est_mort, 10.0)
		plus_long = maxf(plus_long, (Time.get_ticks_msec() - debut) / 1000.0)
		await _images(45)
		await _attendre_la_carte()
		_verifier_la_porte(etape, essai)
		_verifier(Partie.or_du_donjon == OR_MIS_DE_COTE and Partie.or_ == or_avant, essai + " : l'or n'est ni payé ni perdu", true)
		objets.append(get_tree().get_node_count())
	print("[défaite]        coups : ", _coups)
	print("[défaite]        ralenti : ", _vues)
	if objets.size() > 2:
		_verifier(objets[-1] <= objets[1] * 1.05 + 20, "les objets ne s'accumulent pas (%d puis %d)" % [objets[1], objets[-1]])
	_verifier(_echecs == echecs_avant and objets.size() == nombre,
			"%s, étape %d : %d chutes, %d retours à la porte (le plus long : %.1f s ici)" % [_donjon, etape, nombre, objets.size(), plus_long])


# Le héros passe la porte, et tombe sous les coups de ceux qui sont là.
func _tomber(etape: int, essai: String) -> bool:
	var seuil: Vector3 = _au_dela_du_seuil(etape)
	_heros.teleporter(seuil, Vector3.FORWARD)
	if etape == 5:
		if not await _attendre_que(func() -> bool: return _boss() != null and _boss().moment == Boss.Moment.MARCHE, 30.0):
			_verifier(false, essai + " : le boss n'attaque pas")
			return false
		# Le boss a déjà perdu de la vie : on doit le retrouver entier.
		_boss().points_de_vie = roundi(_boss().points_de_vie_max * randf_range(0.2, 1.0))
	for i: int in ENDROITS_ESSAYES if _partout else 0:
		await _images(5)
		if _heros.est_mort:
			break
		_heros.teleporter(_quelque_part_dans_la_salle(etape), Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU))
		_heros.points_de_vie = 1
		# Trop loin d'eux, personne ne vient : on essaie ailleurs.
		if await _attendre_que(func() -> bool: return _heros.est_mort, DUREE_MAX_A_UN_ENDROIT):
			break
	await _images(0 if _partout else randi_range(1, 200))
	Partie.potions = 1
	Partie.fleches = 2
	_heros.points_de_vie = 0 if _heros.est_mort else 1
	if not await _attendre_que(func() -> bool: return _heros.est_mort, DUREE_MAX_D_UNE_CHUTE):
		_verifier(false, essai + " : personne ne l'a frappé en %d s, en %s" % [DUREE_MAX_D_UNE_CHUTE, _heros.global_position.snappedf(0.1)])
		return false
	var nom: StringName = _coup_mortel.nom
	_coups[nom] = _coups.get(nom, 0) + 1
	_verifier(NomsDesCoups.COUPS.has(nom), "%s : le coup « %s » a un nom et un conseil" % [essai, nom], true)
	await _verifier_le_ralenti(etape, essai)
	if not await _attendre_que(_ecran.attend_un_choix, 10.0):
		_verifier(false, essai + " : l'écran de défaite ne s'ouvre pas")
		return false
	_verifier(get_tree().paused, essai + " : le jeu est figé", true)
	return true


# Pendant le ralenti : qui est à l'image, et la caméra est-elle à l'air libre ?
func _verifier_le_ralenti(etape: int, essai: String) -> void:
	await _images(3)
	var chutes: Array[Node] = _ecran.find_children("*", "ChuteAuRalenti", false, false)
	if chutes.is_empty():
		_verifier(false, essai + " : pas de ralenti")
		return
	var chute := chutes[0] as ChuteAuRalenti
	var vue: String = "caméra du joueur"
	if chute.est_filmee():
		vue = "héros et adversaire" if chute.adversaire() != null else "héros seul"
	_vues[vue] = _vues.get(vue, 0) + 1
	_verifier(Engine.time_scale < 1.0, essai + " : le temps est ralenti", true)
	if essai == CHUTE_PASSEE and _dossier_des_photos == "":
		await _images(40)
		_appuyer(&"sauter")
		_verifier(await _attendre_que(_ecran.attend_un_choix, 1.0) and _ecran.attend_un_choix(), essai + " : Espace passe le ralenti", true)
		return
	var image: int = 3
	for moment: String in PHOTOS:
		while image < PHOTOS[moment]:
			get_viewport().disable_3d = _dossier_des_photos != "" and image < PHOTOS[moment] - IMAGES_AVANT_LA_PHOTO
			await get_tree().process_frame
			image += 1
		var camera: Camera3D = get_viewport().get_camera_3d()
		_verifier(not chute.est_filmee() or camera.is_position_in_frustum(_heros.global_position + Vector3.UP * 0.4),
				"%s : on voit le héros (%s, %s, %s vu de %s)" % [essai, moment, vue, _heros.global_position.snappedf(0.1), camera.global_position.snappedf(0.1)], true)
		if chute.est_filmee():
			_verifier(not _touche_un_mur(camera.global_position), "%s : la caméra n'est pas dans un mur (%s)" % [essai, moment], true)
			_verifier(not _est_cache(camera.global_position, _heros.global_position + Vector3.UP * 0.4),
					"%s : rien ne cache le héros (%s, %s vu de %s)" % [essai, moment, _heros.global_position.snappedf(0.1), camera.global_position.snappedf(0.1)], true)
		if _dossier_des_photos != "":
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s/%s_%d_%s_%s_%s.jpg" % [_dossier_des_photos,
					_donjon, etape, essai.replace(" ", ""), moment, String(_coup_mortel.nom).replace("/", "-")], 0.85)
	get_viewport().disable_3d = _dossier_des_photos != ""


# Un endroit au hasard où l'on peut marcher, entre la porte de la salle et la suivante.
func _quelque_part_dans_la_salle(etape: int) -> Vector3:
	var seuil: Vector3 = _au_dela_du_seuil(etape)
	var portes: Array = Partie.zone_actuelle.get_script().get_script_constant_map()["PORTES"]
	var fond: float = portes[etape][0].z + 5.0 if etape < 5 else seuil.z - 24.0
	var carte: RID = _heros.get_world_3d().navigation_map
	for i: int in 300:
		var point: Vector3 = NavigationServer3D.map_get_random_point(carte, 1, true)
		if point.z > seuil.z or point.z < fond:
			continue
		var chemin: PackedVector3Array = NavigationServer3D.map_get_path(carte, seuil, point, true)
		if not chemin.is_empty() and chemin[-1].distance_to(point) < 0.5:
			return point + Vector3.UP * 0.1
	return seuil


func _touche_un_mur(point: Vector3) -> bool:
	var boule := SphereShape3D.new()
	boule.radius = 0.15
	var question := PhysicsShapeQueryParameters3D.new()
	question.shape = boule
	question.transform.origin = point
	question.collision_mask = BlocsGris.COUCHE_MONDE | SolDesPieds.COUCHE_CAMERA
	return not _heros.get_world_3d().direct_space_state.intersect_shape(question, 1).is_empty()


func _est_cache(place: Vector3, point: Vector3) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(place, point, BlocsGris.COUCHE_MONDE | SolDesPieds.COUCHE_CAMERA)
	return not _heros.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty()


func _verifier_la_porte(etape: int, quand: String) -> void:
	var zone: Node3D = Partie.zone_actuelle
	var porte: Vector3 = zone.get_script().get_script_constant_map()["PORTES"][etape - 1][0]
	_verifier(String(zone.name) == _donjon, quand + " : dans le bon donjon", true)
	_verifier(_heros.global_position.distance_to(porte) < 1.0 and _heros.is_on_floor(),
			"%s : debout à la porte (%s, voulu %s)" % [quand, _heros.global_position.snappedf(0.1), porte], true)
	_verifier(_heros.direction_regard().dot(Vector3.FORWARD) > 0.95, quand + " : tourné vers la salle", true)
	_verifier(not _heros.est_mort and _heros.points_de_vie == _heros.points_de_vie_max and _heros.peut_agir()
			and not _heros.est_en_cinematique and not get_tree().paused, quand + " : toute sa vie, et la main", true)
	_verifier(_heros.camera().is_current() and _ecran.get_parent().get_node(^"Interface").visible,
			quand + " : sa caméra et son interface", true)
	_verifier(Partie.potions == POTIONS and Partie.fleches == FLECHES, "%s : les potions et les flèches de la porte (%d, %d)"
			% [quand, Partie.potions, Partie.fleches], true)
	_verifier(_ecran.get_parent().get_node("Interface").visible, quand + " : l'interface est là", true)
	_verifier(String(Sons.get("_musique_en_cours")) == String(Sons.get("_musique_de_la_zone")) and Sons.get("_musique_en_cours") != "",
			"%s : la musique du lieu (%s)" % [quand, Sons.get("_musique_en_cours")], true)
	for salle: SalleChateau in _salles():
		_verifier(salle.get("_est_lancee") == (salle.numero < etape), "%s : %s %s" % [quand, salle.nom,
				"reste nettoyée" if salle.numero < etape else "attend"], true)
		for herse: StaticBody3D in salle.get("_herses"):
			_verifier(not herse.visible and (herse.get_child(0) as CollisionShape3D).disabled, "%s : %s est ouverte" % [quand, salle.nom], true)
	# Les statues et les dormeurs des salles à faire sont là ; personne d'autre.
	for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var ennemi := noeud as Ennemi
		if ennemi is Boss:
			_verifier((ennemi as Boss).moment == Boss.Moment.ENTREE and ennemi.points_de_vie == ennemi.points_de_vie_max,
					quand + " : le boss attend, reposé", true)
			continue
		var salle_du_monstre: int = _salle_de(ennemi)
		_verifier(salle_du_monstre >= etape, "%s : %s n'a rien à faire là" % [quand, ennemi.name], true)


# La salle où une créature attend (0 = aucune).
func _salle_de(ennemi: Ennemi) -> int:
	for salle: SalleChateau in _salles():
		if ennemi in salle.get("_statues"):
			return salle.numero
		if salle is SalleMine:
			for groupe: Array in salle.get("_dormeurs"):
				if ennemi in groupe:
					return salle.numero
	return 0


# --- Tout le reste ---------------------------------------------------------------

func _parcours() -> void:
	Sauvegarde.chemin = _fichier
	Sauvegarde.est_active = true
	await _entrer(0)
	_verifier(_heros.global_position.distance_to(_depart()) < 1.0 and Partie.etape_du_donjon(_donjon) == 0, "la première fois, on part du début")
	# On nettoie les salles, une par une ; on tombe dans la troisième.
	for numero: int in [1, 2]:
		await _nettoyer(numero)
		_verifier(Partie.etape_du_donjon(_donjon) == numero + 1, "salle %d nettoyée : on reprendra à la suivante" % numero)
	await _images(5)
	_verifier(Sauvegarde.lire()["partie"]["etapes_des_donjons"].get(_donjon) == 3, "c'est écrit dans la sauvegarde")
	Partie.potions = POTIONS
	Partie.possede_l_arc = true
	Partie.fleches = FLECHES
	await _tomber(3, "salle 3")
	var or_avant: int = Partie.or_
	var mis_de_cote: int = Partie.or_du_donjon
	# Rentrer en ville, à la souris.
	(_ecran.get("_rentrer") as Button).pressed.emit()
	var ville: String = "Brumefer" if _donjon == "Mine" else "VilleAccueil"
	await _attendre_la_zone(ville)
	await _images(120)
	_verifier(not _heros.est_mort and _heros.peut_agir() and not _heros.est_en_cinematique and not get_tree().paused
			and _heros.points_de_vie == _heros.points_de_vie_max, "rentré en ville, debout, toute sa vie")
	_verifier(Partie.or_ == or_avant + mis_de_cote and mis_de_cote > 0, "l'or du donjon est donné (%d)" % mis_de_cote)
	_verifier(Partie.potions == POTIONS, "avec les potions de la porte")
	# On ferme le jeu, on le rouvre : la partie est relue.
	Sauvegarde.ecrire()
	Partie.etapes_des_donjons = {}
	_verifier(Sauvegarde.continuer() and Partie.etape_du_donjon(_donjon) == 3, "après avoir relu la partie, le donjon attend à la salle 3")
	Partie.potions = POTIONS
	Partie.fleches = FLECHES
	await _entrer(-1)
	_verifier_la_porte(3, "de retour dans le donjon")
	for numero: int in [3, 4]:
		await _nettoyer(numero)
	_verifier(Partie.etape_du_donjon(_donjon) == 5, "toutes les salles nettoyées : on reprendra au boss")
	# Le boss, une première fois : sa scène en entier. On tombe : la version courte.
	await _tomber(5, "boss")
	_appuyer(&"ui_accept")
	await _attendre_que(func() -> bool: return not get_tree().paused, 10.0)
	await _images(45)
	_heros.teleporter(_au_dela_du_seuil(5), Vector3.FORWARD)
	var attente: int = Engine.get_physics_frames()
	await _attendre_que(func() -> bool: return _boss().moment == Boss.Moment.MARCHE, 30.0)
	var duree: float = (Engine.get_physics_frames() - attente) / 60.0
	_verifier(duree < 2.0, "le boss reprend le combat en %.1f s" % duree)
	# Ils tombent ensemble : c'est gagné, le héros se relève.
	_heros.points_de_vie = 1
	var coup := Coup.new()
	coup.degats = 99
	coup.nom = &"Rodeur"
	_heros.set("est_intouchable", false)
	_heros.recevoir_coup(coup)
	_verifier(_heros.est_mort, "le héros tombe...")
	_abattre(_boss())
	await _attendre_que(func() -> bool: return not _heros.est_mort, 10.0)
	_verifier(not _heros.est_mort and not get_tree().paused and not _ecran.attend_un_choix(), "... le boss aussi : le héros se relève, sans écran de défaite")
	_verifier(Partie.donjons_liberes.has(_donjon), "la victoire compte")
	if _donjon == "Mine":
		_verifier(Partie.etape_du_donjon(_donjon) == 0, "la mine est finie : elle repartira du début")
		return
	# Le château : on quitte sans avoir ouvert le coffre.
	_verifier(Partie.fruits_trouves.is_empty(), "le coffre n'est pas ouvert")
	await _images(5)
	_verifier(Sauvegarde.lire()["partie"]["etapes_des_donjons"].get(_donjon) == 6, "le butin est noté dans la sauvegarde")
	Sauvegarde.continuer()
	await _aller_en("VilleAccueil")
	await _entrer(-1)
	_verifier(_boss() == null and get_tree().get_nodes_in_group(&"ennemis").is_empty(), "de retour : le trône est vide, plus personne")
	var coffres: Array[Node] = Partie.zone_actuelle.find_children("*", "Coffre", true, false)
	_verifier(coffres.size() == 1, "le coffre attend")
	_heros.teleporter(_au_dela_du_seuil(5), Vector3.FORWARD)
	await _images(60)
	_verifier(not _heros.est_en_cinematique, "la scène du boss ne se relance pas")
	(coffres[0] as Coffre).ouvrir()
	await _images(90)
	_verifier(Partie.fruits_trouves.size() == 1, "il donne son fruit")
	_verifier(Partie.etape_du_donjon(_donjon) == 0 and Sauvegarde.lire()["partie"]["etapes_des_donjons"].is_empty(),
			"le château est fini : il repartira du début")
	await _aller_en("VilleAccueil")
	await _entrer(-1)
	_verifier(_heros.global_position.distance_to(Vector3(0, 0, 40)) < 1.5 and _boss() != null, "et la fois d'après, tout recommence")
	for fin: String in ["", ".copie", ".brouillon"]:
		DirAccess.remove_absolute(_fichier + fin)


# La Roncière : on tombe à chaque étape, puis devant le boss, puis on gagne.
func _le_jardin() -> void:
	Sauvegarde.chemin = _fichier
	Sauvegarde.est_active = true
	for etape: int in [0, 2, 3, 4]:
		await _entrer(etape)
		_heros.points_de_vie = 1
		_blesser(&"Souche")
		_verifier(await _attendre_que(_ecran.attend_un_choix, 10.0), "étape %d : il tombe, l'écran s'ouvre" % etape)
		await _reprendre()
		_verifier_le_retour(etape)
	await _entrer(5)
	_verifier(await _tomber(5, "le Jardinier"), "le Jardinier l'abat (%s)" % _coups)
	_verifier(Partie.etape_du_donjon(_donjon) == 5, "on reprendra au jardin")
	await _reprendre()
	_verifier_le_retour(5)
	_verifier(_boss().moment == Boss.Moment.ENTREE and _boss().points_de_vie == _boss().points_de_vie_max, "le Jardinier boit, reposé")
	_heros.teleporter(_au_dela_du_seuil(5), Vector3.FORWARD)
	var attente: int = Engine.get_physics_frames()
	await _attendre_que(func() -> bool: return _boss().moment == Boss.Moment.MARCHE, 30.0)
	var duree: float = (Engine.get_physics_frames() - attente) / 60.0
	_verifier(duree < 2.0, "il reprend le combat en %.1f s" % duree)
	_heros.points_de_vie = 1
	_blesser(&"Souche")
	_verifier(_heros.est_mort, "le héros tombe...")
	_abattre(_boss())
	await _attendre_que(func() -> bool: return not _heros.est_mort, 10.0)
	_verifier(not _heros.est_mort and not get_tree().paused and not _ecran.attend_un_choix(), "... le boss aussi : le héros se relève, sans écran de défaite")
	_verifier(Partie.donjons_liberes.has(_donjon) and Partie.etape_du_donjon(_donjon) == 0, "la victoire compte, l'arbre repartira du début")
	var coffres: Array[Node] = []
	for i: int in 60 * 12:
		await _images(1)
		coffres = Partie.zone_actuelle.find_children("*", "Coffre", true, false)
		if not coffres.is_empty():
			break
	_verifier(coffres.size() == 1, "le coffre est là")
	(coffres[0] as Coffre).ouvrir()
	await _images(90)
	_verifier("ronce" in Partie.fruits_trouves, "il donne le Fruit de Ronce")
	Sauvegarde.ecrire()
	var lue: Dictionary = Sauvegarde.lire()["partie"]
	_verifier(_donjon in (lue["donjons_liberes"] as Array) and "ronce" in (lue["fruits_trouves"] as Array), "tout est dans la sauvegarde")
	for fin: String in ["", ".copie", ".brouillon"]:
		DirAccess.remove_absolute(_fichier + fin)


func _reprendre() -> void:
	_appuyer(&"ui_accept")
	await _attendre_que(func() -> bool: return not get_tree().paused and not _heros.est_mort, 10.0)
	await _images(45)


func _verifier_le_retour(etape: int) -> void:
	var porte: Vector3 = _depart()
	_verifier(Partie.zone_actuelle is Ronciere and _heros.global_position.distance_to(porte) < 1.0 and _heros.is_on_floor(),
			"étape %d : il se relève à la porte (%s, voulu %s)" % [etape, _heros.global_position.snappedf(0.1), porte.snappedf(0.1)])
	_verifier(_heros.points_de_vie == _heros.points_de_vie_max and _heros.peut_agir() and not _heros.est_en_cinematique,
			"étape %d : toute sa vie, et la main" % etape)


func _blesser(nom: StringName) -> void:
	var coup := Coup.new()
	coup.degats = 99
	coup.nom = nom
	_heros.set("est_intouchable", false)
	_heros.recevoir_coup(coup)


# Entre dans la salle et abat tout le monde, jusqu'à ce qu'elle s'ouvre.
func _nettoyer(numero: int) -> void:
	var salle: SalleChateau = _salles()[numero - 1]
	_heros.teleporter(_au_dela_du_seuil(numero), Vector3.FORWARD)
	var fini: Array[bool] = [false]
	salle.salle_terminee.connect(func(_n: int) -> void: fini[0] = true)
	for i: int in 60 * 60:
		await _images(1)
		_heros.points_de_vie = _heros.points_de_vie_max
		if fini[0]:
			break
		if salle is SalleMine and i == 200:
			salle.set("_endroit_atteint", 9)   # comme s'il était allé partout
			salle.call("_faire_venir")
		if i % 20 == 0 and i > 150:
			for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
				var creature := noeud as Creature
				if creature != null and creature.etat != Creature.Etat.APPARITION and creature.is_physics_processing() \
						and not creature is Boss and (_salle_de(creature) in [0, numero]):
					_abattre(creature)
	_verifier(fini[0], "%s : nettoyée" % salle.nom)
	await _images(120)


func _abattre(ennemi: Ennemi) -> void:
	var coup := Coup.new()
	coup.degats = 99999
	coup.direction = Vector3.FORWARD
	ennemi.recevoir_coup(coup)


# --- Outils --------------------------------------------------------------------------

# Entre dans le donjon à cette étape (-1 : comme la partie le dit).
func _entrer(etape: int) -> void:
	if etape >= 0:
		Partie.etapes_des_donjons = {_donjon: etape} if etape > 0 else {}
		Partie.potions = POTIONS
		Partie.fleches = FLECHES
	Partie.changer_zone(DONJONS[_donjon])
	await _attendre_la_zone(_donjon)
	await _attendre_la_carte()
	await _images(45)


func _aller_en(ville: String) -> void:
	Partie.changer_zone(Sauvegarde.VILLES[ville])
	await _attendre_la_zone(ville)
	await _images(30)


func _depart() -> Vector3:
	return (Partie.zone_actuelle.get_node("DepartHeros") as Node3D).global_position


# Juste après la bande qui ferme la salle.
func _au_dela_du_seuil(etape: int) -> Vector3:
	var fiches: Dictionary = Partie.zone_actuelle.get_script().get_script_constant_map()
	if _donjon == "Ronciere":
		return (Partie.zone_actuelle as Ronciere).milieu_du_jardin() + Vector3(0, 0.05, 9)
	if etape == 5:
		return Vector3(24, -27, -170.0) if _donjon == "Mine" else Chateau.SEUIL_DU_TRONE + Vector3(0, -2, -0.5)
	var salles: Array = fiches["SALLES"] if fiches.has("SALLES") else (Partie.zone_actuelle as Chateau).SALLES
	var seuil: Vector3 = salles[etape - 1]["seuil"]
	var sol := PhysicsRayQueryParameters3D.create(seuil, seuil + Vector3.DOWN * 8.0, 1)
	var touche: Dictionary = _heros.get_world_3d().direct_space_state.intersect_ray(sol)
	return (touche["position"] if not touche.is_empty() else seuil + Vector3.DOWN * 2.0) + Vector3.UP * 0.05


func _salles() -> Array:
	return Partie.zone_actuelle.get("_salles")


func _boss() -> Boss:
	for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
		if noeud is Boss:
			return noeud
	return null


func _appuyer(action: StringName) -> void:
	for est_appuye: bool in [true, false]:
		var appui := InputEventAction.new()
		appui.action = action
		appui.pressed = est_appuye
		Input.parse_input_event(appui)


func _attendre_la_zone(nom: String) -> void:
	await _attendre_que(func() -> bool: return Partie.zone_actuelle != null and String(Partie.zone_actuelle.name) == nom, 60.0)
	await _images(5)


func _attendre_la_carte() -> void:
	var carte := Partie.zone_actuelle.get_node_or_null("Navigation") as NavigationRegion3D
	while carte != null and carte.is_baking():
		await get_tree().process_frame


func _attendre_que(condition: Callable, duree_max: float) -> bool:
	for i: int in roundi(duree_max * 60.0):
		if condition.call():
			return true
		await get_tree().process_frame
	return condition.call()


func _images(nombre: int) -> void:
	for i: int in nombre:
		await get_tree().physics_frame


# `en_silence` : n'écrit que les échecs.
func _verifier(est_bon: bool, quoi: String, en_silence: bool = false) -> void:
	if not est_bon:
		_echecs += 1
	if not est_bon or not en_silence:
		print("[défaite] ", "bon    " if est_bon else "ÉCHEC  ", quoi)

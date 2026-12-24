extends Node3D
## ControleTraversees : cherche tous les moments où une arme entre dans le
## corps de celui qui la tient.
##
## Pourquoi : dans un jeu, rien n'empêche une épée de passer à travers un
## bras ou une jambe. Les gestes viennent d'un animateur (ou de Blender), puis
## on leur ajoute une arme : l'œil finit toujours par voir une lame dans une
## cuisse. Regarder chaque geste à la main, image par image, prendrait des
## heures. Ce contrôle le fait tout seul, en quelques secondes.
##
## Ce qu'il fait :
##   1. il pose le héros (épée en main) puis chaque créature armée de
##      `scenes/ennemis/` ;
##   2. il joue chacun de leurs gestes à 30 images par seconde ;
##   3. à chaque image, il mesure si la lame entre dans le corps (voir
##      `sujet_de_controle.gd` : le corps en saucisses) ;
##   4. il écrit un rapport, du plus grave au moins grave, dans
##      `captures/controles/traversees_<date>.md`.
##
## LANCER LE CONTRÔLE :
##   - dans l'éditeur : ouvrir cette scène et appuyer sur F6. Le contrôle se
##     fait, puis la pire image de chaque geste à corriger s'affiche, avec les
##     capsules du corps (vertes, rouge pour celle qui est traversée) et la
##     lame (jaune). Flèches gauche / droite : geste suivant / précédent.
##   - sans fenêtre (plus rapide), dans un terminal, depuis le dossier du jeu :
##         godot --headless --path . res://scenes/outils/controle_traversees/controle_traversees.tscn
##     On peut ajouter, après `--` :
##         --seuil=3      ne signaler qu'à partir de 3 cm (2 par défaut)
##         --sans-garde   mesurer les gestes bruts, sans la garde de lame du jeu
##                        (`scripts/animation/garde_de_lame.gd`)
##         --sans-fondus  ne pas contrôler les passages d'un geste à l'autre
##         --tout         contrôler TOUS les gestes du héros, même ceux que le
##                        jeu ne joue jamais épée en main
##         --seulement=chevalier_neant   ne contrôler que ce personnage
##         --enveloppe=0.9   un corps plus épais (90 % des points du maillage
##                        dedans au lieu de 50 %) : trouve aussi les lames qui
##                        frôlent l'armure ou les épaulettes
##         --photos=10    (avec fenêtre) photographier les 10 pires gestes
##                        dans captures/controles/, puis quitter

## On ne signale une traversée qu'à partir de cette profondeur, en mètres.
@export var seuil: float = 0.02
## Le nombre d'images par seconde auxquelles on regarde chaque geste.
@export var images_par_seconde: float = 30.0
## Contrôler aussi les gestes que le jeu ne joue jamais épée en main.
@export var tous_les_gestes_du_heros: bool = false
## Contrôler aussi les fondus entre deux gestes des créatures.
@export var controler_les_fondus: bool = true

const DOSSIER_DES_ENNEMIS: String = "res://scenes/ennemis/"
const DOSSIER_DU_RAPPORT: String = "res://captures/controles/"
## Dans le rapport détaillé, on garde au plus ce nombre de lignes.
const LIGNES_DETAILLEES_MAX: int = 200
## Les gestes de la cinématique du château : joués l'un après l'autre par
## `entree_du_boss.gd`, jamais mélangés avec un geste de combat. Et après
## « mort », il n'y a plus de fondu. On ne contrôle donc pas ces fondus-là.
const GESTES_SANS_FONDU: Array[StringName] = [&"assis", &"se_lever", &"marche_lente"]
const GESTES_DE_FIN: Array[StringName] = [&"mort"]
## Dans le rapport, on liste au plus ce nombre de fondus à corriger.
const FONDUS_LISTES_MAX: int = 40
## On attend au plus ce nombre d'images du moteur qu'une pose soit prête.
const IMAGES_D_ATTENTE_MAX: int = 3

## Les couleurs du mode visuel.
const COULEUR_CORPS: Color = Color(0.2, 1.0, 0.4, 0.22)
const COULEUR_TRAVERSE: Color = Color(1.0, 0.15, 0.1, 0.55)
const COULEUR_LAME: Color = Color(1.0, 0.85, 0.1, 1.0)

# Une ligne par image où une lame est dans le corps :
# { personnage, geste, image, temps, os, lame, profondeur }.
var _traversees: Array[Dictionary] = []
# Une ligne par geste contrôlé : { personnage, geste, images, images_touchees,
# pire (la pire traversée du geste, ou un dictionnaire vide) }.
var _gestes: Array[Dictionary] = []
# Pareil pour les fondus d'un geste à l'autre (seulement ceux à corriger).
var _fondus: Array[Dictionary] = []
var _fondus_controles: int = 0
# Ce que le squelette vient de mesurer (rempli pendant `skeleton_updated`).
var _derniere_mesure: Array[Dictionary] = []
var _mesure_faite: bool = false

# Le mode visuel.
var _a_montrer: Array[Dictionary] = []
var _numero_montre: int = 0
var _sujet_montre: SujetDeControle = null
var _dessins: Node3D = null
var _texte: Label = null
var _camera: Camera3D = null


func _ready() -> void:
	Heros.renait_tout_seul = true   # sans l'écran de défaite
	var options: Dictionary = _lire_les_options()
	if options.has("seuil"):
		seuil = float(options["seuil"]) / 100.0
	if options.has("enveloppe"):
		CorpsEnCapsules.part_des_points_dedans = clampf(float(options["enveloppe"]), 0.1, 1.0)
	if options.has("sans-garde"):
		SujetDeControle.sans_garde = true
	if options.has("sans-fondus"):
		controler_les_fondus = false
	if options.has("tout"):
		tous_les_gestes_du_heros = true
	var seulement: String = options.get("seulement", "")
	var sans_fenetre: bool = DisplayServer.get_name() == "headless"

	print("Contrôle des traversées : seuil %.1f cm, %d images par seconde" % [seuil * 100.0, images_par_seconde])
	var debut: int = Time.get_ticks_msec()
	for chemin: String in _personnages_a_controler():
		if seulement != "" and chemin.get_file().get_basename() != seulement:
			continue
		await _controler(chemin)
	print("Contrôle fini en %.1f s." % ((Time.get_ticks_msec() - debut) / 1000.0))

	var rapport: String = _ecrire_le_rapport()
	_afficher_le_resume(rapport)

	if sans_fenetre:
		get_tree().quit()
		return
	_preparer_le_mode_visuel()
	if options.has("photos"):
		await _prendre_les_photos(int(options["photos"]))
		get_tree().quit()


# --- Le contrôle -------------------------------------------------------------

# Le héros d'abord, puis chaque créature (une scène par dossier d'ennemi).
func _personnages_a_controler() -> Array[String]:
	var chemins: Array[String] = ["heros"]
	for dossier: String in DirAccess.get_directories_at(DOSSIER_DES_ENNEMIS):
		var scene: String = DOSSIER_DES_ENNEMIS + dossier + "/" + dossier + ".tscn"
		if ResourceLoader.exists(scene):
			chemins.append(scene)
	return chemins


func _preparer(chemin: String) -> SujetDeControle:
	if chemin == "heros":
		return SujetDeControle.depuis_le_heros(self, tous_les_gestes_du_heros)
	return SujetDeControle.depuis_une_creature(chemin, self)


func _controler(chemin: String) -> void:
	var sujet: SujetDeControle = _preparer(chemin)
	if sujet == null:
		print("  %s : pas d'arme tenue, on passe." % chemin.get_file().get_basename())
		return
	sujet.squelette.skeleton_updated.connect(_quand_le_squelette_est_pret.bind(sujet))
	var gestes_a_corriger: int = 0
	for geste: StringName in sujet.gestes:
		var bilan: Dictionary = await _controler_un_geste(sujet, geste)
		_gestes.append(bilan)
		if not (bilan["pire"] as Dictionary).is_empty():
			gestes_a_corriger += 1
	# Les fondus : dans le jeu, une créature passe d'un geste à l'autre en
	# 0,12 s (`Creature.FONDU_ANIMATION`). Pendant ce mélange, le bras peut
	# prendre un chemin qu'aucun des deux gestes n'a prévu.
	var fondus_a_corriger: int = 0
	if controler_les_fondus and not sujet.est_le_heros:
		for depart: StringName in sujet.gestes:
			for arrivee: StringName in sujet.gestes:
				if depart == arrivee or GESTES_DE_FIN.has(depart) \
						or GESTES_SANS_FONDU.has(depart) or GESTES_SANS_FONDU.has(arrivee) \
						or DeplacementAnime.duree_du_fondu(depart, arrivee) <= 0.0:
					continue
				var bilan: Dictionary = await _controler_un_geste(sujet, arrivee, depart)
				_fondus_controles += 1
				if not (bilan["pire"] as Dictionary).is_empty():
					_fondus.append(bilan)
					fondus_a_corriger += 1
	print("  %s : %d gestes, %d à corriger, %d fondus à corriger (%d capsules, lame : %s)" % [sujet.nom,
			sujet.gestes.size(), gestes_a_corriger, fondus_a_corriger, sujet.capsules.size(),
			", ".join(sujet.lames.map(func(lame: Dictionary) -> String: return lame["nom"]))])
	sujet.racine.queue_free()
	await get_tree().process_frame


# Regarde un geste image par image. Avec `depart`, on regarde plutôt le fondu
# du geste `depart` (pris à sa fin) vers le geste `geste`.
func _controler_un_geste(sujet: SujetDeControle, geste: StringName, depart: StringName = &"") -> Dictionary:
	var est_un_fondu: bool = depart != &""
	# Un fondu dure ce que le jeu lui donne (0 = enchaîné sans fondu : rien à voir).
	var duree: float = DeplacementAnime.duree_du_fondu(depart, geste) if est_un_fondu \
			else sujet.joueur.get_animation(geste).length
	var nombre_d_images: int = floori(duree * images_par_seconde) + 1
	var nom: String = (String(depart) + " → " + String(geste)) if est_un_fondu else String(geste)
	var bilan: Dictionary = {
		"personnage": sujet.nom, "geste": nom, "depart": depart, "arrivee": geste,
		"images": nombre_d_images, "images_touchees": 0, "pire": {},
	}
	sujet.oublier_la_garde()
	for image: int in nombre_d_images:
		var temps: float = minf(image / images_par_seconde, duree)
		_mesure_faite = false
		if est_un_fondu:
			sujet.poser_un_fondu(depart, geste, temps, 1.0 / images_par_seconde)
		else:
			sujet.poser(geste, temps, 1.0 / images_par_seconde)
		# La pose n'est prête qu'à l'image suivante du moteur. Si le squelette
		# ne s'est pas recalculé (la pose n'a pas changé), on mesure nous-mêmes.
		var attente: int = 0
		while not _mesure_faite and attente < IMAGES_D_ATTENTE_MAX:
			await get_tree().process_frame
			attente += 1
		if not _mesure_faite:
			_derniere_mesure = sujet.mesurer()
		var touchee: bool = false
		for mesure: Dictionary in _derniere_mesure:
			if mesure["profondeur"] < seuil:
				continue
			touchee = true
			var traversee: Dictionary = {
				"personnage": sujet.nom, "geste": nom, "image": image,
				"temps": temps, "os": mesure["os"], "lame": mesure["lame"],
				"profondeur": mesure["profondeur"],
			}
			_traversees.append(traversee)
			var pire: Dictionary = bilan["pire"]
			if pire.is_empty() or traversee["profondeur"] > pire["profondeur"]:
				bilan["pire"] = traversee
		if touchee:
			bilan["images_touchees"] += 1
	return bilan


# Le squelette vient de calculer sa pose (avec les corrections du bras) :
# c'est le seul moment où on peut la lire en entier.
func _quand_le_squelette_est_pret(sujet: SujetDeControle) -> void:
	_derniere_mesure = sujet.mesurer()
	_mesure_faite = true


# --- Le rapport --------------------------------------------------------------

func _ecrire_le_rapport() -> String:
	var a_corriger: Array[Dictionary] = _gestes.filter(
			func(bilan: Dictionary) -> bool: return not (bilan["pire"] as Dictionary).is_empty())
	a_corriger.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a["pire"]["profondeur"] > b["pire"]["profondeur"])
	_traversees.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a["profondeur"] > b["profondeur"])
	_fondus.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a["pire"]["profondeur"] > b["pire"]["profondeur"])

	var date: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var lignes: PackedStringArray = PackedStringArray()
	lignes.append("# Contrôle des traversées — %s" % date)
	lignes.append("")
	lignes.append("Une lame « traverse » quand elle entre de plus de **%.1f cm** dans une capsule du corps" % (seuil * 100.0))
	lignes.append("(voir `scenes/outils/controle_traversees/sujet_de_controle.gd`). Gestes regardés à %d images/s." % images_par_seconde)
	lignes.append("")
	lignes.append("**%d gestes contrôlés : %d propres, %d à corriger.**" % [_gestes.size(),
			_gestes.size() - a_corriger.size(), a_corriger.size()])
	lignes.append("**%d fondus d'un geste à l'autre contrôlés (créatures, durées du jeu : `DeplacementAnime.duree_du_fondu`) : %d à corriger.**" % [
			_fondus_controles, _fondus.size()])
	lignes.append("")
	lignes.append("## Les gestes à corriger, du plus grave au moins grave")
	lignes.append("")
	lignes.append("| # | Personnage | Geste | Pire image | Temps (s) | Os traversé | Profondeur (cm) | Images touchées |")
	lignes.append("|---|---|---|---|---|---|---|---|")
	for numero: int in a_corriger.size():
		var bilan: Dictionary = a_corriger[numero]
		var pire: Dictionary = bilan["pire"]
		lignes.append("| %d | %s | %s | %d | %.2f | %s | %.1f | %d / %d |" % [numero + 1,
				bilan["personnage"], bilan["geste"], pire["image"], pire["temps"], pire["os"],
				pire["profondeur"] * 100.0, bilan["images_touchees"], bilan["images"]])
	lignes.append("")
	lignes.append("## Les fondus à corriger (les %d pires)" % FONDUS_LISTES_MAX)
	lignes.append("")
	lignes.append("Un fondu, c'est le mélange de 0,12 s quand une créature passe d'un geste à l'autre.")
	lignes.append("Quand les deux gestes sont propres mais pas le fondu, le bras passe à travers le corps")
	lignes.append("pour aller d'une pose à l'autre : il faut rapprocher la fin du premier geste du début du second.")
	lignes.append("")
	lignes.append("| # | Personnage | Fondu | Pire image | Os traversé | Profondeur (cm) |")
	lignes.append("|---|---|---|---|---|---|")
	for numero: int in mini(FONDUS_LISTES_MAX, _fondus.size()):
		var bilan: Dictionary = _fondus[numero]
		var pire: Dictionary = bilan["pire"]
		lignes.append("| %d | %s | %s | %d | %s | %.1f |" % [numero + 1, bilan["personnage"],
				bilan["geste"], pire["image"], pire["os"], pire["profondeur"] * 100.0])
	lignes.append("")
	lignes.append("## Les gestes propres")
	lignes.append("")
	for bilan: Dictionary in _gestes:
		if (bilan["pire"] as Dictionary).is_empty():
			lignes.append("- %s : %s" % [bilan["personnage"], bilan["geste"]])
	lignes.append("")
	lignes.append("## Le détail, image par image (les %d pires)" % LIGNES_DETAILLEES_MAX)
	lignes.append("")
	lignes.append("| Personnage | Geste | Image | Os traversé | Lame | Profondeur (cm) |")
	lignes.append("|---|---|---|---|---|---|")
	for traversee: Dictionary in _traversees.slice(0, LIGNES_DETAILLEES_MAX):
		lignes.append("| %s | %s | %d | %s | %s | %.1f |" % [traversee["personnage"],
				traversee["geste"], traversee["image"], traversee["os"], traversee["lame"],
				traversee["profondeur"] * 100.0])

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER_DU_RAPPORT))
	var chemin: String = DOSSIER_DU_RAPPORT + "traversees_%s.md" % date
	var fichier: FileAccess = FileAccess.open(chemin, FileAccess.WRITE)
	if fichier == null:
		push_error("Impossible d'écrire le rapport : " + chemin)
		return ""
	fichier.store_string("\n".join(lignes) + "\n")
	fichier.close()
	_a_montrer = a_corriger + _fondus
	return chemin


func _afficher_le_resume(chemin_du_rapport: String) -> void:
	print("")
	var gestes_a_corriger: int = _a_montrer.size() - _fondus.size()
	print("%d gestes contrôlés : %d propres, %d à corriger." % [_gestes.size(),
			_gestes.size() - gestes_a_corriger, gestes_a_corriger])
	print("%d fondus contrôlés : %d à corriger." % [_fondus_controles, _fondus.size()])
	print("Les 10 pires gestes :")
	for bilan: Dictionary in _a_montrer.slice(0, mini(10, gestes_a_corriger)):
		var pire: Dictionary = bilan["pire"]
		print("  %5.1f cm  %-16s %-28s image %3d  %s" % [pire["profondeur"] * 100.0,
				bilan["personnage"], bilan["geste"], pire["image"], pire["os"]])
	print("Les 5 pires fondus :")
	for bilan: Dictionary in _fondus.slice(0, 5):
		var pire: Dictionary = bilan["pire"]
		print("  %5.1f cm  %-16s %-28s image %3d  %s" % [pire["profondeur"] * 100.0,
				bilan["personnage"], bilan["geste"], pire["image"], pire["os"]])
	print("Rapport : " + ProjectSettings.globalize_path(chemin_du_rapport))


# --- Le mode visuel ------------------------------------------------------------

func _preparer_le_mode_visuel() -> void:
	var soleil: DirectionalLight3D = DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	add_child(soleil)
	var monde: WorldEnvironment = WorldEnvironment.new()
	monde.environment = Environment.new()
	monde.environment.background_mode = Environment.BG_COLOR
	monde.environment.background_color = Color(0.13, 0.14, 0.17)
	monde.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	monde.environment.ambient_light_color = Color(0.6, 0.6, 0.65)
	add_child(monde)
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.current = true
	_dessins = Node3D.new()
	add_child(_dessins)
	var calque: CanvasLayer = CanvasLayer.new()
	add_child(calque)
	_texte = Label.new()
	_texte.position = Vector2(16.0, 12.0)
	_texte.add_theme_font_size_override(&"font_size", 20)
	_texte.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_texte.add_theme_constant_override(&"outline_size", 6)
	calque.add_child(_texte)
	if _a_montrer.is_empty():
		_texte.text = "Aucune traversée au-dessus de %.1f cm. Tout est propre !" % (seuil * 100.0)
		return
	await _montrer(0)


func _unhandled_input(evenement: InputEvent) -> void:
	if _a_montrer.is_empty() or not evenement.is_pressed():
		return
	if evenement.is_action(&"ui_right"):
		_montrer((_numero_montre + 1) % _a_montrer.size())
	elif evenement.is_action(&"ui_left"):
		_montrer((_numero_montre - 1 + _a_montrer.size()) % _a_montrer.size())


# Pose le personnage à la pire image du geste n° `numero`, et dessine tout.
func _montrer(numero: int) -> void:
	_numero_montre = numero
	var bilan: Dictionary = _a_montrer[numero]
	var pire: Dictionary = bilan["pire"]
	var chemin: String = "heros" if bilan["personnage"] == "heros" \
			else DOSSIER_DES_ENNEMIS + bilan["personnage"] + "/" + bilan["personnage"] + ".tscn"
	if _sujet_montre == null or _sujet_montre.nom != bilan["personnage"]:
		if _sujet_montre != null:
			_sujet_montre.racine.queue_free()
		_sujet_montre = _preparer(chemin)
		_sujet_montre.passer_en_mode_affichage()
	if bilan["depart"] != &"":
		_sujet_montre.poser_un_fondu(bilan["depart"], bilan["arrivee"], pire["temps"])
	else:
		_sujet_montre.poser(bilan["arrivee"], pire["temps"])
	# On attend que le squelette ait pris la pose avant de dessiner.
	await _sujet_montre.squelette.skeleton_updated
	_dessiner(_sujet_montre, pire["os"])
	_texte.text = "%d / %d   %s — %s\nimage %d (%.2f s) : la lame entre de %.1f cm dans : %s\n(flèches gauche / droite : geste suivant)" % [
			numero + 1, _a_montrer.size(), bilan["personnage"], bilan["geste"],
			pire["image"], pire["temps"], pire["profondeur"] * 100.0, pire["os"]]
	_placer_la_camera(_sujet_montre)


func _dessiner(sujet: SujetDeControle, os_traverse: String) -> void:
	for ancien: Node in _dessins.get_children():
		ancien.queue_free()
	for capsule: Dictionary in sujet.capsules:
		var bouts: Array[Vector3] = sujet.position_de_la_capsule(capsule)
		var rayon: float = sujet.rayon_de_la_capsule(capsule)
		var couleur: Color = COULEUR_TRAVERSE if capsule["nom"] == os_traverse else COULEUR_CORPS
		_ajouter_un_baton(bouts[0], bouts[1], rayon, couleur, true)
	for lame: Dictionary in sujet.lames:
		var bouts: Array[Vector3] = sujet.position_de_la_lame(lame)
		_ajouter_un_baton(bouts[0], bouts[1], 0.012, COULEUR_LAME, false)


# Une capsule (ou un fin bâton) entre deux points.
func _ajouter_un_baton(a: Vector3, b: Vector3, rayon: float, couleur: Color, arrondi: bool) -> void:
	var longueur: float = a.distance_to(b)
	var forme: PrimitiveMesh
	if arrondi:
		var capsule: CapsuleMesh = CapsuleMesh.new()
		capsule.radius = rayon
		capsule.height = longueur + rayon * 2.0
		forme = capsule
	else:
		var cylindre: CylinderMesh = CylinderMesh.new()
		cylindre.top_radius = rayon
		cylindre.bottom_radius = rayon
		cylindre.height = longueur
		forme = cylindre
	var matiere: StandardMaterial3D = StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = couleur
	if couleur.a < 1.0:
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		matiere.no_depth_test = true
	else:
		matiere.no_depth_test = true
		matiere.render_priority = 1
	forme.material = matiere
	var dessin: MeshInstance3D = MeshInstance3D.new()
	dessin.mesh = forme
	dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sens: Vector3 = Vector3.UP if longueur < 0.001 else (b - a) / longueur
	_dessins.add_child(dessin)
	dessin.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, sens)), (a + b) * 0.5)


# La caméra regarde le personnage de trois quarts, d'assez loin pour tout voir.
func _placer_la_camera(sujet: SujetDeControle) -> void:
	var boite: AABB = AABB()
	var premier: bool = true
	for capsule: Dictionary in sujet.capsules:
		for bout: Vector3 in sujet.position_de_la_capsule(capsule):
			boite = AABB(bout, Vector3.ZERO) if premier else boite.expand(bout)
			premier = false
	for lame: Dictionary in sujet.lames:
		for bout: Vector3 in sujet.position_de_la_lame(lame):
			boite = boite.expand(bout)
	var centre: Vector3 = boite.get_center()
	var distance: float = maxf(boite.size.length() * 1.1, 2.0)
	_camera.global_position = centre + Vector3(0.7, 0.35, 1.0).normalized() * distance
	_camera.look_at(centre)


# Photographie les pires gestes, un fichier par geste.
func _prendre_les_photos(combien: int) -> void:
	for numero: int in mini(combien, _a_montrer.size()):
		await _montrer(numero)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var photo: Image = get_viewport().get_texture().get_image()
		var nom: String = "traversee_%02d_%s_%s.png" % [numero + 1, _a_montrer[numero]["personnage"],
				String(_a_montrer[numero]["geste"]).replace("/", "_").replace(" → ", "_vers_")]
		photo.save_png(ProjectSettings.globalize_path(DOSSIER_DU_RAPPORT + nom))
	print("Photos rangées dans " + ProjectSettings.globalize_path(DOSSIER_DU_RAPPORT))


# Les options écrites après `--` dans la ligne de commande.
func _lire_les_options() -> Dictionary:
	var options: Dictionary = {}
	for argument: String in OS.get_cmdline_user_args():
		var morceaux: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[morceaux[0]] = morceaux[1] if morceaux.size() > 1 else ""
	return options

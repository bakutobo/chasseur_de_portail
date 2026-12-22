extends Node3D
## ControleDecor : cherche les objets du décor qu'on voit mais qui n'arrêtent
## rien, et les endroits où les habitants marchent dedans.
##
## Pourquoi : le décor de la ville sort de Blender en un seul fichier, avec
## des boîtes invisibles pour les murs (`Collisions-colonly`). Tout ce qui
## n'a pas reçu de boîte (un pot de fleurs, un puits, un tronc d'arbre...)
## se laisse traverser : par le héros, et par les habitants, qui suivent leur
## chemin sans rien regarder.
##
## Comment : les objets sont fondus ensemble dans de grands morceaux de
## maillage, on ne peut pas les lister par leur nom. On quadrille donc le sol
## (un carré tous les `PAS` mètres) et, pour chaque carré, on se demande :
##   - est-ce qu'on VOIT quelque chose entre les chevilles et la tête
##     (entre `HAUT_DES_CHEVILLES` et `HAUT_DE_LA_TETE`) ?
##   - est-ce que quelque chose ARRÊTE le héros à cet endroit (une collision) ?
## Un carré « vu mais pas solide » est un trou à boucher. Les carrés voisins
## sont regroupés : chaque groupe est un objet.
## Puis on suit chaque chemin d'habitant (les `Path3D`) et chaque cercle où
## une poule se promène, avec l'épaisseur d'un corps (`RAYON_D_UN_CORPS`),
## et on note les endroits où le corps entre dans un objet ou un mur.
##
## LANCER :
##   - dans l'éditeur : ouvrir cette scène, F6 ;
##   - sans fenêtre, depuis le dossier du jeu :
##         godot --headless --path . res://scenes/outils/controle_decor/controle_decor.tscn
##     Après `--` :
##         --zone=ville     seulement la ville (ou --zone=chateau)
##         --generer        écrit aussi le `decor_solide.tscn` de chaque zone contrôlée
##                          (à côté de sa scène) : une boîte pour chaque objet sans collision
## Le rapport va dans `captures/controles/decor_<date>.md`.
##
## LES ÉTAGES (tableau `NIVEAUX`) : le rez-de-chaussée d'abord, puis chaque autre
## endroit où l'on marche (au château : les bas-côtés du hall sous les balcons,
## l'escalier, les balcons, la galerie, le colimaçon, la crypte, le passage).
## Là, un plafond cache le ciel : on part d'un point où l'on se tient, on avance
## de carré en carré comme quelqu'un qui marche, et le sol de chaque carré est
## la collision sous ses pieds (une marche, une rampe, une dalle).

const ZONES: Dictionary = {
	"ville": "res://scenes/zones/ville_accueil/ville_accueil.tscn",
	"chateau": "res://scenes/zones/chateau/chateau.tscn",
}
const DOSSIER_DU_RAPPORT: String = "res://captures/controles/"
## Les boîtes générées de chaque zone.
const SCENES_GENEREES: Dictionary = {
	"ville": "res://scenes/zones/ville_accueil/decor_solide.tscn",
	"chateau": "res://scenes/zones/chateau/decor_solide.tscn",
}

## Les autres endroits où l'on marche, zone par zone : un `depart` (debout, là),
## et la `boite` où l'on reste (coin le plus bas, puis taille).
const NIVEAUX: Dictionary = {
	"ville": [
		{"nom": "ville haute", "depart": Vector3(0.0, 3.2, -28.0), "boite": AABB(Vector3(-30.0, 2.6, -49.5), Vector3(60.0, 1.6, 24.6))},
	],
	"chateau": [
		{"nom": "bas-côté gauche du hall", "depart": Vector3(-7.4, 0.0, -45.0), "boite": AABB(Vector3(-14.0, -0.5, -68.0), Vector3(6.4, 1.5, 36.5))},
		{"nom": "bas-côté droit du hall", "depart": Vector3(7.4, 0.0, -45.0), "boite": AABB(Vector3(7.0, -0.5, -68.0), Vector3(7.0, 1.5, 36.5))},
		{"nom": "escalier du hall, palier et balcons", "depart": Vector3(0.0, 0.2, -50.4), "boite": AABB(Vector3(-14.0, 0.05, -68.0), Vector3(28.0, 7.5, 34.0))},
		{"nom": "galerie", "depart": Vector3(0.0, 6.4, -72.0), "boite": AABB(Vector3(-8.0, 5.9, -95.4), Vector3(16.0, 1.5, 28.4))},
		{"nom": "colimaçon, premier tour", "depart": Vector3(0.0, 6.4, -96.8), "boite": AABB(Vector3(-5.4, -0.55, -105.4), Vector3(10.8, 7.2, 10.8))},
		{"nom": "colimaçon, second tour", "depart": Vector3(0.0, -3.0, -103.4), "boite": AABB(Vector3(-5.4, -3.5, -105.4), Vector3(10.8, 3.2, 10.8))},
		{"nom": "crypte", "depart": Vector3(0.0, -3.0, -108.0), "boite": AABB(Vector3(-10.0, -3.5, -128.4), Vector3(20.0, 1.5, 23.8))},
		{"nom": "passage et antichambre", "depart": Vector3(0.0, -2.8, -129.4), "boite": AABB(Vector3(-6.6, -3.5, -143.5), Vector3(13.2, 5.0, 15.1))},
	],
}
## D'un carré au suivant, on ne monte ou ne descend pas plus que ça (en mètres).
const MARCHE_MAXIMUM: float = 0.3

## La taille d'un carré du quadrillage (en mètres).
const PAS: float = 0.15
## La tranche de hauteur où un objet gêne un passant.
const HAUT_DES_CHEVILLES: float = 0.15
const HAUT_DE_LA_TETE: float = 1.7
## Les collisions sont cherchées depuis cette hauteur (au-dessus des toits bas).
const HAUT_DU_CIEL: float = 30.0
## La moitié de l'épaisseur d'un habitant.
const RAYON_D_UN_CORPS: float = 0.3
## Pour regarder marcher les habitants : combien de temps de jeu, à quelle
## vitesse (×4 : 40 s de jeu en 10 s), et à quelle distance du milieu de son
## corps un objet compte comme « traversé » (un peu moins que l'épaisseur du
## corps : frôler un objet n'est pas le traverser).
const DUREE_DE_LA_PROMENADE: float = 40.0
const ACCELERATION_DU_TEMPS: float = 4.0
const RAYON_TRAVERSE: float = 0.18
## Pour regarder les poules et les pigeons : un faux héros leur court après.
## Il reste d'abord près des pigeons (ils s'envolent), puis traverse le
## poulailler dans tous les sens (pendant ce temps les pigeons se reposent).
const DUREE_DES_ANIMAUX: float = 160.0
const DUREE_CHEZ_LES_PIGEONS: float = 4.0
const DUREE_CHEZ_LES_POULES: float = 22.0
const VITESSE_DU_FAUX_HEROS: float = 3.0
## La moitié de l'épaisseur d'une poule ou d'un pigeon.
const RAYON_D_UN_ANIMAL: float = 0.12
## Au-dessus de cette hauteur, un pigeon vole.
const HAUTEUR_DE_VOL_MINIMUM: float = 0.2
## Un objet plus petit que ça (en carrés) est ignoré (une marche, un bord).
const CARRES_MINIMUM: int = 3
## Autour d'une collision, la boîte est souvent un peu plus petite que le
## dessin : on accepte cette marge (en carrés) avant de parler de trou.
const MARGE_DE_COLLISION: int = 2
## Les objets plus bas que ça (une pierre, une marche) ne reçoivent pas de
## boîte solide (une boîte si basse ferait trébucher le héros), mais une
## boîte « pour la carte seulement » : les habitants les contournent quand même.
const HAUTEUR_MINIMUM_D_UNE_BOITE: float = 0.35
## La couche de physique de ces boîtes basses : le héros ne la touche pas.
const COUCHE_DES_OBSTACLES_BAS: int = 1 << 9
## La couche de physique où l'on pose, le temps du contrôle, la forme dessinée.
const COUCHE_DU_DESSIN: int = 1 << 19
const COUCHE_DU_MONDE: int = 1
## Ce qui bouge ou ne gêne pas : on ne le compte pas comme décor.
const CLASSES_IGNOREES: Array[StringName] = [&"Habitant", &"Cheval", &"Poule", &"Pigeons", &"OiseauxDuCiel"]
const NOMS_IGNORES: Array[String] = ["Sol", "Paves", "Eau", "Tissus", "Portail", "Lointain", "Montagne", "Ciel",
		"Feuillage", "Herbes", "RoueDuMoulin", "Moulin", "SequencePortail", "ObjetsDeLaVille"]
## Les morceaux du décor qui bougent : une boîte fixe resterait dans le vide
## quand ils sont partis (la grande porte du trône se referme, les tombeaux s'ouvrent).
const NOMS_QUI_BOUGENT: Array[String] = ["PorteTrone", "Couvercle"]
## Des repères du décor de la ville (fichier Blender `ville_accueil.py`), pour
## donner un nom aux objets trouvés. Godot : x = x de Blender, z = −y de Blender.
const OBJETS_CONNUS: Dictionary = {
	"lanterne": [Vector2(-4.2, 28.3), Vector2(4.2, 28.3), Vector2(-4.3, 19.0), Vector2(4.3, 19.2), Vector2(-10.0, 8.6),
			Vector2(8.6, 9.7), Vector2(-9.6, -8.9), Vector2(9.8, -9.0), Vector2(-6.0, -16.7), Vector2(6.0, -16.7),
			Vector2(15.0, 4.4), Vector2(-16.4, -6.2)],
	"arbre": [Vector2(-10.4, -11.8), Vector2(11.9, 9.8), Vector2(14.6, -17.4), Vector2(-19.0, 18.6), Vector2(27.0, 6.6),
			Vector2(-7.6, -21.8), Vector2(10.8, -21.8)],
	"grand chêne": [Vector2(8.2, -31.0)],
	"puits": [Vector2(12.5, -14.5)],
	"four à pain": [Vector2(-17.0, -21.8)],
	"tas de bois": [Vector2(-13.6, -23.8), Vector2(28.2, 9.6)],
	"banc": [Vector2(-9.0, -10.4), Vector2(11.4, -11.2), Vector2(20.4, 11.4)],
	"charrette": [Vector2(-6.6, 29.2)],
	"fontaine": [Vector2(-8.0, 16.0)],
	"vieille halle": [Vector2(-10.2, -31.0)],
}

var _quadrillage: Dictionary = {}   # Rempli par `_quadriller` (voir plus bas).
var _lignes: PackedStringArray = PackedStringArray()


func _ready() -> void:
	var options: Dictionary = {}
	for argument: String in OS.get_cmdline_user_args():
		var morceaux: PackedStringArray = argument.trim_prefix("--").split("=", true, 1)
		options[morceaux[0]] = morceaux[1] if morceaux.size() > 1 else ""
	var date: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	_lignes.append("# Contrôle du décor — %s" % date)
	_lignes.append("")
	_lignes.append("Un « objet sans collision » : on le voit entre %.2f et %.2f m de haut, mais rien n'y arrête le héros." % [HAUT_DES_CHEVILLES, HAUT_DE_LA_TETE])
	_lignes.append("Un « passage dans le décor » : un corps de %.0f cm de large, sur son chemin, entre dans un objet ou un mur." % (RAYON_D_UN_CORPS * 200.0))
	_lignes.append("Quadrillage : un carré tous les %.0f cm (voir `scenes/outils/controle_decor/controle_decor.gd`)." % (PAS * 100.0))
	for nom: String in ZONES:
		if options.has("zone") and options["zone"] != nom:
			continue
		await _controler_la_zone(nom, options.has("generer"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER_DU_RAPPORT))
	var chemin: String = DOSSIER_DU_RAPPORT + "decor_%s.md" % date
	var fichier: FileAccess = FileAccess.open(chemin, FileAccess.WRITE)
	fichier.store_string("\n".join(_lignes) + "\n")
	fichier.close()
	print("Rapport : " + ProjectSettings.globalize_path(chemin))
	get_tree().quit()


func _controler_la_zone(nom: String, generer: bool) -> void:
	var zone: Node3D = (load(ZONES[nom]) as PackedScene).instantiate()
	add_child(zone)
	# On laisse la zone se construire (arbres, chevaux, poules...).
	for _image: int in 10:
		await get_tree().physics_frame
	var debut: int = Time.get_ticks_msec()
	if generer:
		# Pour refaire les boîtes, on enlève d'abord les anciennes : sinon les
		# objets paraîtraient déjà solides.
		for ancien: Node in zone.find_children("DecorSolide", "", true, false):
			ancien.free()
	var formes: Array[Node] = _poser_la_forme_dessinee(zone)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var boite: AABB = _boite_de_la_zone(zone)
	_quadriller(boite)
	var objets: Array[Dictionary] = _objets_sans_collision(nom)
	var passages: Array[Dictionary] = _passages_dans_le_decor(zone, objets)
	var poules: Array[Dictionary] = _poules_dans_le_decor(zone)
	var marcheurs: Dictionary = await _regarder_marcher_les_habitants(zone)
	print("%s : %d objets sans collision, %d passages dans le décor (%.1f s)" % [nom, objets.size(),
			passages.size(), (Time.get_ticks_msec() - debut) / 1000.0])
	var animaux: Dictionary = await _regarder_les_animaux(zone)
	_ecrire(nom, objets, passages, poules)
	_ecrire_les_marcheurs(marcheurs)
	_ecrire_les_animaux(animaux)
	var etages: Array[Dictionary] = []
	for niveau: Dictionary in NIVEAUX[nom]:
		_marcher_dans_un_niveau(niveau)
		var trouves: Array[Dictionary] = _objets_sans_collision(nom)
		# Le rez-de-chaussée ou un niveau d'avant l'a peut-être déjà vu.
		trouves = trouves.filter(func(objet: Dictionary) -> bool: return not _deja_trouve(objet, objets))
		print("  %s : %d objets sans collision (%d carrés de sol)" % [niveau["nom"], trouves.size(), _quadrillage["marches"]])
		for objet: Dictionary in trouves:
			objet["niveau"] = niveau["nom"]
			objet["numero"] = objets.size() + 1
			objets.append(objet)
			etages.append(objet)
	_ecrire_les_etages(nom, etages)
	if generer:
		_generer_les_boites(objets, SCENES_GENEREES[nom])
	for forme: Node in formes:
		forme.queue_free()
	zone.queue_free()
	await get_tree().physics_frame


# --- Le quadrillage --------------------------------------------------------------

# Pour chaque maillage du décor : une copie solide de son dessin, sur une couche
# à part. Les rayons du contrôle peuvent alors « toucher » ce qu'on voit.
func _poser_la_forme_dessinee(zone: Node3D) -> Array[Node]:
	var formes: Array[Node] = []
	for maillage: MeshInstance3D in zone.find_children("*", "MeshInstance3D", true, false):
		if maillage.mesh == null or not maillage.is_visible_in_tree() or _est_ignore(maillage, zone):
			continue
		var corps: StaticBody3D = StaticBody3D.new()
		corps.collision_layer = COUCHE_DU_DESSIN
		corps.collision_mask = 0
		var forme: CollisionShape3D = CollisionShape3D.new()
		forme.shape = maillage.mesh.create_trimesh_shape()
		corps.add_child(forme)
		add_child(corps)
		corps.global_transform = maillage.global_transform
		formes.append(corps)
	return formes


func _est_ignore(noeud: Node, zone: Node) -> bool:
	var parent: Node = noeud
	while parent != null and parent != zone:
		if parent is Creature:
			return true   # les gardes figés sur leurs socles, le boss sur son trône
		for nom: String in NOMS_IGNORES + NOMS_QUI_BOUGENT:
			if String(parent.name).begins_with(nom):
				return true
		var script: Script = parent.get_script() as Script
		if script != null and CLASSES_IGNOREES.has(script.get_global_name()):
			return true
		parent = parent.get_parent()
	return false


# La zone où l'on marche : là où il y a des collisions au sol (sans les lointains).
func _boite_de_la_zone(zone: Node3D) -> AABB:
	var boite: AABB = AABB()
	var premier: bool = true
	for maillage: MeshInstance3D in zone.find_children("*", "MeshInstance3D", true, false):
		if maillage.mesh == null or _est_ignore(maillage, zone) or not maillage.is_visible_in_tree():
			continue
		var morceau: AABB = maillage.global_transform * maillage.get_aabb()
		if morceau.size.length() > 400.0:
			continue
		boite = morceau if premier else boite.merge(morceau)
		premier = false
	return boite


# Pour chaque carré : vu ? solide ? et la hauteur de ce qu'on voit.
func _quadriller(boite: AABB) -> void:
	var monde: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var colonnes: int = ceili(boite.size.x / PAS)
	var lignes: int = ceili(boite.size.z / PAS)
	var vu: PackedByteArray = PackedByteArray()
	var solide: PackedByteArray = PackedByteArray()
	var hauteur: PackedFloat32Array = PackedFloat32Array()
	vu.resize(colonnes * lignes)
	solide.resize(colonnes * lignes)
	hauteur.resize(colonnes * lignes)
	for j: int in lignes:
		for i: int in colonnes:
			var x: float = boite.position.x + (i + 0.5) * PAS
			var z: float = boite.position.z + (j + 0.5) * PAS
			var case: int = j * colonnes + i
			# Ce qu'on voit : un rayon qui descend de la tête aux chevilles, un qui monte.
			var descend: Dictionary = _rayon(monde, Vector3(x, HAUT_DE_LA_TETE, z), Vector3(x, HAUT_DES_CHEVILLES, z), COUCHE_DU_DESSIN)
			var monte: Dictionary = {} if not descend.is_empty() else \
					_rayon(monde, Vector3(x, HAUT_DES_CHEVILLES, z), Vector3(x, HAUT_DE_LA_TETE, z), COUCHE_DU_DESSIN)
			if not descend.is_empty() or not monte.is_empty():
				vu[case] = 1
				hauteur[case] = (descend["position"] as Vector3).y if not descend.is_empty() else HAUT_DE_LA_TETE
			# Ce qui arrête : une collision du monde, cherchée depuis le ciel.
			if not _rayon(monde, Vector3(x, HAUT_DU_CIEL, z), Vector3(x, HAUT_DES_CHEVILLES, z), COUCHE_DU_MONDE).is_empty():
				solide[case] = 1
	_quadrillage = {"boite": boite, "colonnes": colonnes, "lignes": lignes,
			"vu": vu, "solide": solide, "hauteur": hauteur}


# Un étage : on part de `depart` et on avance de proche en proche, comme
# quelqu'un qui marche. Les murs arrêtent, pas les objets sans collision.
func _marcher_dans_un_niveau(niveau: Dictionary) -> void:
	var monde: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var boite: AABB = niveau["boite"]
	var colonnes: int = ceili(boite.size.x / PAS)
	var lignes: int = ceili(boite.size.z / PAS)
	var vu: PackedByteArray = PackedByteArray()
	var solide: PackedByteArray = PackedByteArray()
	var hauteur: PackedFloat32Array = PackedFloat32Array()
	var sols: PackedFloat32Array = PackedFloat32Array()
	vu.resize(colonnes * lignes)
	solide.resize(colonnes * lignes)
	hauteur.resize(colonnes * lignes)
	sols.resize(colonnes * lignes)
	_quadrillage = {"boite": boite, "colonnes": colonnes, "lignes": lignes, "marches": 0}
	# Un corps tout fin, des chevilles à la tête : touche-t-il un mur ? Il déborde
	# d'un carré : un mur n'est qu'une peau, qu'on ne sent que du dehors.
	var corps: BoxShape3D = BoxShape3D.new()
	corps.size = Vector3(PAS * 2.02, HAUT_DE_LA_TETE - MARCHE_MAXIMUM, PAS * 2.02)
	var question: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	question.shape = corps
	question.collision_mask = COUCHE_DU_MONDE
	var deja_vu: PackedByteArray = PackedByteArray()
	deja_vu.resize(colonnes * lignes)
	var depart: Vector2i = _case_de(niveau["depart"])
	var a_voir: Array[Array] = [[depart, (niveau["depart"] as Vector3).y]]
	deja_vu[depart.y * colonnes + depart.x] = 1
	var i: int = 0
	while i < a_voir.size():
		var case: Vector2i = a_voir[i][0]
		var pied: float = a_voir[i][1]
		i += 1
		var numero: int = case.y * colonnes + case.x
		var ici: Vector3 = _centre_de(case)
		var dessous: Dictionary = _rayon(monde, Vector3(ici.x, pied + MARCHE_MAXIMUM, ici.z),
				Vector3(ici.x, pied - MARCHE_MAXIMUM, ici.z), COUCHE_DU_MONDE)
		if dessous.is_empty():
			# Pas de sol ici : le dedans d'un mur, ou le vide.
			question.transform.origin = Vector3(ici.x, pied + (HAUT_DE_LA_TETE + MARCHE_MAXIMUM) / 2.0, ici.z)
			if not monde.intersect_shape(question, 1).is_empty():
				solide[numero] = 1
				continue
			deja_vu[numero] = 0   # Un vide vu d'ici : un voisin plus bas ou plus haut le reverra peut-être.
			continue
		var sol: float = (dessous["position"] as Vector3).y
		question.transform.origin = Vector3(ici.x, sol + (HAUT_DE_LA_TETE + MARCHE_MAXIMUM) / 2.0, ici.z)
		if sol < boite.position.y or sol > boite.end.y or not monde.intersect_shape(question, 1).is_empty():
			solide[numero] = 1
			continue
		_quadrillage["marches"] += 1
		sols[numero] = sol
		# Les marches qu'on voit dépassent un peu de la rampe : on part de plus haut.
		var chevilles: float = sol + (HAUT_DES_CHEVILLES if absf((dessous["normal"] as Vector3).y) > 0.999 else HAUTEUR_MINIMUM_D_UNE_BOITE)
		var haut: Vector3 = Vector3(ici.x, sol + HAUT_DE_LA_TETE, ici.z)
		var bas: Vector3 = Vector3(ici.x, chevilles, ici.z)
		var descend: Dictionary = _rayon(monde, haut, bas, COUCHE_DU_DESSIN)
		var monte: Dictionary = {} if not descend.is_empty() else _rayon(monde, bas, haut, COUCHE_DU_DESSIN)
		if not descend.is_empty() or not monte.is_empty():
			vu[numero] = 1
			hauteur[numero] = (descend["position"] as Vector3).y - sol if not descend.is_empty() else HAUT_DE_LA_TETE
		for voisin: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var suivante: Vector2i = case + voisin
			if _dans(suivante) and deja_vu[suivante.y * colonnes + suivante.x] == 0:
				deja_vu[suivante.y * colonnes + suivante.x] = 1
				a_voir.append([suivante, sol])
	_quadrillage.merge({"vu": vu, "solide": solide, "hauteur": hauteur, "sols": sols})


# Le même objet, au même étage, trouvé depuis un autre niveau ?
func _deja_trouve(objet: Dictionary, objets: Array[Dictionary]) -> bool:
	for autre: Dictionary in objets:
		if absf(autre["sol"] - objet["sol"]) < 1.0 \
				and absf(autre["centre"].x - objet["centre"].x) < (autre["largeur"] + objet["largeur"]) / 2.0 \
				and absf(autre["centre"].z - objet["centre"].z) < (autre["profondeur"] + objet["profondeur"]) / 2.0:
			return true
	return false


func _rayon(monde: PhysicsDirectSpaceState3D, de: Vector3, a: Vector3, masque: int) -> Dictionary:
	var question: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(de, a, masque)
	question.hit_back_faces = true
	question.hit_from_inside = true
	return monde.intersect_ray(question)


func _case_de(point: Vector3) -> Vector2i:
	var boite: AABB = _quadrillage["boite"]
	return Vector2i(floori((point.x - boite.position.x) / PAS), floori((point.z - boite.position.z) / PAS))


func _centre_de(case: Vector2i) -> Vector3:
	var boite: AABB = _quadrillage["boite"]
	return Vector3(boite.position.x + (case.x + 0.5) * PAS, 0.0, boite.position.z + (case.y + 0.5) * PAS)


func _dans(case: Vector2i) -> bool:
	return case.x >= 0 and case.y >= 0 and case.x < _quadrillage["colonnes"] and case.y < _quadrillage["lignes"]


func _valeur(nom: String, case: Vector2i) -> int:
	return (_quadrillage[nom] as PackedByteArray)[case.y * _quadrillage["colonnes"] + case.x]


# Un solide à moins de `MARGE_DE_COLLISION` carrés ?
func _solide_tout_pres(case: Vector2i) -> bool:
	for dj: int in range(-MARGE_DE_COLLISION, MARGE_DE_COLLISION + 1):
		for di: int in range(-MARGE_DE_COLLISION, MARGE_DE_COLLISION + 1):
			var voisine: Vector2i = case + Vector2i(di, dj)
			if _dans(voisine) and _valeur("solide", voisine) == 1:
				return true
	return false


# Les objets : des groupes de carrés « vus mais pas solides » qui se touchent.
func _objets_sans_collision(zone: String) -> Array[Dictionary]:
	var colonnes: int = _quadrillage["colonnes"]
	var lignes: int = _quadrillage["lignes"]
	var deja_vu: PackedByteArray = PackedByteArray()
	deja_vu.resize(colonnes * lignes)
	var objets: Array[Dictionary] = []
	for j: int in lignes:
		for i: int in colonnes:
			var depart: Vector2i = Vector2i(i, j)
			if deja_vu[j * colonnes + i] == 1 or not _est_un_trou(depart):
				continue
			# On remplit le groupe de proche en proche (comme le pot de peinture).
			var cases: Array[Vector2i] = []
			var a_voir: Array[Vector2i] = [depart]
			deja_vu[j * colonnes + i] = 1
			while not a_voir.is_empty():
				var case: Vector2i = a_voir.pop_back()
				cases.append(case)
				for voisin: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
						Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
					var suivante: Vector2i = case + voisin
					if _dans(suivante) and deja_vu[suivante.y * colonnes + suivante.x] == 0 and _est_un_trou(suivante):
						deja_vu[suivante.y * colonnes + suivante.x] = 1
						a_voir.append(suivante)
			if cases.size() >= CARRES_MINIMUM:
				objets.append(_decrire_l_objet(cases, zone))
	objets.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["cases"].size() > b["cases"].size())
	for numero: int in objets.size():
		objets[numero]["numero"] = numero + 1
	return objets


func _est_un_trou(case: Vector2i) -> bool:
	return _valeur("vu", case) == 1 and not _solide_tout_pres(case)


func _decrire_l_objet(cases: Array[Vector2i], zone: String) -> Dictionary:
	var mini: Vector2i = cases[0]
	var maxi: Vector2i = cases[0]
	var plus_haut: float = 0.0
	# Le sol sous l'objet (0 au rez-de-chaussée) : le plus bas de ses carrés.
	var sol: float = INF if _quadrillage.has("sols") else 0.0
	for case: Vector2i in cases:
		mini = Vector2i(mini.x if mini.x < case.x else case.x, mini.y if mini.y < case.y else case.y)
		maxi = Vector2i(maxi.x if maxi.x > case.x else case.x, maxi.y if maxi.y > case.y else case.y)
		if _quadrillage.has("sols"):
			sol = minf(sol, (_quadrillage["sols"] as PackedFloat32Array)[case.y * _quadrillage["colonnes"] + case.x])
		plus_haut = maxf(plus_haut, (_quadrillage["hauteur"] as PackedFloat32Array)[case.y * _quadrillage["colonnes"] + case.x])
	var centre: Vector3 = (_centre_de(mini) + _centre_de(maxi)) * 0.5
	return {"cases": cases, "coin": (_quadrillage["boite"] as AABB).position, "sol": sol, "centre": centre, "largeur": (maxi.x - mini.x + 1) * PAS,
			"profondeur": (maxi.y - mini.y + 1) * PAS, "hauteur": plus_haut,
			"nom": _nom_probable(centre) if zone == "ville" else "objet"}


func _nom_probable(centre: Vector3) -> String:
	var meilleur: String = "objet"
	var meilleure_distance: float = 1.8
	for nom: String in OBJETS_CONNUS:
		for place: Vector2 in OBJETS_CONNUS[nom]:
			var distance: float = place.distance_to(Vector2(centre.x, centre.z))
			if distance < meilleure_distance:
				meilleure_distance = distance
				meilleur = nom
	return meilleur


# --- Les chemins ---------------------------------------------------------------------

# Chaque chemin, tous les 10 cm, avec l'épaisseur d'un corps.
func _passages_dans_le_decor(zone: Node3D, objets: Array[Dictionary]) -> Array[Dictionary]:
	var objet_de: Dictionary = {}
	for objet: Dictionary in objets:
		for case: Vector2i in objet["cases"]:
			objet_de[case] = objet
	var passages: Array[Dictionary] = []
	for chemin: Path3D in zone.find_children("*", "Path3D", true, false):
		var courbe: Curve3D = chemin.curve
		var longueur: float = courbe.get_baked_length()
		var en_cours: Dictionary = {}
		var distance: float = 0.0
		while distance <= longueur:
			var point: Vector3 = chemin.global_transform * courbe.sample_baked(distance, true)
			var gene: String = _ce_qui_gene(point, objet_de)
			if gene != "":
				if en_cours.is_empty() or en_cours["gene"] != gene:
					en_cours = {"chemin": String(chemin.name), "debut": distance, "fin": distance,
							"point": point, "gene": gene}
					passages.append(en_cours)
				en_cours["fin"] = distance
			else:
				en_cours = {}
			distance += 0.1
	return passages


# Ce qu'un corps posé en `point` touche : un objet sans collision, un mur, ou rien.
func _ce_qui_gene(point: Vector3, objet_de: Dictionary) -> String:
	var centre: Vector2i = _case_de(point)
	var portee: int = ceili(RAYON_D_UN_CORPS / PAS)
	var touche_un_mur: bool = false
	for dj: int in range(-portee, portee + 1):
		for di: int in range(-portee, portee + 1):
			var case: Vector2i = centre + Vector2i(di, dj)
			if not _dans(case) or _centre_de(case).distance_to(Vector3(point.x, 0.0, point.z)) > RAYON_D_UN_CORPS:
				continue
			if objet_de.has(case):
				var objet: Dictionary = objet_de[case]
				return "%s n°%d (sans collision)" % [objet["nom"], objet["numero"]]
			if _valeur("solide", case) == 1 and _valeur("vu", case) == 1:
				touche_un_mur = true
	return "un mur ou un objet solide" if touche_un_mur else ""


# On laisse vivre la ville et on regarde où sont les habitants qui se
# promènent : à chaque image, le milieu de leur corps est-il dans un objet ?
func _regarder_marcher_les_habitants(zone: Node3D) -> Dictionary:
	var habitants: Array[Node3D] = []
	for noeud: Node in zone.find_children("*", "Node3D", true, false):
		var script: Script = noeud.get_script() as Script
		if script != null and script.get_global_name() == &"Habitant" and noeud.get("chemin") != null:
			habitants.append(noeud as Node3D)
	var resultats: Dictionary = {}
	if habitants.is_empty():
		return resultats
	for habitant: Node3D in habitants:
		resultats[String(habitant.name)] = {"images": 0, "dans_un_objet": 0, "chemin": 0.0}
	var avant: Dictionary = {}
	Engine.time_scale = ACCELERATION_DU_TEMPS
	var temps: float = 0.0
	while temps < DUREE_DE_LA_PROMENADE:
		await get_tree().process_frame
		temps += get_process_delta_time()
		for habitant: Node3D in habitants:
			var bilan: Dictionary = resultats[String(habitant.name)]
			bilan["images"] += 1
			if _touche_du_decor(habitant.global_position, RAYON_TRAVERSE):
				bilan["dans_un_objet"] += 1
			if avant.has(habitant):
				bilan["chemin"] += (habitant.global_position - (avant[habitant] as Vector3)).length()
			avant[habitant] = habitant.global_position
	Engine.time_scale = 1.0
	return resultats


func _touche_du_decor(point: Vector3, rayon: float) -> bool:
	var centre: Vector2i = _case_de(point)
	var portee: int = ceili(rayon / PAS)
	for dj: int in range(-portee, portee + 1):
		for di: int in range(-portee, portee + 1):
			var case: Vector2i = centre + Vector2i(di, dj)
			if _dans(case) and _valeur("vu", case) == 1 \
					and _centre_de(case).distance_to(Vector3(point.x, 0.0, point.z)) <= rayon:
				return true
	return false


func _ecrire_les_marcheurs(marcheurs: Dictionary) -> void:
	if marcheurs.is_empty():
		return
	var total: int = 0
	var dedans: int = 0
	for nom: String in marcheurs:
		total += marcheurs[nom]["images"]
		dedans += marcheurs[nom]["dans_un_objet"]
	_lignes.append("")
	_lignes.append("### Les habitants qui se promènent, regardés pendant %.0f s de jeu" % DUREE_DE_LA_PROMENADE)
	_lignes.append("")
	_lignes.append("Une image compte quand le milieu du corps d'un habitant est à moins de %.0f cm d'un objet du décor." % (RAYON_TRAVERSE * 100.0))
	_lignes.append("")
	_lignes.append("**%d images dans un objet sur %d (%.1f %%).**" % [dedans, total, 100.0 * dedans / maxi(1, total)])
	_lignes.append("")
	_lignes.append("| Habitant | Images dans un objet | Images regardées | Chemin parcouru (m) |")
	_lignes.append("|---|---|---|---|")
	for nom: String in marcheurs:
		_lignes.append("| %s | %d | %d | %.1f |" % [nom, marcheurs[nom]["dans_un_objet"], marcheurs[nom]["images"], marcheurs[nom]["chemin"]])
	print("  habitants : %d images dans un objet sur %d" % [dedans, total])


# On fait courir un faux héros après les poules et les pigeons, et on regarde
# à chaque image s'ils sont dans un objet, un mur ou un toit.
func _regarder_les_animaux(zone: Node3D) -> Dictionary:
	var poules: Array[Node3D] = []
	var pigeons: Array[Node3D] = []
	var troupe: Node3D = null
	for noeud: Node in zone.find_children("*", "Node3D", true, false):
		var script: Script = noeud.get_script() as Script
		if script != null and script.get_global_name() == &"Poule":
			poules.append(noeud as Node3D)
		elif script != null and script.get_global_name() == &"Pigeons":
			troupe = noeud as Node3D
			for oiseau: Node in troupe.get_children():
				pigeons.append(oiseau as Node3D)
	if poules.is_empty() or pigeons.is_empty():
		return {}
	var faux_heros: CharacterBody3D = CharacterBody3D.new()
	faux_heros.add_to_group(&"heros")
	add_child(faux_heros)
	var centre: Vector3 = poules[0].get("centre")
	var but: Vector3 = centre
	var bilan: Dictionary = {}
	for nom: String in ["Poules", "Pigeons au sol", "Pigeons en vol"]:
		bilan[nom] = {"images": 0, "dans_un_objet": 0, "endroits": {}, "chemin": 0.0}
	var avant: Dictionary = {}
	Engine.time_scale = ACCELERATION_DU_TEMPS
	var temps: float = 0.0
	while temps < DUREE_DES_ANIMAUX:
		await get_tree().physics_frame
		var delta: float = get_physics_process_delta_time()
		temps += delta
		if fmod(temps, DUREE_CHEZ_LES_PIGEONS + DUREE_CHEZ_LES_POULES) < DUREE_CHEZ_LES_PIGEONS:
			faux_heros.global_position = troupe.global_position
		else:
			if faux_heros.global_position.distance_to(but) < 0.2 or faux_heros.global_position.distance_to(centre) > 6.0:
				var angle: float = randf() * TAU
				but = centre + Vector3(cos(angle), 0.0, sin(angle)) * 3.0
				if faux_heros.global_position.distance_to(centre) > 6.0:
					faux_heros.global_position = but
			faux_heros.global_position = faux_heros.global_position.move_toward(but, VITESSE_DU_FAUX_HEROS * delta)
		for poule: Node3D in poules:
			_compter(bilan["Poules"], poule, avant, _touche_du_decor(poule.global_position, RAYON_D_UN_ANIMAL))
		for pigeon: Node3D in pigeons:
			if pigeon.global_position.y < HAUTEUR_DE_VOL_MINIMUM:
				_compter(bilan["Pigeons au sol"], pigeon, avant, _touche_du_decor(pigeon.global_position, RAYON_D_UN_ANIMAL))
			else:
				var de: Vector3 = avant.get(pigeon, pigeon.global_position)
				_compter(bilan["Pigeons en vol"], pigeon, avant, _touche_en_vol(de, pigeon.global_position))
	Engine.time_scale = 1.0
	faux_heros.queue_free()
	return bilan


func _compter(bilan: Dictionary, animal: Node3D, avant: Dictionary, touche: bool) -> void:
	var ici: Vector3 = animal.global_position
	bilan["images"] += 1
	bilan["chemin"] += ici.distance_to(avant.get(animal, ici))
	avant[animal] = ici
	if touche:
		bilan["dans_un_objet"] += 1
		var carre: String = "(%d, %d, %d)" % [roundi(ici.x), roundi(ici.y), roundi(ici.z)]
		bilan["endroits"][carre] = bilan["endroits"].get(carre, 0) + 1


# En vol : le pigeon touche-t-il une surface dessinée, ou en a-t-il traversé une ?
func _touche_en_vol(de: Vector3, a: Vector3) -> bool:
	var monde: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if de.distance_to(a) > 0.001 and not _rayon(monde, de, a, COUCHE_DU_DESSIN).is_empty():
		return true
	var boule: SphereShape3D = SphereShape3D.new()
	boule.radius = RAYON_D_UN_ANIMAL
	var question: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	question.shape = boule
	question.transform.origin = a
	question.collision_mask = COUCHE_DU_DESSIN
	return not monde.intersect_shape(question, 1).is_empty()


func _ecrire_les_animaux(animaux: Dictionary) -> void:
	if animaux.is_empty():
		return
	_lignes.append("")
	_lignes.append("### Les poules et les pigeons, poursuivis pendant %.0f s de jeu" % DUREE_DES_ANIMAUX)
	_lignes.append("")
	_lignes.append("| Animaux | Images dans le décor | Images regardées | Part | Chemin parcouru (m) | Endroits (x, y, z) |")
	_lignes.append("|---|---|---|---|---|---|")
	for nom: String in animaux:
		var bilan: Dictionary = animaux[nom]
		var endroits: Array = (bilan["endroits"] as Dictionary).keys()
		endroits.sort_custom(func(a: String, b: String) -> bool: return bilan["endroits"][a] > bilan["endroits"][b])
		var part: float = 100.0 * bilan["dans_un_objet"] / maxi(1, bilan["images"])
		_lignes.append("| %s | %d | %d | %.1f %% | %.0f | %s |" % [nom, bilan["dans_un_objet"], bilan["images"],
				part, bilan["chemin"], " ".join(PackedStringArray(endroits.slice(0, 8)))])
		print("  %s : %d images dans le décor sur %d (%.1f %%)" % [nom, bilan["dans_un_objet"], bilan["images"], part])


# Les poules se promènent dans un cercle : quelle part du cercle est occupée ?
func _poules_dans_le_decor(zone: Node3D) -> Array[Dictionary]:
	var resultats: Array[Dictionary] = []
	for poule: Node in zone.find_children("*", "Node3D", true, false):
		var script: Script = poule.get_script() as Script
		if script == null or script.get_global_name() != &"Poule":
			continue
		var centre: Vector3 = poule.get("centre")
		var rayon: float = poule.get("rayon")
		var dedans: int = 0
		var total: int = 0
		for j: int in range(-20, 21):
			for i: int in range(-20, 21):
				var point: Vector3 = centre + Vector3(i, 0.0, j) / 20.0 * rayon
				if point.distance_to(centre) > rayon:
					continue
				total += 1
				var case: Vector2i = _case_de(point)
				if _dans(case) and _valeur("vu", case) == 1:
					dedans += 1
		resultats.append({"nom": String(poule.name), "centre": centre, "part": float(dedans) / maxi(1, total)})
	return resultats


# --- Le rapport et la correction ------------------------------------------------------

func _ecrire(nom: String, objets: Array[Dictionary], passages: Array[Dictionary], poules: Array[Dictionary]) -> void:
	_lignes.append("")
	_lignes.append("## %s" % nom.capitalize())
	_lignes.append("")
	_lignes.append("**%d objets visibles sans collision, %d passages de chemin dans le décor.**" % [objets.size(), passages.size()])
	_lignes.append("")
	_lignes.append("### Objets sans collision (du plus grand au plus petit)")
	_lignes.append("")
	_lignes.append("| n° | Nom probable | Position (x, z) | Largeur × profondeur (m) | Hauteur (m) |")
	_lignes.append("|---|---|---|---|---|")
	for objet: Dictionary in objets:
		_lignes.append("| %d | %s | (%.1f, %.1f) | %.2f × %.2f | %.2f |" % [objet["numero"], objet["nom"],
				objet["centre"].x, objet["centre"].z, objet["largeur"], objet["profondeur"], objet["hauteur"]])
	if not passages.is_empty() or nom == "ville":
		_lignes.append("")
		_lignes.append("### Passages des chemins d'habitants dans le décor")
		_lignes.append("")
		_lignes.append("| Chemin | De (m) | À (m) | Où (x, z) | Ce qui est traversé |")
		_lignes.append("|---|---|---|---|---|")
		for passage: Dictionary in passages:
			_lignes.append("| %s | %.1f | %.1f | (%.1f, %.1f) | %s |" % [passage["chemin"], passage["debut"],
					passage["fin"], passage["point"].x, passage["point"].z, passage["gene"]])
	if not poules.is_empty():
		_lignes.append("")
		_lignes.append("### Poules : part de leur cercle de promenade occupée par le décor")
		_lignes.append("")
		for poule: Dictionary in poules:
			_lignes.append("- %s : %.0f %%" % [poule["nom"], poule["part"] * 100.0])


func _ecrire_les_etages(nom: String, etages: Array[Dictionary]) -> void:
	if (NIVEAUX[nom] as Array).is_empty():
		return
	_lignes.append("")
	_lignes.append("### Les autres niveaux : %d objets sans collision" % etages.size())
	_lignes.append("")
	_lignes.append("| n° | Niveau | Position (x, sol, z) | Largeur × profondeur (m) | Hauteur (m) |")
	_lignes.append("|---|---|---|---|---|")
	for objet: Dictionary in etages:
		_lignes.append("| %d | %s | (%.1f, %.1f, %.1f) | %.2f × %.2f | %.2f |" % [objet["numero"], objet["niveau"],
				objet["centre"].x, objet["sol"], objet["centre"].z, objet["largeur"], objet["profondeur"], objet["hauteur"]])


# Écrit une scène avec une boîte solide par objet sans collision. Chaque objet
# est découpé en bandes (une par rangée de carrés), puis les bandes pareilles
# qui se suivent sont réunies : les boîtes suivent la forme de l'objet.
func _generer_les_boites(objets: Array[Dictionary], scene: String) -> void:
	var boites: Array[Dictionary] = []
	for objet: Dictionary in objets:
		var rangees: Dictionary = {}
		for case: Vector2i in objet["cases"]:
			if not rangees.has(case.y):
				rangees[case.y] = []
			(rangees[case.y] as Array).append(case.x)
		var bandes: Array[Vector3i] = []   # (début x, fin x, rangée)
		for rangee: int in rangees:
			var xs: Array = rangees[rangee]
			xs.sort()
			var debut: int = xs[0]
			var precedent: int = xs[0]
			for x: int in xs.slice(1) + [1 << 30]:
				if x != precedent + 1:
					bandes.append(Vector3i(debut, precedent, rangee))
					debut = x
				precedent = x
		bandes.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a.z < b.z if a.x == b.x and a.y == b.y else (a.x < b.x if a.x != b.x else a.y < b.y))
		var i: int = 0
		while i < bandes.size():
			var bande: Vector3i = bandes[i]
			var fin_z: int = bande.z
			while i + 1 < bandes.size() and bandes[i + 1].x == bande.x and bandes[i + 1].y == bande.y and bandes[i + 1].z == fin_z + 1:
				i += 1
				fin_z += 1
			# Chaque étage a son quadrillage, qui commence à son propre coin.
			var coin_a: Vector3 = objet["coin"] + Vector3(bande.x, 0.0, bande.z) * PAS
			var coin_b: Vector3 = objet["coin"] + Vector3(bande.y + 1, 0.0, fin_z + 1) * PAS
			var hauteur: float = clampf(objet["hauteur"], 0.6, 2.0)
			boites.append({"centre": Vector3((coin_a.x + coin_b.x) * 0.5, objet["sol"] + hauteur * 0.5, (coin_a.z + coin_b.z) * 0.5),
					"taille": Vector3(coin_b.x - coin_a.x, hauteur, coin_b.z - coin_a.z), "objet": objet,
					"bas": objet["hauteur"] < HAUTEUR_MINIMUM_D_UNE_BOITE})
			i += 1
	var texte: PackedStringArray = PackedStringArray()
	texte.append("[gd_scene format=3]")
	texte.append("")
	for numero: int in boites.size():
		var taille: Vector3 = boites[numero]["taille"]
		texte.append("[sub_resource type=\"BoxShape3D\" id=\"Boite_%d\"]" % numero)
		texte.append("size = Vector3(%.3f, %.3f, %.3f)" % [taille.x, taille.y, taille.z])
		texte.append("")
	texte.append("[node name=\"DecorSolide\" type=\"StaticBody3D\"]")
	texte.append("")
	texte.append("[node name=\"ObstaclesBas\" type=\"StaticBody3D\" parent=\".\"]")
	texte.append("collision_layer = %d" % COUCHE_DES_OBSTACLES_BAS)
	texte.append("collision_mask = 0")
	texte.append("")
	for numero: int in boites.size():
		var centre: Vector3 = boites[numero]["centre"]
		var objet: Dictionary = boites[numero]["objet"]
		texte.append("[node name=\"%s_%d_%d\" type=\"CollisionShape3D\" parent=\"%s\"]" % [
				String(objet["nom"]).to_pascal_case(), objet["numero"], numero,
				"ObstaclesBas" if boites[numero]["bas"] else "."])
		texte.append("transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %.3f, %.3f, %.3f)" % [centre.x, centre.y, centre.z])
		texte.append("shape = SubResource(\"Boite_%d\")" % numero)
		texte.append("")
	var fichier: FileAccess = FileAccess.open(scene, FileAccess.WRITE)
	fichier.store_string("\n".join(texte))
	fichier.close()
	print("Boîtes écrites : %d, dans %s" % [boites.size(), scene])

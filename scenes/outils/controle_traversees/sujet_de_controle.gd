extends RefCounted
class_name SujetDeControle
## SujetDeControle : un personnage posé sur la table du contrôle des traversées.
##
## Le contrôle (`controle_traversees.gd`) veut savoir si l'arme d'un
## personnage rentre dans son propre corps pendant un geste. Ce fichier prépare
## le personnage pour ça, et mesure une image.
##
## LE CORPS EN SAUCISSES. Un corps 3D, ce sont des milliers de petits
## triangles : trop long à comparer avec la lame à chaque image. On le
## remplace donc par des « capsules » (des saucisses : un trait avec une
## épaisseur), une par os : le bassin, la colonne, la poitrine, le cou, la
## tête, les cuisses, les tibias, les bras.
##
## Chaque capsule est mesurée toute seule sur le modèle : on prend les points
## du maillage qui suivent cet os, et on regarde à quelle distance ils sont de
## l'os. On garde la distance « du milieu » (la médiane) : la moitié des
## points sont plus loin (une épaulette, un pli de cape), l'autre moitié plus
## près. Une lame qui entre dans cette saucisse entre VRAIMENT dans le corps.
##
## LA LAME. C'est un trait, du pied de la lame à sa pointe (comme dans
## `scripts/combat/lame.gd`). Pour le héros, l'épée est un modèle à part, tenu
## par la main : on réutilise `Lame.creer`. Pour les créatures, l'arme est
## peinte dans le même maillage que l'armure : on prend les points du maillage
## qui suivent la main, et on garde ceux qui sont loin de la main (la lame,
## pas le gant).
##
## LA PROFONDEUR. Pour chaque capsule, on cherche la plus petite distance
## entre le trait de la lame et le trait de la capsule. Si cette distance est
## plus petite que l'épaisseur de la capsule, la lame est dedans :
##     profondeur = épaisseur de la capsule − distance
## On ne compare pas la lame avec la main et l'avant-bras qui la tiennent :
## eux, ils la touchent forcément.

## Les os du corps qu'on transforme en capsules. Pour chacun : son nom dans le
## rapport, son nom chez le héros, son nom chez les créatures (faites dans
## Blender avec Rigify, d'où les « DEF- »).
const OS_DU_CORPS: Array[Array] = [
	["bassin", "Hips", "DEF-hips"],
	["ventre", "Spine", "DEF-spine.001"],
	["poitrine", "Chest", "DEF-spine.002"],
	["haut de la poitrine", "UpperChest", "DEF-spine.003"],
	["cou", "Neck", "DEF-neck"],
	["tête", "Head", "DEF-head"],
	["bras gauche", "LeftUpperArm", "DEF-upper_arm.L"],
	["bras droit", "RightUpperArm", "DEF-upper_arm.R"],
	["avant-bras gauche", "LeftLowerArm", "DEF-forearm.L"],
	["avant-bras droit", "RightLowerArm", "DEF-forearm.R"],
	["cuisse gauche", "LeftUpperLeg", "DEF-thigh.L"],
	["cuisse droite", "RightUpperLeg", "DEF-thigh.R"],
	["tibia gauche", "LeftLowerLeg", "DEF-shin.L"],
	["tibia droit", "RightLowerLeg", "DEF-shin.R"],
]
## Les mains (là où une arme peut être tenue) et l'avant-bras de chacune.
const MAINS: Array[Array] = [
	["main droite", "RightHand", "DEF-hand.R", "avant-bras droit"],
	["main gauche", "LeftHand", "DEF-hand.L", "avant-bras gauche"],
]

## La part des points du maillage qu'on met DANS la capsule (0.5 = la médiane).
## Le contrôle peut la changer (option `--enveloppe`) : 0.9 donne un corps
## épais comme l'armure, pour trouver aussi les lames qui frôlent l'armure.
static var part_des_points_dedans: float = 0.5
## Sur la longueur d'un os, on oublie les 5 % de points les plus bas et les
## plus hauts : ce sont souvent des points partagés avec l'os voisin.
const BOUT_OUBLIE: float = 0.05
## Une créature porte une arme si des points de sa main vont plus loin que ça
## (en mètres, à la taille du modèle) : un gant n'est pas une arme.
const DISTANCE_DE_LA_MAIN: float = 0.2
const LONGUEUR_MINIMALE_D_ARME: float = 0.35
const POINTS_MINIMUM_D_ARME: int = 20
## L'épée du héros, comme dans `armes.gd` : le premier quart est le manche.
const PART_DU_MANCHE_HEROS: float = 0.25

var nom: String = ""
var est_le_heros: bool = false
## Le personnage lui-même (sa scène, sans ses scripts de jeu).
var racine: Node3D = null
var squelette: Skeleton3D = null
var joueur: AnimationPlayer = null
## Les capsules, dans le repère de leur os : { nom, os, bas, haut, rayon }.
var capsules: Array[Dictionary] = []
## Les lames, dans le repère de la main : { nom, os, pied, pointe, ignore }.
var lames: Array[Dictionary] = []
## Les gestes à contrôler.
var gestes: Array[StringName] = []

# Les corrections du bras du héros (les mêmes que dans le jeu).
var _bras_arme: BrasArme = null
var _lame_basse: TenueDeLame = null
# Les points du maillage rangés par os (pour trouver l'arme dans la main).
var _points_des_mains: Dictionary = {}


## Prépare une scène de créature (un .tscn de `scenes/ennemis`).
## Répond null si la scène n'a pas de squelette ou pas d'arme.
static func depuis_une_creature(chemin: String, parent: Node) -> SujetDeControle:
	var sujet: SujetDeControle = SujetDeControle.new()
	sujet.nom = chemin.get_file().get_basename()
	# Les bras qui tiennent une arme sont un réglage de la créature (voir
	# `creature.gd`) : on le lit avant de retirer les scripts.
	var bras_armes: Array = _lire_un_reglage(chemin, &"bras_armes", ["R"])
	var geste_de_tenue: StringName = _lire_un_reglage(chemin, &"geste_de_tenue", &"repos")
	sujet.racine = _instancier_sans_scripts(chemin)
	if sujet.racine == null:
		return null
	var squelettes: Array[Node] = sujet.racine.find_children("*", "Skeleton3D", true, false)
	var joueurs: Array[Node] = sujet.racine.find_children("*", "AnimationPlayer", true, false)
	if squelettes.is_empty() or joueurs.is_empty():
		sujet.racine.free()
		return null
	parent.add_child(sujet.racine)
	sujet.squelette = squelettes[0]
	sujet.joueur = joueurs[0]
	sujet._mesurer_le_corps()
	sujet._chercher_les_armes_peintes()
	if sujet.lames.is_empty():
		sujet.racine.queue_free()
		return null
	# Les allures de course, fabriquées comme dans le jeu (`deplacement_anime.gd`).
	if sujet.joueur.has_animation(&"repos") and sujet.squelette.find_bone(&"DEF-hips") >= 0:
		DeplacementAnime.installer(sujet.joueur, bras_armes, geste_de_tenue)
	for geste: StringName in sujet.joueur.get_animation_list():
		sujet.gestes.append(geste)
	sujet._passer_en_mode_manuel()
	return sujet


## Prépare le héros, avec l'épée en main et ses gestes du jeu.
## `tous_les_gestes` : aussi les gestes que le jeu ne joue jamais épée en main.
static func depuis_le_heros(parent: Node, tous_les_gestes: bool) -> SujetDeControle:
	var sujet: SujetDeControle = SujetDeControle.new()
	sujet.nom = "heros"
	sujet.est_le_heros = true
	sujet.racine = _instancier_sans_scripts("res://scenes/heros/heros.tscn")
	# La caméra du héros prendrait la place de celle du contrôle.
	sujet.racine.get_node(^"PivotCamera").free()
	parent.add_child(sujet.racine)
	var modele: Node3D = sujet.racine.get_node(^"Modele/Visuel/HerosGlb")
	sujet.squelette = modele.find_children("*", "Skeleton3D", true, false)[0]

	# Comme `animation_heros.gd` : un os « Root », et les deux packs de gestes.
	if sujet.squelette.find_bone(&"Root") < 0:
		var racine_os: int = sujet.squelette.add_bone(&"Root")
		sujet.squelette.set_bone_parent(sujet.squelette.find_bone(&"Hips"), racine_os)
	sujet.joueur = AnimationPlayer.new()
	modele.add_child(sujet.joueur)
	sujet.joueur.root_motion_track = AnimationHeros.PISTE_RACINE
	for pack: Array in [[AnimationHeros.PACK_1, AnimationHeros.NOM_PACK_1],
			[AnimationHeros.PACK_2, AnimationHeros.NOM_PACK_2]]:
		var scene_du_pack: Node = (pack[0] as PackedScene).instantiate()
		var joueur_du_pack: AnimationPlayer = scene_du_pack.find_children("*", "AnimationPlayer", true, false)[0]
		sujet.joueur.add_animation_library(pack[1], joueur_du_pack.get_animation_library(&""))
		scene_du_pack.free()

	sujet._mesurer_le_corps()

	# L'épée dans la main droite : la même mesure que dans le jeu.
	var epee: Node3D = sujet.racine.get_node(^"Modele/Visuel/Armes/MainDroite/Epee")
	var lame: Lame = Lame.creer(epee, PART_DU_MANCHE_HEROS, 0.1)
	sujet.lames.append({
		"nom": "épée",
		"os": sujet.squelette.find_bone(&"RightHand"),
		"pied": epee.transform * lame.pied_local,
		"pointe": epee.transform * lame.pointe_locale,
		"ignore": sujet._os_ignores("avant-bras droit"),
	})

	# Les deux corrections du bras, faites comme dans `animation_heros.gd`.
	sujet._bras_arme = BrasArme.new()
	sujet.squelette.add_child(sujet._bras_arme)
	sujet._bras_arme.apprendre_la_pose(sujet.joueur.get_animation(&"Sword_Idle"),
			AnimationHeros.OS_DU_BRAS_ARME)
	sujet._lame_basse = TenueDeLame.new()
	sujet._lame_basse.os_de_la_main = sujet.squelette.find_bone(&"RightHand")
	sujet._lame_basse.lame_dans_la_main = epee.transform.basis.y.normalized()
	sujet._lame_basse.direction = AnimationHeros.DIRECTION_LAME_BASSE
	sujet.squelette.add_child(sujet._lame_basse)

	sujet.gestes = _gestes_du_heros(sujet.joueur, tous_les_gestes)
	sujet._passer_en_mode_manuel()
	return sujet


## Pose le personnage à l'instant `temps` du geste `geste`. La pose n'est
## vraiment calculée qu'à la prochaine image : mesurer pendant le signal
## `skeleton_updated` du squelette (les corrections du bras y sont faites).
func poser(geste: StringName, temps: float) -> void:
	if est_le_heros:
		# Les mêmes règles que dans `animation_heros.gd` (bras tenu en marche,
		# lame basse au repos), à pleine force.
		_bras_arme.influence = 1.0 if AnimationHeros.GESTES_BRAS_ARME.has(geste) else 0.0
		_lame_basse.influence = 1.0 if geste == &"Idle" else 0.0
	if joueur.current_animation != geste:
		joueur.play(geste)
	joueur.seek(temps, true)
	squelette.advance(0.0)


## Pose le personnage `temps` secondes après le début d'un fondu : il finissait
## le geste `depart`, et il passe au geste `arrivee` (comme dans le jeu).
## On fait le mélange nous-mêmes, os par os : au début du fondu, 100 % de la
## pose de départ ; à la fin, 100 % du nouveau geste.
func poser_un_fondu(depart: StringName, arrivee: StringName, temps: float) -> void:
	poser(depart, joueur.get_animation(depart).length)
	var poses_de_depart: Array[Transform3D] = []
	for os: int in squelette.get_bone_count():
		poses_de_depart.append(squelette.get_bone_pose(os))
	poser(arrivee, temps)
	var duree: float = DeplacementAnime.duree_du_fondu(depart, arrivee)
	var part: float = clampf(temps / duree, 0.0, 1.0) if duree > 0.0 else 1.0
	for os: int in squelette.get_bone_count():
		var a: Transform3D = poses_de_depart[os]
		var b: Transform3D = squelette.get_bone_pose(os)
		squelette.set_bone_pose_position(os, a.origin.lerp(b.origin, part))
		squelette.set_bone_pose_rotation(os, a.basis.get_rotation_quaternion().slerp(
				b.basis.get_rotation_quaternion(), part))


## Mesure la pose actuelle. Répond une ligne par capsule touchée par une lame :
## { os, lame, profondeur, point }. `point` est le point de la lame le plus
## enfoncé (pour le dessin).
func mesurer() -> Array[Dictionary]:
	var resultats: Array[Dictionary] = []
	var vers_le_monde: Transform3D = squelette.global_transform
	for lame: Dictionary in lames:
		var main: Transform3D = vers_le_monde * squelette.get_bone_global_pose(lame["os"])
		var pied: Vector3 = main * (lame["pied"] as Vector3)
		var pointe: Vector3 = main * (lame["pointe"] as Vector3)
		for capsule: Dictionary in capsules:
			if (lame["ignore"] as PackedInt32Array).has(capsule["os"]):
				continue
			var trait_capsule: Array[Vector3] = position_de_la_capsule(capsule)
			var rayon: float = rayon_de_la_capsule(capsule)
			var proches: PackedVector3Array = Geometry3D.get_closest_points_between_segments(
					pied, pointe, trait_capsule[0], trait_capsule[1])
			var profondeur: float = rayon - proches[0].distance_to(proches[1])
			if profondeur > 0.0:
				resultats.append({
					"os": capsule["nom"], "lame": lame["nom"],
					"profondeur": profondeur, "point": proches[0],
				})
	return resultats


## Les deux bouts d'une capsule, dans le monde, pour la pose actuelle.
func position_de_la_capsule(capsule: Dictionary) -> Array[Vector3]:
	var os: Transform3D = squelette.global_transform * squelette.get_bone_global_pose(capsule["os"])
	return [os * (capsule["bas"] as Vector3), os * (capsule["haut"] as Vector3)]


## L'épaisseur d'une capsule dans le monde (le boss est agrandi 1,8 fois).
func rayon_de_la_capsule(capsule: Dictionary) -> float:
	var os: Transform3D = squelette.global_transform * squelette.get_bone_global_pose(capsule["os"])
	return capsule["rayon"] * absf(os.basis.get_scale().x)


## Les deux bouts d'une lame, dans le monde, pour la pose actuelle.
func position_de_la_lame(lame: Dictionary) -> Array[Vector3]:
	var main: Transform3D = squelette.global_transform * squelette.get_bone_global_pose(lame["os"])
	return [main * (lame["pied"] as Vector3), main * (lame["pointe"] as Vector3)]


## Pour le mode visuel : le squelette refait ses corrections à chaque image.
func passer_en_mode_affichage() -> void:
	squelette.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE


# --- Préparation -------------------------------------------------------------

# Charge une scène et retire tous ses scripts : on veut le corps et ses
# gestes, pas l'intelligence du personnage (il ne doit ni marcher ni attaquer).
static func _instancier_sans_scripts(chemin: String) -> Node3D:
	var scene: PackedScene = load(chemin) as PackedScene
	if scene == null:
		return null
	var racine: Node = scene.instantiate()
	if not racine is Node3D:
		racine.free()
		return null
	for noeud: Node in [racine] + racine.find_children("*", "", true, false):
		noeud.set_script(null)
	return racine


# La valeur d'un réglage (une variable exportée) d'une scène, ou `defaut`.
static func _lire_un_reglage(chemin: String, reglage: StringName, defaut: Variant) -> Variant:
	var noeud: Node = (load(chemin) as PackedScene).instantiate()
	var valeur: Variant = noeud.get(reglage)
	noeud.free()
	return defaut if valeur == null else valeur


# Le contrôle avance les gestes lui-même, image par image.
func _passer_en_mode_manuel() -> void:
	joueur.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	squelette.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL


# Les gestes que le jeu fait jouer au héros, épée en main.
static func _gestes_du_heros(lecteur: AnimationPlayer, tous_les_gestes: bool) -> Array[StringName]:
	var liste: Array[StringName] = []
	if tous_les_gestes:
		for geste: StringName in lecteur.get_animation_list():
			liste.append(geste)
		return liste
	# Se déplacer et réagir (voir `animation_heros.gd`).
	for geste: StringName in AnimationHeros.EN_BOUCLE + AnimationHeros.GESTES_BRAS_ARME + [
			&"Roll", &"Hit_Head", &"Hit_Chest", &"ual2/Hit_Knockback_RM",
			&"ual2/LayToIdle", &"Spell_Simple_Shoot", &"ual2/Consume", &"Death01"]:
		if not liste.has(geste):
			liste.append(geste)
	# Les coups de l'épée et leurs retours en garde (voir `armes.gd`).
	for arme: Arme in Armes.creer_toutes():
		if arme.part_du_manche <= 0.0:
			continue  # Les poings : pas de lame.
		for coup: CoupArme in arme.coups:
			for geste: StringName in [coup.animation, coup.animation_retour]:
				if geste != &"" and not liste.has(geste):
					liste.append(geste)
	return liste.filter(func(geste: StringName) -> bool: return lecteur.has_animation(geste))


# Les os qu'une lame ne doit pas tester : l'avant-bras qui la tient.
func _os_ignores(nom_de_l_avant_bras: String) -> PackedInt32Array:
	var ignores: PackedInt32Array = PackedInt32Array()
	for capsule: Dictionary in capsules:
		if capsule["nom"] == nom_de_l_avant_bras:
			ignores.append(capsule["os"])
	return ignores


# Range chaque point des maillages sous l'os qui le fait le plus bouger, dans
# le repère de cet os, dans la pose de départ du modèle.
func _points_par_os() -> Dictionary:
	var points: Dictionary = {}
	for maillage: MeshInstance3D in racine.find_children("*", "MeshInstance3D", true, false):
		if maillage.skin == null or maillage.mesh == null:
			continue
		var peau: Skin = maillage.skin
		for surface: int in maillage.mesh.get_surface_count():
			var tableaux: Array = maillage.mesh.surface_get_arrays(surface)
			var sommets: PackedVector3Array = tableaux[Mesh.ARRAY_VERTEX]
			var numeros: PackedInt32Array = tableaux[Mesh.ARRAY_BONES]
			var poids: PackedFloat32Array = tableaux[Mesh.ARRAY_WEIGHTS]
			if sommets.is_empty() or numeros.is_empty():
				continue
			var par_sommet: int = numeros.size() / sommets.size()
			for i: int in sommets.size():
				var meilleur: int = 0
				for k: int in range(1, par_sommet):
					if poids[i * par_sommet + k] > poids[i * par_sommet + meilleur]:
						meilleur = k
				var lien: int = numeros[i * par_sommet + meilleur]
				var os: int = peau.get_bind_bone(lien)
				if os < 0:
					os = squelette.find_bone(peau.get_bind_name(lien))
				if os < 0:
					continue
				# La « pose de liaison » ramène le point dans le repère de l'os.
				# (Un PackedVector3Array se recopie : on le reprend, on ajoute, on le range.)
				var points_de_l_os: PackedVector3Array = points.get(os, PackedVector3Array())
				points_de_l_os.append(peau.get_bind_pose(lien) * sommets[i])
				points[os] = points_de_l_os
	return points


func _mesurer_le_corps() -> void:
	var points: Dictionary = _points_par_os()
	for os_du_corps: Array in OS_DU_CORPS:
		var os: int = _trouver_os(os_du_corps[1], os_du_corps[2])
		if os < 0 or not points.has(os):
			continue
		var capsule: Dictionary = _capsule_autour(points[os])
		if capsule.is_empty():
			continue
		capsule["nom"] = os_du_corps[0]
		capsule["os"] = os
		capsules.append(capsule)
	_points_des_mains = points



# Une capsule le long de l'axe de l'os (son Y), qui passe au milieu des points.
static func _capsule_autour(points: PackedVector3Array) -> Dictionary:
	if points.size() < 8:
		return {}
	var hauteurs: Array[float] = []
	var milieu: Vector2 = Vector2.ZERO
	for point: Vector3 in points:
		hauteurs.append(point.y)
		milieu += Vector2(point.x, point.z)
	milieu /= points.size()
	hauteurs.sort()
	var bas: float = hauteurs[int(BOUT_OUBLIE * (hauteurs.size() - 1))]
	var haut: float = hauteurs[int((1.0 - BOUT_OUBLIE) * (hauteurs.size() - 1))]
	var ecarts: Array[float] = []
	for point: Vector3 in points:
		if point.y >= bas and point.y <= haut:
			ecarts.append(Vector2(point.x, point.z).distance_to(milieu))
	ecarts.sort()
	var rayon: float = ecarts[int(part_des_points_dedans * (ecarts.size() - 1))]
	# Les bouts ronds de la capsule dépassent du trait de `rayon` : on raccourcit
	# le trait pour que la capsule entière tienne entre `bas` et `haut`.
	var centre: float = (bas + haut) * 0.5
	var demi_trait: float = maxf(0.0, (haut - bas) * 0.5 - rayon)
	return {
		"bas": Vector3(milieu.x, centre - demi_trait, milieu.y),
		"haut": Vector3(milieu.x, centre + demi_trait, milieu.y),
		"rayon": rayon,
	}


# L'arme d'une créature : les points de sa main qui sont loin de la main.
func _chercher_les_armes_peintes() -> void:
	for main: Array in MAINS:
		var os: int = _trouver_os(main[1], main[2])
		if os < 0 or not _points_des_mains.has(os):
			continue
		var loin: PackedVector3Array = PackedVector3Array()
		for point: Vector3 in _points_des_mains[os]:
			if point.length() > DISTANCE_DE_LA_MAIN:
				loin.append(point)
		if loin.size() < POINTS_MINIMUM_D_ARME:
			continue
		var trait_de_l_arme: Array[Vector3] = _axe_principal(loin)
		if trait_de_l_arme[0].distance_to(trait_de_l_arme[1]) < LONGUEUR_MINIMALE_D_ARME:
			continue
		# Le pied de la lame est le bout le plus proche de la main.
		if trait_de_l_arme[0].length() > trait_de_l_arme[1].length():
			trait_de_l_arme.reverse()
		lames.append({
			"nom": "arme (" + main[0] + ")",
			"os": os,
			"pied": trait_de_l_arme[0],
			"pointe": trait_de_l_arme[1],
			"ignore": _os_ignores(main[3]),
		})


# Le trait qui suit au mieux un nuage de points allongé (une épée, un bâton).
# On cherche la direction où les points s'étalent le plus (« analyse en
# composantes principales »), puis jusqu'où ils vont dans cette direction.
static func _axe_principal(points: PackedVector3Array) -> Array[Vector3]:
	var centre: Vector3 = Vector3.ZERO
	for point: Vector3 in points:
		centre += point
	centre /= points.size()
	# Le tableau d'étalement des points (la « covariance »).
	var etalement: Basis = Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	for point: Vector3 in points:
		var d: Vector3 = point - centre
		etalement.x += d * d.x
		etalement.y += d * d.y
		etalement.z += d * d.z
	# On multiplie une direction par ce tableau, encore et encore : elle finit
	# par pointer là où les points s'étalent le plus.
	var direction: Vector3 = Vector3(0.3, 1.0, 0.2).normalized()
	for _tour: int in 40:
		var suivante: Vector3 = etalement * direction
		if suivante.length() < 0.000001:
			break
		direction = suivante.normalized()
	var plus_bas: float = INF
	var plus_haut: float = -INF
	for point: Vector3 in points:
		var position_sur_l_axe: float = (point - centre).dot(direction)
		plus_bas = minf(plus_bas, position_sur_l_axe)
		plus_haut = maxf(plus_haut, position_sur_l_axe)
	return [centre + direction * plus_bas, centre + direction * plus_haut]


func _trouver_os(nom_heros: String, nom_creature: String) -> int:
	var os: int = squelette.find_bone(nom_heros)
	return os if os >= 0 else squelette.find_bone(nom_creature)

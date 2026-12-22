extends RefCounted
class_name CorpsEnCapsules
## CorpsEnCapsules : le corps d'un personnage, simplifié en « saucisses »,
## et l'arme qu'il tient. Sert à savoir si une lame entre dans le corps.
##
## Deux fichiers s'en servent, et mesurent donc EXACTEMENT pareil :
##   - `scripts/animation/garde_de_lame.gd`, pendant le jeu, pour sortir la
##     lame du corps ;
##   - le contrôle des traversées (`scenes/outils/controle_traversees/`),
##     pour trouver les gestes où la lame entre dans le corps.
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
## `scripts/combat/lame.gd`), rangé dans le repère de la main qui la tient.
## Pour le héros, l'épée est un modèle à part : on réutilise `Lame.creer`.
## Pour les créatures, l'arme est peinte dans le même maillage que l'armure :
## on prend les points du maillage qui suivent la main, et on garde ceux qui
## sont loin de la main (la lame, pas le gant).
##
## LA PROFONDEUR. Pour chaque capsule, on cherche la plus petite distance
## entre le trait de la lame et le trait de la capsule. Si cette distance est
## plus petite que l'épaisseur de la capsule, la lame est dedans :
##     profondeur = épaisseur de la capsule − distance
## On ne compare pas la lame avec l'avant-bras qui la tient : lui, il la
## touche forcément.
##
## Tout est mesuré dans le repère du squelette (pas dans le monde) : c'est le
## repère des os, et la taille du modèle n'y change rien.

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
## Le code « R » ou « L » est celui de `Creature.bras_armes`.
const MAINS: Array[Array] = [
	["main droite", "RightHand", "DEF-hand.R", "avant-bras droit", "R"],
	["main gauche", "LeftHand", "DEF-hand.L", "avant-bras gauche", "L"],
]

## Sur la longueur d'un os, on oublie les 5 % de points les plus bas et les
## plus hauts : ce sont souvent des points partagés avec l'os voisin.
const BOUT_OUBLIE: float = 0.05
## Une créature porte une arme si des points de sa main vont plus loin que ça
## (en mètres, à la taille du modèle) : un gant n'est pas une arme.
const DISTANCE_DE_LA_MAIN: float = 0.2
## (0.25 : une dague courte compte ; les griffes et les gants restent plus courts.)
const LONGUEUR_MINIMALE_D_ARME: float = 0.25
const POINTS_MINIMUM_D_ARME: int = 20

## La part des points du maillage qu'on met DANS la capsule (0.5 = la médiane).
## Le contrôle peut la changer (option `--enveloppe`) : 0.9 donne un corps
## épais comme l'armure, pour trouver aussi les lames qui frôlent l'armure.
static var part_des_points_dedans: float = 0.5

## Les mesures rangées à l'avance (outil `scenes/outils/allures/`), et le
## réglage qui demande de les refaire et de les ranger.
const DOSSIER_DES_MESURES: String = "res://scripts/combat/corps"
static var sauver_les_mesures: bool = false

# Ce qui a déjà été mesuré, par modèle : lire les milliers de points d'un
# maillage prend du temps, on ne le fait qu'une fois par sorte de personnage.
static var _memoire: Dictionary = {}

## Les capsules : { nom, os, bas, haut, rayon }, dans le repère de leur os.
var capsules: Array[Dictionary] = []
## Les armes peintes dans le maillage (créatures) : { nom, cote, os, pied, pointe, ignore }.
var armes_peintes: Array[Dictionary] = []


## Mesure le corps du personnage dont `squelette` porte les maillages.
static func mesurer(squelette: Skeleton3D) -> CorpsEnCapsules:
	var maillages: Array[Node] = squelette.find_children("*", "MeshInstance3D", true, false)
	var cle: String = ",".join(maillages.map(func(m: MeshInstance3D) -> String:
			return str(m.mesh.get_instance_id()) if m.mesh != null else "")) + "|" + str(part_des_points_dedans)
	if _memoire.has(cle):
		return _memoire[cle]
	# Déjà mesuré et rangé dans un fichier ? Lire les points d'un maillage que
	# la carte graphique dessine déjà coûte cher (40 à 75 ms : une image
	# figée à l'apparition de chaque nouvelle sorte de créature).
	var fichier: String = _fichier_du_corps(squelette)
	if fichier != "" and not sauver_les_mesures and FileAccess.file_exists(fichier):
		var rangees: Dictionary = FileAccess.open(fichier, FileAccess.READ).get_var()
		var lu: CorpsEnCapsules = CorpsEnCapsules.new()
		lu.capsules.assign(rangees["capsules"])
		lu.armes_peintes.assign(rangees["armes_peintes"])
		_memoire[cle] = lu
		return lu
	var corps: CorpsEnCapsules = CorpsEnCapsules.new()
	var points: Dictionary = _points_par_os(squelette, maillages)
	for os_du_corps: Array in OS_DU_CORPS:
		var os: int = trouver_os(squelette, os_du_corps[1], os_du_corps[2])
		if os < 0 or not points.has(os):
			continue
		var capsule: Dictionary = _capsule_autour(points[os])
		if capsule.is_empty():
			continue
		capsule["nom"] = os_du_corps[0]
		capsule["os"] = os
		corps.capsules.append(capsule)
	corps._chercher_les_armes_peintes(squelette, points)
	_memoire[cle] = corps
	if sauver_les_mesures and fichier != "":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER_DES_MESURES))
		FileAccess.open(fichier, FileAccess.WRITE).store_var(
				{"capsules": corps.capsules, "armes_peintes": corps.armes_peintes})
	return corps


# Le fichier où sont rangées les mesures du modèle de ce squelette.
static func _fichier_du_corps(squelette: Skeleton3D) -> String:
	var modele: Node = squelette.owner
	if modele == null or modele.scene_file_path == "":
		return ""
	return "%s/%s_%d.corps" % [DOSSIER_DES_MESURES, modele.scene_file_path.get_file().get_basename(),
			roundi(part_des_points_dedans * 100.0)]


## Les os à ne pas comparer avec une lame tenue par cette main (« R » ou « L ») :
## l'avant-bras qui la tient.
func os_ignores(cote: String) -> PackedInt32Array:
	var ignores: PackedInt32Array = PackedInt32Array()
	for main: Array in MAINS:
		if main[4] != cote:
			continue
		for capsule: Dictionary in capsules:
			if capsule["nom"] == main[3]:
				ignores.append(capsule["os"])
	return ignores


## Où la lame entre dans le corps, pour la pose actuelle du squelette.
## Répond une ligne par capsule traversée : { capsule, profondeur, point,
## pousse }. `point` : le point de la lame le plus enfoncé ; `pousse` : la
## direction qui le fait sortir de la capsule. Tout est dans le repère du
## squelette. `lame` : { os, pied, pointe, ignore }. `marge` : on compte aussi
## une lame qui passe à moins de `marge` du corps (sa profondeur inclut la marge).
func traversees(squelette: Skeleton3D, lame: Dictionary, marge: float = 0.0) -> Array[Dictionary]:
	var resultats: Array[Dictionary] = []
	var main: Transform3D = squelette.get_bone_global_pose(lame["os"])
	var pied: Vector3 = main * (lame["pied"] as Vector3)
	var pointe: Vector3 = main * (lame["pointe"] as Vector3)
	for capsule: Dictionary in capsules:
		if (lame["ignore"] as PackedInt32Array).has(capsule["os"]):
			continue
		var os: Transform3D = squelette.get_bone_global_pose(capsule["os"])
		var bas: Vector3 = os * (capsule["bas"] as Vector3)
		var haut: Vector3 = os * (capsule["haut"] as Vector3)
		var rayon: float = capsule["rayon"] * absf(os.basis.get_scale().x)
		var proches: PackedVector3Array = Geometry3D.get_closest_points_between_segments(pied, pointe, bas, haut)
		var ecart: Vector3 = proches[0] - proches[1]
		var profondeur: float = rayon + marge - ecart.length()
		if profondeur <= 0.0:
			continue
		var pousse: Vector3 = ecart.normalized() if ecart.length() > 0.001 else _une_perpendiculaire(pointe - pied, haut - bas)
		resultats.append({"capsule": capsule, "profondeur": profondeur, "point": proches[0], "pousse": pousse})
	return resultats


static func trouver_os(squelette: Skeleton3D, nom_heros: String, nom_creature: String) -> int:
	var os: int = squelette.find_bone(nom_heros)
	return os if os >= 0 else squelette.find_bone(nom_creature)


# --- Mesure du modèle -------------------------------------------------------

# Range chaque point des maillages sous l'os qui le fait le plus bouger, dans
# le repère de cet os, dans la pose de départ du modèle.
static func _points_par_os(squelette: Skeleton3D, maillages: Array[Node]) -> Dictionary:
	var points: Dictionary = {}
	for maillage: MeshInstance3D in maillages:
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
func _chercher_les_armes_peintes(squelette: Skeleton3D, points: Dictionary) -> void:
	for main: Array in MAINS:
		var os: int = trouver_os(squelette, main[1], main[2])
		if os < 0 or not points.has(os):
			continue
		var loin: PackedVector3Array = PackedVector3Array()
		for point: Vector3 in points[os]:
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
		armes_peintes.append({
			"nom": "arme (" + main[0] + ")",
			"cote": main[4],
			"os": os,
			"pied": trait_de_l_arme[0],
			"pointe": trait_de_l_arme[1],
			"ignore": os_ignores(main[4]),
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


# Une direction perpendiculaire à la lame et à l'os (quand la lame passe pile
# sur l'axe de l'os, il n'y a pas de « côté » évident pour la sortir).
static func _une_perpendiculaire(sens_lame: Vector3, sens_os: Vector3) -> Vector3:
	var perpendiculaire: Vector3 = sens_lame.cross(sens_os)
	if perpendiculaire.length() < 0.001:
		perpendiculaire = sens_lame.cross(Vector3.UP)
	return perpendiculaire.normalized()

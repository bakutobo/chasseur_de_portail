extends RefCounted
class_name BlocsGris
## BlocsGris : la boîte à cubes pour construire une zone en « maquette grise ».
##
## Une maquette grise sert à juger les tailles, les distances et le chemin
## avant de fabriquer le vrai décor dans Blender. Tout est en blocs simples,
## et ce qu'on voit est solide (sauf si on demande le contraire).
##
##     var blocs := BlocsGris.new($Navigation/Decor)
##     blocs.bloc("Sol", Vector3(-10, -1, -10), Vector3(10, 0, 10))
##     blocs.escalier("Marches", Vector3(0, 0, 10), Vector3(0, 5, -2), 8.0, 0.0)
##
## Un bloc se donne par ses deux coins opposés (le plus petit x, y, z, puis le
## plus grand) : on lit tout de suite où il commence et où il finit.
## On accroche tout sous `Navigation/Decor` : le navmesh, les pieds du héros
## (`SolDesPieds`) et la caméra s'en servent.

const GRIS_SOL: Color = Color(0.42, 0.43, 0.45)
const GRIS_MUR: Color = Color(0.55, 0.56, 0.58)
const GRIS_ROCHE: Color = Color(0.32, 0.33, 0.36)
const GRIS_CLAIR: Color = Color(0.7, 0.7, 0.71)
const GRIS_BOIS: Color = Color(0.46, 0.41, 0.36)

const COUCHE_MONDE: int = 1
## L'épaisseur d'une rampe et celle des murs d'une salle.
const EPAISSEUR_RAMPE: float = 0.5
const EPAISSEUR_MUR: float = 1.0
## Un garde-corps est plus haut que le saut du héros (0,96 m).
const HAUTEUR_GARDE_CORPS: float = 1.2
const EPAISSEUR_GARDE_CORPS: float = 0.3
const HAUTEUR_D_UNE_MARCHE: float = 0.2
## Les formes rondes : le nombre de côtés d'un tube, et sa longueur entre deux coupes.
const COTES_D_UN_TUBE: int = 9
const PAS_D_UN_TUBE: float = 1.6

# Un seul maillage par taille de bloc, et une seule matière par couleur, gardés
# pour toute la partie : revenir dans une zone n'en refabrique pas.
static var _maillages: Dictionary = {}
static var _matieres: Dictionary = {}

var _parent: Node3D = null
var _numero: int = 0


func _init(parent: Node3D) -> void:
	_parent = parent


## Un bloc droit, donné par ses deux coins.
func bloc(nom: String, mini: Vector3, maxi: Vector3, couleur: Color = GRIS_MUR,
		est_solide: bool = true) -> void:
	bloc_tourne(nom, (mini + maxi) / 2.0, maxi - mini, Basis.IDENTITY, couleur, est_solide)


## Un bloc donné par son centre et sa taille, tourné comme on veut.
## `lueur` : 0 = une matière normale, plus = il brille (four, veine...).
func bloc_tourne(nom: String, centre: Vector3, taille: Vector3, orientation: Basis,
		couleur: Color = GRIS_MUR, est_solide: bool = true, lueur: float = 0.0) -> void:
	var forme: BoxShape3D = null
	if est_solide:
		forme = BoxShape3D.new()
		forme.size = taille
	_poser(nom, _boite(taille), forme, Transform3D(orientation, centre), couleur, lueur)


## Un toit à deux pentes, dont le faîte suit l'axe Z.
func toit(nom: String, mini: Vector3, maxi: Vector3, couleur: Color = GRIS_ROCHE) -> void:
	var taille: Vector3 = maxi - mini
	var cle: String = "toit %s" % taille
	if not _maillages.has(cle):
		var prisme := PrismMesh.new()
		prisme.size = taille
		_maillages[cle] = prisme
	var maillage: Mesh = _maillages[cle]
	_poser(nom, maillage, maillage.create_convex_shape(),
			Transform3D(Basis.IDENTITY, (mini + maxi) / 2.0), couleur, 0.0)


## Un cylindre (puits, roue...), qui part de `pied` et suit l'axe Y de
## `orientation` (debout si on ne dit rien).
func cylindre(nom: String, pied: Vector3, rayon: float, hauteur: float, couleur: Color = GRIS_MUR,
		orientation: Basis = Basis.IDENTITY, est_solide: bool = true) -> void:
	var cle: String = "cylindre %s %s" % [rayon, hauteur]
	if not _maillages.has(cle):
		var rond := CylinderMesh.new()
		rond.top_radius = rayon
		rond.bottom_radius = rayon
		rond.height = hauteur
		rond.radial_segments = 16
		_maillages[cle] = rond
	var forme: CylinderShape3D = null
	if est_solide:
		forme = CylinderShape3D.new()
		forme.radius = rayon
		forme.height = hauteur
	_poser(nom, _maillages[cle], forme,
			Transform3D(orientation, pied + orientation.y * hauteur / 2.0), couleur, 0.0)


## Une rampe visible : on marche dessus de `depart` à `arrivee` (au milieu).
func rampe(nom: String, depart: Vector3, arrivee: Vector3, largeur: float, couleur: Color = GRIS_SOL) -> void:
	var orientation: Basis = _le_long(depart, arrivee)
	bloc_tourne(nom, (depart + arrivee) / 2.0 - orientation.y * EPAISSEUR_RAMPE / 2.0,
			Vector3(largeur, EPAISSEUR_RAMPE, depart.distance_to(arrivee)), orientation, couleur)


## Un escalier : des marches qu'on voit, et dessous une rampe invisible, pleine
## jusqu'à la hauteur `fond` : c'est elle que le héros monte, sans trébucher.
func escalier(nom: String, depart: Vector3, arrivee: Vector3, largeur: float, fond: float) -> void:
	var a_plat := Vector3(arrivee.x - depart.x, 0.0, arrivee.z - depart.z)
	var avant: Vector3 = a_plat.normalized()
	var cote: Vector3 = Vector3.UP.cross(avant)
	var montee: float = arrivee.y - depart.y
	var nombre: int = maxi(1, roundi(absf(montee) / HAUTEUR_D_UNE_MARCHE))
	var profondeur: float = a_plat.length() / nombre
	var orientation := Basis(cote, Vector3.UP, avant)
	for i: int in nombre:
		# La rampe passe au milieu de chaque marche.
		var haut: float = depart.y + montee * (i + 0.5) / nombre
		var centre: Vector3 = depart + avant * profondeur * (i + 0.5)
		centre.y = (haut + fond) / 2.0
		# « Details » : la caméra ne bute pas sur chaque marche (voir SolDesPieds).
		bloc_tourne("Details_" + nom, centre, Vector3(largeur, haut - fond, profondeur), orientation,
				GRIS_CLAIR if i % 2 == 0 else GRIS_SOL, false)
	var points: PackedVector3Array = []
	for bout: Vector3 in [depart, arrivee]:
		for sens: float in [-0.5, 0.5]:
			points.append(bout + cote * largeur * sens)
			points.append(Vector3(bout.x, fond - EPAISSEUR_RAMPE, bout.z) + cote * largeur * sens)
	var forme := ConvexPolygonShape3D.new()
	forme.points = points
	_poser("Rampe_" + nom, null, forme, Transform3D.IDENTITY, GRIS_SOL, 0.0)


## Un garde-corps le long d'un bord, à plat ou en pente (`a` et `b` : au sol).
func garde_corps(nom: String, a: Vector3, b: Vector3, couleur: Color = GRIS_BOIS) -> void:
	var orientation: Basis = _le_long(a, b)
	bloc_tourne(nom, (a + b) / 2.0 + orientation.y * HAUTEUR_GARDE_CORPS / 2.0,
			Vector3(EPAISSEUR_GARDE_CORPS, HAUTEUR_GARDE_CORPS, a.distance_to(b)), orientation, couleur)


## Un mur percé de portes. Chaque trou : [début, fin, bas, haut], début et fin
## mesurés le long du mur (sur x ou sur z, le plus long des deux).
func mur_perce(nom: String, mini: Vector3, maxi: Vector3, trous: Array = [], couleur: Color = GRIS_MUR) -> void:
	var axe: int = Vector3.AXIS_X if maxi.x - mini.x >= maxi.z - mini.z else Vector3.AXIS_Z
	var debut: float = mini[axe]
	for trou: Array in trous:
		_morceau(nom, mini, maxi, axe, debut, trou[0], mini.y, maxi.y, couleur)
		_morceau(nom, mini, maxi, axe, trou[0], trou[1], mini.y, trou[2], couleur)
		_morceau(nom, mini, maxi, axe, trou[0], trou[1], trou[3], maxi.y, couleur)
		debut = trou[1]
	_morceau(nom, mini, maxi, axe, debut, maxi[axe], mini.y, maxi.y, couleur)


## Une salle fermée : sol, plafond et quatre murs. `mini` et `maxi` sont les
## coins de l'intérieur. `trous` : "nord" (-Z), "sud", "est" (+X) ou "ouest"
## → la liste des ouvertures de ce mur (voir `mur_perce`).
func salle(nom: String, mini: Vector3, maxi: Vector3, trous: Dictionary = {}, couleur: Color = GRIS_ROCHE) -> void:
	var e: float = EPAISSEUR_MUR
	bloc(nom + "_Sol", Vector3(mini.x - e, mini.y - e, mini.z - e), Vector3(maxi.x + e, mini.y, maxi.z + e), GRIS_SOL)
	bloc(nom + "_Plafond", Vector3(mini.x - e, maxi.y, mini.z - e), Vector3(maxi.x + e, maxi.y + e, maxi.z + e), couleur)
	mur_perce(nom + "_Nord", Vector3(mini.x - e, mini.y, mini.z - e), Vector3(maxi.x + e, maxi.y, mini.z), trous.get("nord", []), couleur)
	mur_perce(nom + "_Sud", Vector3(mini.x - e, mini.y, maxi.z), Vector3(maxi.x + e, maxi.y, maxi.z + e), trous.get("sud", []), couleur)
	mur_perce(nom + "_Ouest", Vector3(mini.x - e, mini.y, mini.z), Vector3(mini.x, maxi.y, maxi.z), trous.get("ouest", []), couleur)
	mur_perce(nom + "_Est", Vector3(maxi.x, mini.y, mini.z), Vector3(maxi.x + e, maxi.y, maxi.z), trous.get("est", []), couleur)


## Un couloir droit, à plat ou en pente, ouvert aux deux bouts.
func couloir(nom: String, depart: Vector3, arrivee: Vector3, largeur: float, hauteur: float,
		couleur: Color = GRIS_ROCHE) -> void:
	var e: float = EPAISSEUR_MUR
	rampe(nom + "_Sol", depart, arrivee, largeur + 2.0 * e)
	var orientation: Basis = _le_long(depart, arrivee)
	var milieu: Vector3 = (depart + arrivee) / 2.0
	bloc_tourne(nom + "_Plafond", milieu + Vector3.UP * hauteur + orientation.y * e / 2.0,
			Vector3(largeur + 2.0 * e, e, depart.distance_to(arrivee)), orientation, couleur)
	var bas: float = minf(depart.y, arrivee.y) - e
	var haut: float = maxf(depart.y, arrivee.y) + hauteur + e
	var a_plat: float = Vector2(arrivee.x - depart.x, arrivee.z - depart.z).length()
	var cote: Vector3 = orientation.x
	for sens: float in [-0.5, 0.5]:
		var centre: Vector3 = milieu + cote * sens * (largeur + e)
		centre.y = (bas + haut) / 2.0
		bloc_tourne(nom + "_Mur", centre, Vector3(e, haut - bas, a_plat),
				Basis(cote, Vector3.UP, cote.cross(Vector3.UP)), couleur)


## Une dalle (ou un pilier) à plat, dont on donne le contour vu de dessus :
## des points (x, z). Le contour doit être bombé, sans creux.
func prisme(nom: String, contour: PackedVector2Array, bas: float, haut: float, couleur: Color = GRIS_SOL) -> void:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_smooth_group(-1)
	var dessus: PackedVector3Array = []
	var dessous: PackedVector3Array = []
	for point: Vector2 in contour:
		dessus.append(Vector3(point.x, haut, point.y))
		dessous.append(Vector3(point.x, bas, point.y))
	var milieu := Vector3.ZERO
	for point: Vector3 in dessus:
		milieu += point / dessus.size()
	for i: int in contour.size():
		var j: int = (i + 1) % contour.size()
		_face(outil, [milieu, dessus[i], dessus[j]], milieu + Vector3.DOWN)
		_face(outil, [dessous[i], dessous[j], dessus[j], dessus[i]], milieu + Vector3.DOWN * (haut - bas) * 0.5)
	for i: int in range(1, contour.size() - 1):
		_face(outil, [dessous[0], dessous[i], dessous[i + 1]], milieu)
	outil.generate_normals()
	var forme := ConvexPolygonShape3D.new()
	forme.points = dessus + dessous
	_poser(nom, outil.commit(), forme, Transform3D.IDENTITY, couleur, 0.0)


## Un tube courbe qui change d'épaisseur : un tronc, une racine, une branche,
## une ronce. Il passe par tous les `points`, avec un rayon pour chacun.
func tube(nom: String, points: Array, rayons: Array, couleur: Color = GRIS_BOIS, est_solide: bool = true) -> void:
	var coupes: Array[PackedVector3Array] = []
	var cote := Vector3.ZERO
	for i: int in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var avant: Vector3 = points[i - 1] if i > 0 else a * 2.0 - b
		var apres: Vector3 = points[i + 2] if i + 2 < points.size() else b * 2.0 - a
		var nombre: int = maxi(1, ceili(a.distance_to(b) / maxf(PAS_D_UN_TUBE, float(rayons[i]) * 0.6)))
		for k: int in nombre + (1 if i == points.size() - 2 else 0):
			var t: float = float(k) / nombre
			var ici: Vector3 = a.cubic_interpolate(b, avant, apres, t)
			var sens: Vector3 = (a.cubic_interpolate(b, avant, apres, t + 0.02) - a.cubic_interpolate(b, avant, apres, t - 0.02)).normalized()
			if cote == Vector3.ZERO:
				cote = sens.cross(Vector3.RIGHT if absf(sens.x) < 0.8 else Vector3.UP)
			cote = (cote - sens * cote.dot(sens)).normalized()
			var coupe: PackedVector3Array = []
			for c: int in COTES_D_UN_TUBE:
				coupe.append(ici + cote.rotated(sens, TAU * c / COTES_D_UN_TUBE) * lerpf(rayons[i], rayons[i + 1], t))
			coupes.append(coupe)
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	var formes: Array[Shape3D] = []
	for i: int in coupes.size() - 1:
		for c: int in COTES_D_UN_TUBE:
			var d: int = (c + 1) % COTES_D_UN_TUBE
			for point: Vector3 in [coupes[i][c], coupes[i + 1][c], coupes[i + 1][d], coupes[i][c], coupes[i + 1][d], coupes[i][d]]:
				outil.add_vertex(point)
		if est_solide:
			var forme := ConvexPolygonShape3D.new()
			forme.points = coupes[i] + coupes[i + 1]
			formes.append(forme)
	outil.index()
	outil.generate_normals()
	_poser_plusieurs_formes(nom, outil.commit(), formes, couleur)


## Une masse ronde (un feuillage), sans rien de solide.
func boule(nom: String, centre: Vector3, taille: Vector3, couleur: Color) -> void:
	if not _maillages.has("boule"):
		var ronde := SphereMesh.new()
		ronde.radius = 0.5
		ronde.height = 1.0
		ronde.radial_segments = 14
		ronde.rings = 7
		_maillages["boule"] = ronde
	_poser(nom, _maillages["boule"], null, Transform3D(Basis.from_scale(taille), centre), couleur, 0.0)


## Une plateforme en anneau autour d'un tronc, avec son garde-corps au bord.
## `ouvertures` : [un point du bord, la largeur du passage] pour chaque accès.
func anneau(nom: String, centre: Vector3, dedans: float, dehors: float, ouvertures: Array = [],
		couleur: Color = GRIS_BOIS) -> void:
	const PARTS: int = 32
	const BOUTS: int = 4
	for i: int in PARTS:
		var a := Vector2.from_angle(TAU * i / PARTS)
		var b := Vector2.from_angle(TAU * (i + 1) / PARTS)
		var c := Vector2(centre.x, centre.z)
		prisme(nom, PackedVector2Array([c + a * dedans, c + a * dehors, c + b * dehors, c + b * dedans]),
				centre.y - EPAISSEUR_RAMPE, centre.y, couleur)
		var debut := Vector3(a.x, 0, a.y) * (dehors - 0.2) + centre
		var fin := Vector3(b.x, 0, b.y) * (dehors - 0.2) + centre
		for k: int in BOUTS:
			var p: Vector3 = debut.lerp(fin, float(k) / BOUTS)
			var q: Vector3 = debut.lerp(fin, float(k + 1) / BOUTS)
			if not ouvertures.any(func(o: Array) -> bool:
					return Vector2(o[0].x - (p.x + q.x) / 2.0, o[0].z - (p.z + q.z) / 2.0).length() < float(o[1]) / 2.0 + 0.2):
				garde_corps(nom + "_GardeCorps", p, q, GRIS_CLAIR)


## Un pont de bois suspendu : il pend un peu au milieu (`creux`, en mètres).
## Ses deux bouts sont à plat, pour qu'on n'y bute pas en arrivant.
func passerelle(nom: String, depart: Vector3, arrivee: Vector3, largeur: float, creux: float) -> void:
	const PARTS: int = 10
	const BOUT_A_PLAT: float = 0.9
	var a_plat: Vector3 = ((arrivee - depart) * Vector3(1, 0, 1)).normalized() * BOUT_A_PLAT
	var cote: Vector3 = _le_long(depart, arrivee).x * (largeur / 2.0 - 0.1)
	var points: PackedVector3Array = [depart]
	for i: int in PARTS + 1:
		var t: float = float(i) / PARTS
		points.append((depart + a_plat).lerp(arrivee - a_plat, t) + Vector3.DOWN * creux * 4.0 * t * (1.0 - t))
	points.append(arrivee)
	for i: int in points.size() - 1:
		rampe(nom, points[i], points[i + 1], largeur, GRIS_BOIS)
		for sens: float in [-1.0, 1.0]:
			garde_corps(nom + "_GardeCorps", points[i] + cote * sens, points[i + 1] + cote * sens, GRIS_CLAIR)


## Une lampe sans décor.
func lampe(point: Vector3, couleur: Color, force: float, portee: float, ombres: bool = false) -> void:
	var lumiere := OmniLight3D.new()
	lumiere.position = point
	lumiere.light_color = couleur
	lumiere.light_energy = force
	lumiere.omni_range = portee
	lumiere.shadow_enabled = ombres
	_parent.add_child(lumiere)


## Un texte qui nomme un lieu, le temps de la maquette.
func pancarte(texte: String, point: Vector3) -> void:
	var etiquette := Label3D.new()
	etiquette.text = texte
	etiquette.position = point
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiquette.pixel_size = 0.008
	etiquette.font_size = 64
	etiquette.outline_size = 16
	_parent.add_child(etiquette)


# Un morceau de mur entre `debut` et `fin` ; rien s'il est vide.
func _morceau(nom: String, mini: Vector3, maxi: Vector3, axe: int, debut: float, fin: float,
		bas: float, haut: float, couleur: Color) -> void:
	if fin - debut < 0.01 or haut - bas < 0.01:
		return
	var a: Vector3 = mini
	var b: Vector3 = maxi
	a[axe] = debut
	b[axe] = fin
	a.y = bas
	b.y = haut
	bloc(nom, a, b, couleur)


# L'orientation d'une pièce posée de `a` à `b` : Z le long, X à plat sur le côté.
func _le_long(a: Vector3, b: Vector3) -> Basis:
	var avant: Vector3 = (b - a).normalized()
	var cote: Vector3 = Vector3.UP.cross(avant).normalized()
	return Basis(cote, avant.cross(cote), avant)


func _boite(taille: Vector3) -> Mesh:
	var cle: String = "boite %s" % taille
	if not _maillages.has(cle):
		var boite := BoxMesh.new()
		boite.size = taille
		_maillages[cle] = boite
	return _maillages[cle]


func _matiere(couleur: Color, lueur: float) -> StandardMaterial3D:
	var cle: String = "%s %s" % [couleur, lueur]
	if not _matieres.has(cle):
		var matiere := StandardMaterial3D.new()
		matiere.albedo_color = couleur
		matiere.roughness = 0.95
		if lueur > 0.0:
			matiere.emission_enabled = true
			matiere.emission = couleur
			matiere.emission_energy_multiplier = lueur
		_matieres[cle] = matiere
	return _matieres[cle]


# Pose une pièce : son corps solide s'il y a une `forme`, son dessin s'il y a
# un `maillage`. Les noms sont numérotés : deux pièces peuvent s'appeler pareil.
func _poser(nom: String, maillage: Mesh, forme: Shape3D, place: Transform3D, couleur: Color, lueur: float) -> void:
	_numero += 1
	var support: Node3D = null
	if forme != null:
		var corps := StaticBody3D.new()
		corps.collision_layer = COUCHE_MONDE
		corps.collision_mask = 0
		var collision := CollisionShape3D.new()
		collision.shape = forme
		corps.add_child(collision)
		support = corps
	if maillage != null:
		var dessin := MeshInstance3D.new()
		dessin.name = "%s_%03d" % [nom, _numero]
		dessin.mesh = maillage
		dessin.material_override = _matiere(couleur, lueur)
		if support != null:
			support.add_child(dessin)
		else:
			support = dessin
	support.name = "%s_%03d" % [nom, _numero]
	support.transform = place
	_parent.add_child(support)


# Une pièce dont le corps solide a plusieurs morceaux (une forme solide doit
# être bombée : un tube courbe se découpe donc en tronçons).
func _poser_plusieurs_formes(nom: String, maillage: Mesh, formes: Array[Shape3D], couleur: Color) -> void:
	if formes.is_empty():
		_poser(nom, maillage, null, Transform3D.IDENTITY, couleur, 0.0)
		return
	_poser(nom, maillage, formes[0], Transform3D.IDENTITY, couleur, 0.0)
	var corps: Node = _parent.get_child(_parent.get_child_count() - 1)
	for forme: Shape3D in formes.slice(1):
		var collision := CollisionShape3D.new()
		collision.shape = forme
		corps.add_child(collision)


# Une face plate à trois ou quatre coins, tournée du côté opposé à `dedans`.
func _face(outil: SurfaceTool, coins: Array, dedans: Vector3) -> void:
	var vers_dehors: Vector3 = (coins[1] - coins[0]).cross(coins[2] - coins[0])
	# Godot montre la face dont les coins tournent dans le sens des aiguilles.
	if vers_dehors.dot(coins[0] - dedans) > 0.0:
		coins.reverse()
	for i: int in range(1, coins.size() - 1):
		for point: Vector3 in [coins[0], coins[i], coins[i + 1]]:
			outil.add_vertex(point)

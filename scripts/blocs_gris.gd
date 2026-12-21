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

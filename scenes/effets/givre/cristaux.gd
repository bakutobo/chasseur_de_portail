extends MeshInstance3D
class_name Cristaux
## Cristaux : une touffe de cristaux de glace qui jaillit du sol, reste, puis
## casse (`eclater`) ou rentre sous terre (`fondre`).
##
##     var touffe := Cristaux.planter(parent, position, Cristaux.PIED)
##     touffe.jaillir(0.2)
##
## Les formes sont fabriquées une seule fois, par le calcul (`preparer`). Un
## cristal est un prisme à six côtés inégaux, à facettes, avec une pointe de
## travers : comme un quartz, jamais deux fois le même.

## Les formes.
const PIED: StringName = &"pied"       # Ce qui enserre les jambes d'un ennemi gelé.
const MUR: StringName = &"mur"         # Une muraille, le long de X.
const COURONNE: StringName = &"couronne"   # Les cercles du Grand Froid (rayon 1).
const LANCE: StringName = &"lance"     # La lance, la pointe vers -Z.
const BOUQUET: StringName = &"bouquet" # Un gros cristal et ses petits.
const VARIANTES: int = 3               # Pour PIED et BOUQUET.

const LARGEUR_DU_MUR: float = 5.0
const RAYON_DE_LA_COURONNE: float = 8.0
const LONGUEUR_DE_LA_LANCE: float = 2.3
## Le pied des cristaux est enterré : on ne voit jamais dessous.
const SOUS_TERRE: float = 0.25

static var _formes: Dictionary = {}

var _suite: Tween = null


static func preparer() -> void:
	for numero: int in VARIANTES:
		forme(PIED, numero)
		forme(BOUQUET, numero)
	for nom: StringName in [MUR, COURONNE, LANCE]:
		forme(nom)


static func planter(parent: Node, ou: Vector3, nom: StringName, numero: int = 0) -> Cristaux:
	var touffe := Cristaux.new()
	touffe.mesh = forme(nom, numero % VARIANTES)
	touffe.material_override = Givre.matiere_de_glace()
	parent.add_child(touffe)
	touffe.global_position = ou
	touffe.regler(0.0, &"pousse")
	return touffe


## Sort de terre en `duree` secondes (chaque cristal a son retard).
func jaillir(duree: float) -> void:
	_recommencer()
	_suite.tween_method(regler.bind(&"pousse"), 0.0, 1.0, duree)
	_suite.parallel().tween_method(regler.bind(&"eclat"), 0.35, 0.0, duree + 0.25)


## Rentre sous terre, puis disparaît.
func fondre(duree: float) -> void:
	_recommencer()
	_suite.tween_method(regler.bind(&"pousse"), 1.0, 0.0, duree).set_ease(Tween.EASE_IN)
	_suite.tween_callback(queue_free)


func regler(valeur: float, nom: StringName) -> void:
	set_instance_shader_parameter(nom, valeur)


func _recommencer() -> void:
	if _suite != null:
		_suite.kill()
	_suite = create_tween()


## La forme demandée, fabriquée la première fois qu'on en a besoin.
static func forme(nom: StringName, numero: int = 0) -> ArrayMesh:
	var cle: String = "%s_%d" % [nom, numero]
	if not _formes.has(cle):
		_formes[cle] = _fabriquer(nom, numero)
	return _formes[cle]


static func _fabriquer(nom: StringName, numero: int) -> ArrayMesh:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = hash("%s %d" % [nom, numero])
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_custom_format(0, SurfaceTool.CUSTOM_RGB_FLOAT)
	match nom:
		PIED:
			_faire_un_pied(outil, hasard)
		BOUQUET:
			_faire_un_bouquet(outil, hasard, Vector3.ZERO, Vector3(0.15, 1.0, 0.1), 1.0, 0.0)
		MUR:
			_faire_le_mur(outil, hasard)
		COURONNE:
			_faire_la_couronne(outil, hasard)
		LANCE:
			_faire_la_lance(outil, hasard)
	outil.generate_tangents()
	return outil.commit()


# Des cristaux penchés vers le dehors, autour des jambes.
static func _faire_un_pied(outil: SurfaceTool, hasard: RandomNumberGenerator) -> void:
	for i: int in 13:
		var angle: float = TAU * i / 13.0 + hasard.randf_range(-0.2, 0.2)
		var dehors := Vector3(cos(angle), 0.0, sin(angle))
		var grand: bool = i % 3 == 0
		_cristal(outil, hasard, dehors * hasard.randf_range(0.24, 0.46),
				Vector3.UP + dehors * hasard.randf_range(0.1, 0.75),
				hasard.randf_range(0.75, 1.15) if grand else hasard.randf_range(0.28, 0.6),
				hasard.randf_range(0.09, 0.14) if grand else hasard.randf_range(0.05, 0.09),
				hasard.randf_range(0.0, 0.8))


# Un gros cristal, et des petits qui poussent à son pied.
static func _faire_un_bouquet(outil: SurfaceTool, hasard: RandomNumberGenerator, pied: Vector3,
		sens: Vector3, longueur: float, retard: float) -> void:
	_cristal(outil, hasard, pied, sens, longueur, longueur * hasard.randf_range(0.12, 0.17), retard)
	var petits: int = hasard.randi_range(3, 5)
	for i: int in petits:
		var angle: float = TAU * i / petits + hasard.randf_range(-0.4, 0.4)
		var dehors := Vector3(cos(angle), 0.0, sin(angle))
		var taille: float = longueur * hasard.randf_range(0.28, 0.62)
		_cristal(outil, hasard, pied + dehors * longueur * hasard.randf_range(0.12, 0.24),
				sens.normalized() + dehors * hasard.randf_range(0.25, 0.7), taille,
				taille * hasard.randf_range(0.13, 0.2), minf(1.0, retard + hasard.randf_range(0.02, 0.12)))


static func _faire_le_mur(outil: SurfaceTool, hasard: RandomNumberGenerator) -> void:
	var nombre: int = 13
	for i: int in nombre:
		var x: float = lerpf(-0.5, 0.5, (i + 0.5) / nombre) * LARGEUR_DU_MUR
		var loin: float = absf(x) / (LARGEUR_DU_MUR * 0.5)
		# Haut au milieu, il s'écarte en éventail vers les bouts.
		_cristal(outil, hasard, Vector3(x, 0.0, hasard.randf_range(-0.1, 0.1)),
				Vector3(signf(x) * loin * 0.28 + hasard.randf_range(-0.06, 0.06), 1.0, hasard.randf_range(-0.08, 0.08)),
				lerpf(3.0, 1.9, loin * loin) * hasard.randf_range(0.82, 1.1), hasard.randf_range(0.27, 0.36), loin * 0.7)
	# Les petits, devant et derrière.
	for i: int in 26:
		var x: float = hasard.randf_range(-0.5, 0.5) * LARGEUR_DU_MUR * 1.05
		var cote: float = -1.0 if i % 2 == 0 else 1.0
		_cristal(outil, hasard, Vector3(x, 0.0, cote * hasard.randf_range(0.3, 0.55)),
				Vector3(hasard.randf_range(-0.3, 0.3), 1.0, cote * hasard.randf_range(0.25, 0.8)),
				hasard.randf_range(0.35, 1.15), hasard.randf_range(0.07, 0.16),
				minf(1.0, absf(x) / LARGEUR_DU_MUR + 0.35))


# Des bouquets de plus en plus grands en s'éloignant, couchés vers le dehors :
# on voit d'où est parti le froid.
static func _faire_la_couronne(outil: SurfaceTool, hasard: RandomNumberGenerator) -> void:
	for cercle: Array in [[0.33, 7, 0.55], [0.56, 9, 1.05], [0.82, 12, 1.75]]:
		var nombre: int = cercle[1]
		var decale: float = hasard.randf() * TAU
		for i: int in nombre:
			var angle: float = decale + TAU * i / nombre + hasard.randf_range(-0.16, 0.16)
			var dehors := Vector3(cos(angle), 0.0, sin(angle))
			var part: float = cercle[0] + hasard.randf_range(-0.07, 0.07)
			_faire_un_bouquet(outil, hasard, dehors * part * RAYON_DE_LA_COURONNE,
					Vector3.UP + dehors * hasard.randf_range(0.35, 0.8),
					cercle[2] * hasard.randf_range(0.7, 1.25), part * 0.9)


# Une longue pointe, et des arêtes plus courtes qui la suivent.
static func _faire_la_lance(outil: SurfaceTool, hasard: RandomNumberGenerator) -> void:
	var arriere := Vector3.BACK * LONGUEUR_DE_LA_LANCE * 0.5
	_cristal(outil, hasard, arriere, Vector3.FORWARD, LONGUEUR_DE_LA_LANCE, 0.10, 0.0, 0.45, 0.0, 0.12)
	for i: int in 9:
		var angle: float = TAU * i / 9.0 * 2.0 + hasard.randf_range(-0.3, 0.3)
		var dehors := Vector3(cos(angle), sin(angle), 0.0)
		_cristal(outil, hasard, arriere + Vector3.FORWARD * hasard.randf_range(0.0, 1.0) + dehors * 0.05,
				Vector3.FORWARD + dehors * hasard.randf_range(0.14, 0.34),
				hasard.randf_range(0.45, 0.95), hasard.randf_range(0.03, 0.055), hasard.randf_range(0.2, 0.9), 0.5, 0.0, 0.3)


# Un cristal. `epaule` : à quelle part de sa longueur la pointe commence.
static func _cristal(outil: SurfaceTool, hasard: RandomNumberGenerator, pied: Vector3, sens: Vector3,
		longueur: float, epaisseur: float, retard: float, epaule: float = 0.68,
		sous_terre: float = SOUS_TERRE, pied_large: float = 0.85) -> void:
	var axe: Vector3 = sens.normalized()
	var cote: Vector3 = axe.cross(Vector3.RIGHT if absf(axe.x) < 0.8 else Vector3.UP).normalized()
	var autre: Vector3 = axe.cross(cote)
	var bas: Array[Vector3] = []
	var haut: Array[Vector3] = []
	var hauteurs: Array[float] = []
	var tour: float = hasard.randf() * TAU
	for i: int in 6:
		var angle: float = tour + TAU * i / 6.0 + hasard.randf_range(-0.22, 0.22)
		var dehors: Vector3 = (cote * cos(angle) + autre * sin(angle)) * epaisseur * hasard.randf_range(0.78, 1.2)
		var h: float = longueur * clampf(epaule + hasard.randf_range(-0.16, 0.13), 0.2, 0.93)
		bas.append(pied - axe * sous_terre + dehors * pied_large)
		haut.append(pied + axe * h + dehors)
		hauteurs.append(h)
	var pointe: Vector3 = pied + axe * longueur \
			+ (cote * hasard.randf_range(-0.5, 0.5) + autre * hasard.randf_range(-0.5, 0.5)) * epaisseur
	outil.set_color(Color(hasard.randf(), 0.0, 0.0))
	outil.set_custom(0, Color(pied.x, pied.y, pied.z))
	for i: int in 6:
		var j: int = (i + 1) % 6
		var largeur: float = bas[i].distance_to(bas[j])
		var u: float = i * 0.37
		_face(outil, [bas[i], haut[i], haut[j]], retard, [0.0, hauteurs[i] / longueur, hauteurs[j] / longueur],
				[Vector2(u, 0.0), Vector2(u, hauteurs[i]), Vector2(u + largeur, hauteurs[j])])
		_face(outil, [bas[i], haut[j], bas[j]], retard, [0.0, hauteurs[j] / longueur, 0.0],
				[Vector2(u, 0.0), Vector2(u + largeur, hauteurs[j]), Vector2(u + largeur, 0.0)])
		_face(outil, [haut[i], pointe, haut[j]], retard, [hauteurs[i] / longueur, 1.0, hauteurs[j] / longueur],
				[Vector2(u, hauteurs[i]), Vector2(u + largeur * 0.5, longueur), Vector2(u + largeur, hauteurs[j])])


static func _face(outil: SurfaceTool, points: Array[Vector3], retard: float, hauteurs: Array[float],
		uvs: Array[Vector2]) -> void:
	var normale: Vector3 = (points[2] - points[0]).cross(points[1] - points[0]).normalized()
	for i: int in 3:
		outil.set_normal(normale)
		outil.set_uv(uvs[i])
		outil.set_uv2(Vector2(hauteurs[i], retard))
		outil.add_vertex(points[i])

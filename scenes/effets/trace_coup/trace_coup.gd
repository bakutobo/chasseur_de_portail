extends MeshInstance3D
class_name TraceCoup
## TraceCoup : la traînée lumineuse d'un coup, qui s'efface en un clin d'œil.
##
## Elle dessine exactement la zone que le coup touche (voir `ZonesTouche`) :
## ce qu'on voit briller, c'est ce qui prend des dégâts. Pratique pour régler
## une arme : si la traînée passe sur le mannequin, il est touché.
##
## Celui qui la crée la pose au bon endroit, tournée dans le sens du coup
## (l'avant est -Z), puis appelle `montrer_cone` ou `montrer_ligne`.
## Elle se supprime toute seule. Comme les zones rouges au sol, elle est sur le
## calque des signes, absent du ralenti de la chute (voir `ChuteAuRalenti`).

## Durée de vie, en secondes.
const DUREE: float = 0.2
const HAUTEUR: float = 1.0
## Nombre de segments de l'arc : plus il y en a, plus l'arc est rond.
const SEGMENTS: int = 32
## La traînée grossit un peu en s'effaçant.
const GROSSISSEMENT: float = 1.15
const OPACITE_DEPART: float = 0.6
## Où commence la partie visible d'un cône (0.35 = à 35 % du rayon).
const DEBUT_CONE: float = 0.35

var _matiere: StandardMaterial3D = null


## Dessine une part de tarte de `rayon` unités. `ouverture` a le même sens
## que dans `ZonesTouche.cone` (1 = étroit, 0 = demi-cercle, -1 = cercle).
## `debut` : où commence la partie visible (0.8 = un anneau fin).
func montrer_cone(rayon: float, ouverture: float, couleur: Color, debut: float = DEBUT_CONE) -> void:
	_afficher(creer_arc(rayon, ouverture, debut), couleur)


## Dessine un couloir de `longueur` unités vers l'avant.
func montrer_ligne(longueur: float, demi_largeur: float, couleur: Color) -> void:
	var outil: SurfaceTool = SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	outil.set_color(Color(1, 1, 1, 0))
	outil.add_vertex(Vector3(-demi_largeur, 0.0, 0.0))
	outil.add_vertex(Vector3(demi_largeur, 0.0, 0.0))
	outil.set_color(Color(1, 1, 1, 1))
	outil.add_vertex(Vector3(-demi_largeur, 0.0, -longueur))
	outil.add_vertex(Vector3(demi_largeur, 0.0, -longueur))
	_afficher(outil.commit(), couleur)


func _afficher(maillage: ArrayMesh, couleur: Color) -> void:
	mesh = maillage
	position.y += HAUTEUR
	_matiere = creer_matiere(couleur)
	material_override = _matiere
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# Un « tween » fait glisser une valeur vers une autre en un temps donné.
	var animation: Tween = create_tween().set_parallel()
	animation.tween_property(_matiere, "albedo_color:a", 0.0, DUREE)
	animation.tween_property(self, "scale", Vector3.ONE * GROSSISSEMENT, DUREE)
	animation.chain().tween_callback(queue_free)


## Fabrique le maillage d'un arc à plat (aussi utilisé par l'onde de lame).
static func creer_arc(rayon: float, ouverture: float, debut: float) -> ArrayMesh:
	var demi_angle: float = acos(clampf(ouverture, -1.0, 1.0))
	var outil: SurfaceTool = SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i: int in SEGMENTS + 1:
		var angle: float = lerpf(-demi_angle, demi_angle, float(i) / SEGMENTS)
		var rayon_du_point: Vector3 = Vector3(sin(angle), 0.0, -cos(angle))
		# Transparent au centre, lumineux au bord.
		outil.set_color(Color(1, 1, 1, 0))
		outil.add_vertex(rayon_du_point * rayon * debut)
		outil.set_color(Color(1, 1, 1, 1))
		outil.add_vertex(rayon_du_point * rayon)
	return outil.commit()


## Fabrique la matière lumineuse d'une traînée.
static func creer_matiere(couleur: Color) -> StandardMaterial3D:
	var matiere: StandardMaterial3D = StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED  # Pas d'ombre : ça brille.
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD           # Les couleurs s'ajoutent : effet lumière.
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED             # Visible du dessus et du dessous.
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_color = Color(couleur, OPACITE_DEPART)
	return matiere

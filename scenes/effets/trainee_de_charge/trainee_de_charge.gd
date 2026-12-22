extends MeshInstance3D
class_name TraineeDeCharge
## TraineeDeCharge : le trait de lumière laissé par la charge du boss.
##
## Il bondit si vite que l'œil le perd. Ce ruban, tendu de l'endroit d'où il est
## parti jusqu'à lui, montre par où il est passé ; il s'efface en un instant.
## Deux rubans croisés : on le voit aussi bien de côté que d'en haut.

const LARGEUR: float = 0.9
const DUREE_DISPARITION: float = 0.35
## Le bout se referme en pointe sur cette longueur (en mètres).
const POINTE: float = 1.6

var _depart: Vector3 = Vector3.ZERO
var _matiere: StandardMaterial3D = null


## Commence une traînée en `depart` (dans le monde). `couleur` : sa lueur.
static func lancer(parent: Node, depart: Vector3, couleur: Color) -> TraineeDeCharge:
	var trainee := TraineeDeCharge.new()
	trainee._depart = depart
	trainee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	trainee.mesh = ImmediateMesh.new()
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_color = couleur
	trainee._matiere = matiere
	parent.add_child(trainee)
	trainee.global_transform = Transform3D.IDENTITY
	return trainee


## Tend le ruban jusqu'en `arrivee` : fin et transparent au départ, large et
## vif près du boss.
func suivre(arrivee: Vector3) -> void:
	var ruban: ImmediateMesh = mesh
	ruban.clear_surfaces()
	var sens: Vector3 = arrivee - _depart
	if sens.length() < 0.1:
		return
	var ventre: Vector3 = arrivee - sens.normalized() * minf(POINTE, sens.length() * 0.5)
	var cote: Vector3 = sens.cross(Vector3.UP).normalized() * LARGEUR * 0.5
	ruban.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _matiere)
	for travers: Vector3 in [cote, Vector3.UP * LARGEUR * 0.5]:
		for bord: Vector3 in [travers, -travers]:
			# Le milieu est vif, les bords s'éteignent.
			_sommet(ruban, _depart, 0.0)
			_sommet(ruban, ventre, 0.9)
			_sommet(ruban, ventre + bord, 0.0)
			_sommet(ruban, ventre, 0.9)
			_sommet(ruban, ventre + bord, 0.0)
			_sommet(ruban, arrivee, 0.0)
	ruban.surface_end()


## Il est arrivé : la traînée s'efface.
func finir() -> void:
	var efface: Tween = create_tween()
	efface.tween_property(_matiere, "albedo_color:a", 0.0, DUREE_DISPARITION)
	efface.tween_callback(queue_free)


func _sommet(ruban: ImmediateMesh, point: Vector3, force: float) -> void:
	ruban.surface_set_color(Color(1.0, 1.0, 1.0, force))
	ruban.surface_add_vertex(point)

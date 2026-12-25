extends MultiMeshInstance3D
class_name FiletDeSeve
## FiletDeSeve : la force volée à un ennemi. Un chapelet de gouttes rouges
## sort de lui, monte en courbe et vient se perdre dans la poitrine du héros.
##
##     FiletDeSeve.couler(parent, depart, heros)

const NOMBRE: int = 38
const DUREE: float = 0.75
## La part du trajet qu'occupe le chapelet.
const ETALEMENT: float = 0.45
## Posée par-dessus l'image, pas ajoutée : elle se voit aussi en plein jour.
const COULEUR: Color = Color(0.8, 0.02, 0.03)
const TAILLE: float = 0.15
const HAUTEUR_DE_LA_POITRINE: float = 1.2

var _vers: Node3D = null
var _depart: Vector3 = Vector3.ZERO
var _arrivee: Vector3 = Vector3.ZERO
var _detour: Vector3 = Vector3.ZERO
var _duree: float = DUREE
var _temps: float = 0.0

static var _goutte: QuadMesh = null


static func couler(parent: Node, depart: Vector3, vers: Node3D, duree: float = DUREE) -> FiletDeSeve:
	var filet := FiletDeSeve.new()
	filet._vers = vers
	filet._depart = depart
	filet._arrivee = depart
	filet._duree = duree
	filet._detour = Vector3(randf_range(-1.0, 1.0), randf_range(0.7, 1.5), randf_range(-1.0, 1.0))
	filet.multimesh = MultiMesh.new()
	filet.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	filet.multimesh.mesh = _forme()
	filet.multimesh.instance_count = NOMBRE
	filet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	filet.custom_aabb = AABB(Vector3.ONE * -16.0, Vector3.ONE * 32.0)
	parent.add_child(filet)
	filet.global_position = depart
	filet._placer()
	return filet


func _process(delta: float) -> void:
	_temps += delta
	if _temps >= _duree:
		queue_free()
		return
	_placer()


func _placer() -> void:
	if is_instance_valid(_vers):
		_arrivee = _vers.global_position + Vector3.UP * HAUTEUR_DE_LA_POITRINE
	var tete: float = _temps / _duree * (1.0 + ETALEMENT)
	var milieu: Vector3 = (_depart + _arrivee) * 0.5 + _detour
	for i: int in NOMBRE:
		var rang: float = float(i) / NOMBRE
		var t: float = tete - rang * ETALEMENT
		var taille: float = 0.0
		if t > 0.0 and t < 1.0:
			taille = TAILLE * (1.0 - rang * 0.8) * minf(1.0, minf(t, 1.0 - t) * 6.0 + 0.25)
		t = clampf(t, 0.0, 1.0)
		t = t * t * (1.6 - 0.6 * t)       # Elle part doucement, puis file.
		var ici: Vector3 = _depart.lerp(milieu, t).lerp(milieu.lerp(_arrivee, t), t)
		ici += Vector3(sin(i * 2.4 + _temps * 9.0), cos(i * 1.7 + _temps * 7.0), sin(i * 3.1)) * 0.05 * sin(t * PI)
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * maxf(taille, 0.0001)), ici - _depart))


static func _forme() -> QuadMesh:
	if _goutte == null:
		var matiere := StandardMaterial3D.new()
		matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		matiere.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		matiere.billboard_keep_scale = true
		matiere.albedo_texture = Flamme._texture_de_tache()
		matiere.albedo_color = COULEUR
		_goutte = QuadMesh.new()
		_goutte.material = matiere
	return _goutte

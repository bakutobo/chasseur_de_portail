extends MeshInstance3D
class_name BoisVivant
## BoisVivant : une forme de bois (racines, branches, arbre) qui pousse sous les
## yeux du joueur, reste, puis sèche et tombe en miettes.
##
##     var bois := BoisVivant.planter(parent, position, BoisVivant.PIEUX)
##     bois.jaillir(0.2)
##     bois.boire(true)      # la sève volée bat dans l'écorce
##     bois.secher(0.8)      # et il disparaît
##
## Les formes viennent de `assets/modeles/effets/ronce_vivante.glb`, fabriqué par
## `sources/ronce_vivante.py`. La pousse est faite par `bois_vivant.gdshader`.

const MODELE: PackedScene = preload("res://assets/modeles/effets/ronce_vivante.glb")
const BRANCHE: StringName = &"Branche"       # Le long de -Z, de 0 à LONGUEUR_DE_LA_BRANCHE.
const ETREINTE: StringName = &"Etreinte"     # Autour d'un corps d'1,80 m.
const PIEUX: StringName = &"Pieux"           # 3 m de haut, pour embrocher.
const ARBRE: StringName = &"Arbre"           # 11 m de haut.
const COURONNE: StringName = &"Couronne"     # Des cercles de racines, 8 m de rayon.
const LONGUEUR_DE_LA_BRANCHE: float = 12.0
const RAYON_DE_LA_COURONNE: float = 8.0
## Ces formes existent en deux versions.
const A_DEUX_VERSIONS: Array[StringName] = [ETREINTE, PIEUX, ARBRE]
const DUREE_POUR_BOIRE: float = 0.25

static var _formes: Dictionary = {}

## Jusqu'où il a poussé (0 : rien, 1 : tout).
var pousse: float = 0.0

var _croissance: Tween = null
var _est_en_train_de_secher: bool = false


static func preparer() -> void:
	if not _formes.is_empty():
		return
	var modele: Node = MODELE.instantiate()
	for piece: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		_formes[StringName(piece.name)] = piece.mesh
		for numero: int in piece.mesh.get_surface_count():
			var sorte: String = piece.mesh.surface_get_material(numero).resource_name
			piece.mesh.surface_set_material(numero, RonceVivante.matiere(sorte))
	modele.free()


static func forme(nom: StringName, numero: int = 0) -> Mesh:
	preparer()
	return _formes[StringName("%s_%d" % [nom, absi(numero) % 2]) if A_DEUX_VERSIONS.has(nom) else nom]


static func planter(parent: Node, ou: Vector3, nom: StringName, numero: int = 0) -> BoisVivant:
	var bois := BoisVivant.new()
	bois.mesh = forme(nom, numero)
	parent.add_child(bois)
	bois.global_position = ou
	bois.regler(0.0, &"pousse")
	# Il se tord un peu au-delà de sa boîte pendant qu'il pousse.
	bois.extra_cull_margin = 1.0
	return bois


## Pousse jusqu'à `but` (1 = en entier) en `duree` secondes.
func jaillir(duree: float, but: float = 1.0) -> Tween:
	_pousser(duree, but).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	return _croissance


func s_arreter() -> void:
	if _croissance != null:
		_croissance.kill()


## La sève volée remplit l'écorce, ou s'en va.
func boire(a_soif: bool, force: float = 1.0) -> void:
	var de: float = 0.0 if a_soif else force
	create_tween().tween_method(regler.bind(&"seve"), de, force - de, DUREE_POUR_BOIRE)


## Il pâlit, craque et tombe en miettes, puis disparaît.
func secher(duree: float) -> void:
	if _est_en_train_de_secher:
		return
	_est_en_train_de_secher = true
	s_arreter()
	var fin: Tween = create_tween()
	fin.tween_method(regler.bind(&"fletri"), 0.0, 1.0, duree)
	fin.tween_callback(queue_free)


func regler(valeur: float, nom: StringName) -> void:
	if nom == &"pousse":
		pousse = valeur
	set_instance_shader_parameter(nom, valeur)


func _pousser(duree: float, but: float) -> MethodTweener:
	s_arreter()
	_croissance = create_tween()
	return _croissance.tween_method(regler.bind(&"pousse"), pousse, but, duree)

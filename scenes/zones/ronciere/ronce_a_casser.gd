extends StaticBody3D
class_name RonceACasser
## RonceACasser : un mur de ronces qui ferme un passage de la Roncière.
##
## L'épée du héros n'y peut rien. Seul un coup très lourd l'arrache : il faut
## attirer un monstre lourd tout contre, attendre qu'il frappe, et s'écarter.
##
## Une bête lourde annonce son coup à tout le groupe `GROUPE` :
##     get_tree().call_group(RonceACasser.GROUPE, &"recevoir_un_coup_lourd", point, rayon)
## Le mur cède si le cercle du coup le touche. `casse` prévient la zone.

signal casse

const GROUPE: StringName = &"ronces_a_casser"
const MODELE: PackedScene = preload("res://assets/modeles/decor/ronciere/mur_de_ronces.glb")
const LARGEUR_DU_MODELE: float = 6.8
const EPAISSEUR: float = 1.6
## Les ronces brisées tombent et s'effacent en tant de secondes.
const DUREE_DE_LA_CHUTE: float = 1.1
## Un coup donné un étage plus bas ou plus haut ne compte pas.
const ECART_DE_HAUTEUR: float = 3.0
const SECOUSSE: float = 0.7

var est_cassee: bool = false
var _taille: Vector3 = Vector3.ONE


## Pose un mur de ronces au sol, en travers du passage. `sens` : la direction
## du chemin qu'il ferme.
static func poser(parent: Node3D, pied: Vector3, sens: Vector3, largeur: float, hauteur: float) -> RonceACasser:
	var ronce := RonceACasser.new()
	ronce._taille = Vector3(largeur, hauteur, EPAISSEUR)
	ronce.position = pied
	ronce.rotation.y = atan2(-sens.x, -sens.z)
	parent.add_child(ronce)
	return ronce


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	add_to_group(GROUPE)
	var forme := BoxShape3D.new()
	forme.size = _taille
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position.y = _taille.y / 2.0
	add_child(collision)
	_dessiner()


# Les dix morceaux du modèle, fabriqué pour `LARGEUR_DU_MODELE` mètres.
func _dessiner() -> void:
	var modele: Node3D = MODELE.instantiate()
	modele.name = "Ronces"
	modele.scale.x = _taille.x / LARGEUR_DU_MODELE
	add_child(modele)
	MatieresRonciere.habiller(modele)


## Une bête lourde vient de frapper le sol en `point`, sur `rayon` mètres.
func recevoir_un_coup_lourd(point: Vector3, rayon: float) -> void:
	if est_cassee or absf(point.y - global_position.y) > ECART_DE_HAUTEUR:
		return
	var ici: Vector3 = to_local(point)
	var hors_du_mur := Vector2(maxf(absf(ici.x) - _taille.x / 2.0, 0.0), maxf(absf(ici.z) - EPAISSEUR / 2.0, 0.0))
	if hors_du_mur.length() <= rayon:
		casser()


## Arrache le mur : le passage est libre tout de suite, les tiges tombent.
func casser() -> void:
	if est_cassee:
		return
	est_cassee = true
	remove_from_group(GROUPE)
	collision_layer = 0
	Rythme.secouer(SECOUSSE)
	Sons.jouer("herse", global_position)
	Apparitions._poussiere(get_parent(), global_position + Vector3.UP * _taille.y / 2.0, _taille.x / 2.0, 60)
	var chute: Tween = create_tween().set_parallel()
	for tige: Node3D in find_children("Tige*", "MeshInstance3D", true, false):
		# Les morceaux portent leur numéro : chacun penche et tombe à son moment.
		var numero: int = String(tige.name).get_slice("_", 1).to_int()
		var retard: float = 0.04 * (numero % 5)
		chute.tween_property(tige, "position:y", -_taille.y - 1.0, DUREE_DE_LA_CHUTE).set_delay(retard).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		chute.tween_property(tige, "rotation:x", 0.25 if numero % 2 == 0 else -0.25, DUREE_DE_LA_CHUTE).set_delay(retard)
	chute.chain().tween_callback(queue_free)
	casse.emit()

extends Node3D
class_name Ciblage
## Ciblage : le héros verrouille un ennemi (il le « cible »).
##
## Une touche (`cibler`) choisit l'ennemi le plus près du milieu de l'écran.
## Tant qu'il est ciblé :
##   - une petite marque flotte au-dessus de sa tête ;
##   - la caméra le garde à l'écran (c'est `heros.gd` qui s'en occupe) ;
##   - les coups du héros partent vers lui (voir `combat_heros.gd`).
## La même touche lâche la cible. `cible_suivante` passe à l'ennemi d'à côté.
## Si la cible meurt, on passe tout seul à l'ennemi le plus proche.
##
## Ce script ne fait que CHOISIR la cible et la montrer. Pour savoir qui est
## ciblé : `cible` (vaut `null` quand personne ne l'est).

## Annoncé quand la cible change (plus tard : un son, l'interface).
signal cible_changee(cible: Ennemi)

## On ne peut pas cibler plus loin que ça (en mètres).
const DISTANCE_MAX: float = 20.0
## La cible est lâchée si elle s'éloigne au-delà de ça.
const DISTANCE_D_ABANDON: float = 26.0
## Un ennemi tout près compte même s'il n'est pas au milieu de l'écran :
## chaque mètre de distance « coûte » autant que ce nombre de degrés d'écart.
const DEGRES_PAR_METRE: float = 2.5
## Quand la cible meurt, on en reprend une autre seulement si elle est près.
const DISTANCE_DE_RELAIS: float = 12.0
## La marque : sa taille, sa hauteur au-dessus de la tête, sa vitesse.
const TAILLE_DE_LA_MARQUE: float = 0.11
const HAUTEUR_DE_LA_MARQUE: float = 0.4
const TOURS_PAR_SECONDE: float = 0.5
## La taille d'un ennemi quand on ne trouve pas sa forme de collision.
const TAILLE_PAR_DEFAUT: float = 1.8

## L'ennemi ciblé, ou `null`.
var cible: Ennemi = null

var _marque: MeshInstance3D = null
var _hauteur_de_la_cible: float = TAILLE_PAR_DEFAUT

@onready var _heros: Node3D = get_parent() as Node3D


func _ready() -> void:
	_fabriquer_la_marque()
	Evenements.zone_changee.connect(_on_zone_changee)


func _input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("cibler") and not evenement.is_echo():
		if cible != null:
			_changer_de_cible(null)
		else:
			_changer_de_cible(_meilleure_cible(null))
	elif evenement.is_action_pressed("cible_suivante") and cible != null:
		var autre: Ennemi = _meilleure_cible(cible)
		if autre != null:
			_changer_de_cible(autre)


func _physics_process(_delta: float) -> void:
	if cible == null:
		return
	# La cible a disparu, est morte, ou est trop loin : on la lâche.
	if not is_instance_valid(cible) or cible.est_mort:
		_changer_de_cible(_plus_proche(DISTANCE_DE_RELAIS))
	elif cible.global_position.distance_to(_heros.global_position) > DISTANCE_D_ABANDON:
		_changer_de_cible(null)


func _process(_delta: float) -> void:
	if cible == null or not is_instance_valid(cible):
		return
	_marque.global_position = cible.global_position \
			+ Vector3.UP * (_hauteur_de_la_cible + HAUTEUR_DE_LA_MARQUE)
	_marque.rotation.y = Time.get_ticks_msec() / 1000.0 * TAU * TOURS_PAR_SECONDE


## Le point que la caméra et les coups visent : le milieu du corps de la cible.
func point_vise() -> Vector3:
	return cible.global_position + Vector3.UP * _hauteur_de_la_cible * 0.5


# --- Choisir ---------------------------------------------------------------

# L'ennemi le plus près du milieu de l'écran. `sauf` : celui qu'on ne veut pas
# (pour passer au suivant).
func _meilleure_cible(sauf: Ennemi) -> Ennemi:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return null
	var avant: Vector3 = -camera.global_basis.z
	var meilleure: Ennemi = null
	var meilleure_note: float = INF
	for ennemi: Ennemi in _ennemis_vivants(DISTANCE_MAX):
		if ennemi == sauf:
			continue
		var vers_lui: Vector3 = ennemi.global_position - camera.global_position
		# La note : l'écart avec le milieu de l'écran, plus un peu la distance.
		var note: float = rad_to_deg(avant.angle_to(vers_lui)) \
				+ ennemi.global_position.distance_to(_heros.global_position) * DEGRES_PAR_METRE
		if note < meilleure_note:
			meilleure_note = note
			meilleure = ennemi
	return meilleure


func _plus_proche(distance_max: float) -> Ennemi:
	var meilleur: Ennemi = null
	var meilleure_distance: float = INF
	for ennemi: Ennemi in _ennemis_vivants(distance_max):
		var distance: float = ennemi.global_position.distance_to(_heros.global_position)
		if distance < meilleure_distance:
			meilleure_distance = distance
			meilleur = ennemi
	return meilleur


func _ennemis_vivants(distance_max: float) -> Array[Ennemi]:
	var liste: Array[Ennemi] = []
	for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var ennemi: Ennemi = noeud as Ennemi
		if ennemi == null or ennemi.est_mort or ennemi.is_queued_for_deletion():
			continue
		if ennemi.global_position.distance_to(_heros.global_position) <= distance_max:
			liste.append(ennemi)
	return liste


func _changer_de_cible(nouvelle: Ennemi) -> void:
	if nouvelle != null:
		Sons.jouer("cibler")
	elif cible != null:
		Sons.jouer("lacher_cible")
	cible = nouvelle
	_marque.visible = cible != null
	if cible != null:
		_hauteur_de_la_cible = _mesurer(cible)
	cible_changee.emit(cible)


# La hauteur d'un ennemi, lue sur sa forme de collision.
func _mesurer(ennemi: Ennemi) -> float:
	for enfant: Node in ennemi.get_children():
		var collision: CollisionShape3D = enfant as CollisionShape3D
		if collision == null:
			continue
		var forme: Shape3D = collision.shape
		if forme is CapsuleShape3D:
			return collision.position.y + (forme as CapsuleShape3D).height * 0.5
		if forme is CylinderShape3D:
			return collision.position.y + (forme as CylinderShape3D).height * 0.5
		if forme is BoxShape3D:
			return collision.position.y + (forme as BoxShape3D).size.y * 0.5
	return TAILLE_PAR_DEFAUT


# --- La marque -------------------------------------------------------------

# Un petit losange clair qui tourne au-dessus de la cible. Il se dessine
# par-dessus tout, pour qu'on le voie même derrière un pilier.
func _fabriquer_la_marque() -> void:
	var losange := SphereMesh.new()
	losange.radius = TAILLE_DE_LA_MARQUE
	losange.height = TAILLE_DE_LA_MARQUE * 3.0
	losange.radial_segments = 4
	losange.rings = 1
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = Color(1.0, 0.93, 0.75)
	matiere.no_depth_test = true
	losange.material = matiere
	_marque = MeshInstance3D.new()
	_marque.mesh = losange
	_marque.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_marque.top_level = true
	_marque.visible = false
	add_child(_marque)


func _on_zone_changee(_zone: Node3D) -> void:
	_changer_de_cible(null)

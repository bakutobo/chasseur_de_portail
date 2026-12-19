class_name Heros
extends CharacterBody3D
## Heros : le chasseur que le joueur dirige.
##
## Cette étape donne seulement le déplacement : marcher, sprinter, sauter,
## esquiver et tourner la caméra (souris ou manette). Les coups, la vie et
## les armes arriveront dans les étapes suivantes.
##
## Les chiffres viennent du cahier des charges de la V33 : marche 7, sprint 12,
## esquive de 0,28 s avec 0,33 s d'intouchable et 0,75 s de recharge.
##
## Le héros ne tourne jamais lui-même : seul le nœud Modele pivote vers
## la direction du mouvement. Comme ça, la caméra et le corps (collision)
## restent stables. Pour savoir où le héros regarde : `direction_regard()`.

## Annoncé quand l'esquive commence (plus tard : sons, effets).
signal esquive_commencee

## Vitesses en unités par seconde (1 unité = 1 mètre).
const VITESSE_MARCHE: float = 7.0
const VITESSE_SPRINT: float = 12.0
const VITESSE_ESQUIVE: float = 15.0

## Vitesse de changement de vitesse (plus grand = démarre et freine plus sec).
const ACCELERATION_SOL: float = 60.0
const ACCELERATION_AIR: float = 20.0

## Saut : vitesse de départ vers le haut et gravité (saut d'environ 1,4 m).
const VITESSE_SAUT: float = 9.0
const GRAVITE: float = 28.0
## Petite tolérance : on peut sauter un instant après avoir quitté le bord,
## et on peut appuyer un instant avant de toucher le sol.
const DELAI_BORD: float = 0.1
const DELAI_ANTICIPATION: float = 0.12

## Esquive (en secondes).
const DUREE_ESQUIVE: float = 0.28
const DUREE_INTOUCHABLE: float = 0.33
const RECHARGE_ESQUIVE: float = 0.75
## Sur le clavier, Maj sert aux deux : un appui court esquive, un appui
## maintenu plus longtemps que ça fait sprinter.
const DELAI_SPRINT: float = 0.18

## Caméra.
const SENSIBILITE_SOURIS: float = 0.0025
const VITESSE_CAMERA_MANETTE: float = 3.0
const ANGLE_CAMERA_MIN: float = deg_to_rad(-75.0)
const ANGLE_CAMERA_MAX: float = deg_to_rad(30.0)
const ANGLE_CAMERA_DEPART: float = deg_to_rad(-15.0)

## Le modèle tourne vers sa direction, et se penche un peu en courant.
const VITESSE_ROTATION_MODELE: float = 14.0
const PENCHE_SPRINT: float = deg_to_rad(8.0)
const PENCHE_ESQUIVE: float = deg_to_rad(28.0)
const VITESSE_PENCHE: float = 12.0

## Multiplie la marche et le sprint (statistique Vitesse, monture : plus tard).
@export var multiplicateur_vitesse: float = 1.0
## Distance entre la caméra et le héros.
@export var distance_camera: float = 5.0:
	set(valeur):
		distance_camera = valeur
		if is_node_ready():
			_bras_camera.spring_length = valeur

## Vrai pendant l'esquive : rien ne peut blesser le héros (étape du combat).
var est_intouchable: bool = false
## Vrai pendant que le héros esquive (déplacement imposé).
var est_en_esquive: bool = false
## Vrai quand le héros court.
var est_en_sprint: bool = false

var _angle_horizontal: float = 0.0
var _angle_vertical: float = ANGLE_CAMERA_DEPART
var _direction_esquive: Vector3 = Vector3.ZERO
var _temps_esquive: float = 0.0
var _temps_intouchable: float = 0.0
var _temps_recharge: float = 0.0
var _temps_depuis_sol: float = 0.0
var _temps_depuis_demande_saut: float = 999.0
var _esquive_demandee: bool = false
var _est_appui_clavier_court: bool = false
var _duree_appui_clavier: float = 0.0
var _angle_modele: float = 0.0

@onready var _modele: Node3D = $Modele
@onready var _visuel: Node3D = $Modele/Visuel
@onready var _pivot_camera: Node3D = $PivotCamera
@onready var _bras_camera: SpringArm3D = $PivotCamera/BrasCamera


func _ready() -> void:
	_bras_camera.spring_length = distance_camera
	# La caméra ne doit pas rester coincée dans le corps du héros.
	_bras_camera.add_excluded_object(get_rid())
	Evenements.zone_changee.connect(_on_zone_changee)
	_reprendre_orientation()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_tourner_camera(-evenement.relative.x * SENSIBILITE_SOURIS, -evenement.relative.y * SENSIBILITE_SOURIS)
	elif evenement.is_action_pressed("ui_cancel"):
		# Échap rend la souris (pour fermer la fenêtre, par exemple).
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif evenement is InputEventMouseButton and evenement.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if evenement.is_action_pressed("esquiver") and not evenement.is_echo():
		if evenement is InputEventKey:
			# Maj : on ne sait pas encore si c'est une esquive ou un sprint.
			_est_appui_clavier_court = true
			_duree_appui_clavier = 0.0
		else:
			_esquive_demandee = true  # Manette : un bouton à part, tout de suite.
	elif evenement.is_action_released("esquiver") and evenement is InputEventKey:
		if _est_appui_clavier_court:
			_esquive_demandee = true
		_est_appui_clavier_court = false

	if evenement.is_action_pressed("sauter"):
		_temps_depuis_demande_saut = 0.0


func _physics_process(delta: float) -> void:
	_mettre_a_jour_chronos(delta)
	_tourner_camera_manette(delta)

	var direction: Vector3 = _lire_direction()

	if _esquive_demandee:
		_esquive_demandee = false
		_essayer_esquiver(direction)

	if est_en_esquive:
		velocity.x = _direction_esquive.x * VITESSE_ESQUIVE
		velocity.z = _direction_esquive.z * VITESSE_ESQUIVE
	else:
		_deplacer_au_sol(direction, delta)

	_appliquer_gravite_et_saut(delta)
	move_and_slide()
	_mettre_a_jour_modele(direction, delta)
	_mettre_a_jour_camera()


## La direction dans laquelle le héros regarde (vers l'avant du modèle).
func direction_regard() -> Vector3:
	return -_modele.global_basis.z


## Arrête tout mouvement (changement de zone, cinématique...).
func immobiliser() -> void:
	velocity = Vector3.ZERO
	est_en_esquive = false
	est_intouchable = false
	_temps_esquive = 0.0
	_temps_intouchable = 0.0


# --- Déplacement -----------------------------------------------------------

# La direction voulue sur le sol, par rapport à la caméra (Z = avant, etc.).
func _lire_direction() -> Vector3:
	var commande: Vector2 = Input.get_vector(
			"bouger_gauche", "bouger_droite", "bouger_avant", "bouger_arriere")
	var tourne: Basis = Basis(Vector3.UP, _angle_horizontal)
	return tourne * Vector3(commande.x, 0.0, commande.y)


func _deplacer_au_sol(direction: Vector3, delta: float) -> void:
	est_en_sprint = _veut_sprinter() and not direction.is_zero_approx()
	var vitesse: float = VITESSE_SPRINT if est_en_sprint else VITESSE_MARCHE
	vitesse *= multiplicateur_vitesse

	var acceleration: float = ACCELERATION_SOL if is_on_floor() else ACCELERATION_AIR
	var cible: Vector3 = direction * vitesse
	velocity.x = move_toward(velocity.x, cible.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, cible.z, acceleration * delta)


func _veut_sprinter() -> bool:
	if not Input.is_action_pressed("sprinter"):
		return false
	# Pas de sprint tant qu'on hésite avec une esquive au clavier.
	return not _est_appui_clavier_court


func _appliquer_gravite_et_saut(delta: float) -> void:
	if is_on_floor():
		_temps_depuis_sol = 0.0
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		_temps_depuis_sol += delta
		velocity.y -= GRAVITE * delta

	var peut_sauter: bool = _temps_depuis_sol <= DELAI_BORD
	var a_demande: bool = _temps_depuis_demande_saut <= DELAI_ANTICIPATION
	if peut_sauter and a_demande and not est_en_esquive:
		velocity.y = VITESSE_SAUT
		_temps_depuis_sol = DELAI_BORD + 1.0  # Pas de double saut.
		_temps_depuis_demande_saut = 999.0

	# Lâcher le bouton tôt = saut plus court.
	if velocity.y > 0.0 and not Input.is_action_pressed("sauter"):
		velocity.y -= GRAVITE * 0.8 * delta


# --- Esquive ---------------------------------------------------------------

func _essayer_esquiver(direction: Vector3) -> void:
	if _temps_recharge > 0.0 or est_en_esquive:
		return
	# Dans la direction du déplacement, sinon droit devant.
	_direction_esquive = direction if not direction.is_zero_approx() else direction_regard()
	_direction_esquive.y = 0.0
	_direction_esquive = _direction_esquive.normalized()
	est_en_esquive = true
	est_intouchable = true
	_temps_esquive = DUREE_ESQUIVE
	_temps_intouchable = DUREE_INTOUCHABLE
	_temps_recharge = RECHARGE_ESQUIVE
	esquive_commencee.emit()


func _mettre_a_jour_chronos(delta: float) -> void:
	_temps_depuis_demande_saut += delta
	_temps_recharge = maxf(0.0, _temps_recharge - delta)

	if _est_appui_clavier_court:
		_duree_appui_clavier += delta
		if _duree_appui_clavier >= DELAI_SPRINT:
			_est_appui_clavier_court = false  # Appui long : c'est un sprint.

	if _temps_esquive > 0.0:
		_temps_esquive -= delta
		if _temps_esquive <= 0.0:
			est_en_esquive = false
	if _temps_intouchable > 0.0:
		_temps_intouchable -= delta
		if _temps_intouchable <= 0.0:
			est_intouchable = false


# --- Modèle et caméra ------------------------------------------------------

func _mettre_a_jour_modele(direction: Vector3, delta: float) -> void:
	var regard: Vector3 = _direction_esquive if est_en_esquive else direction
	if not regard.is_zero_approx():
		var angle_voulu: float = atan2(-regard.x, -regard.z)
		_angle_modele = lerp_angle(_angle_modele, angle_voulu, minf(1.0, VITESSE_ROTATION_MODELE * delta))
		_modele.rotation.y = _angle_modele

	# Pas de squelette pour l'instant : on penche le corps pour sentir la vitesse.
	var penche: float = 0.0
	if est_en_esquive:
		penche = PENCHE_ESQUIVE
	elif est_en_sprint:
		penche = PENCHE_SPRINT
	_visuel.rotation.x = lerpf(_visuel.rotation.x, -penche, minf(1.0, VITESSE_PENCHE * delta))


func _tourner_camera(delta_horizontal: float, delta_vertical: float) -> void:
	_angle_horizontal = wrapf(_angle_horizontal + delta_horizontal, -PI, PI)
	_angle_vertical = clampf(_angle_vertical + delta_vertical, ANGLE_CAMERA_MIN, ANGLE_CAMERA_MAX)


func _tourner_camera_manette(delta: float) -> void:
	var commande: Vector2 = Input.get_vector(
			"regarder_gauche", "regarder_droite", "regarder_bas", "regarder_haut")
	if commande.is_zero_approx():
		return
	_tourner_camera(-commande.x * VITESSE_CAMERA_MANETTE * delta, commande.y * VITESSE_CAMERA_MANETTE * delta)


func _mettre_a_jour_camera() -> void:
	_pivot_camera.global_rotation = Vector3(_angle_vertical, _angle_horizontal, 0.0)


# --- Changement de zone ----------------------------------------------------

func _on_zone_changee(_zone: Node3D) -> void:
	# La scène principale pose le héros sur DepartHeros juste après cette
	# annonce : on attend la fin de l'image pour lire sa nouvelle orientation.
	_reprendre_orientation.call_deferred()


# Le point de départ dit où le héros regarde : la caméra se place derrière.
func _reprendre_orientation() -> void:
	immobiliser()
	_angle_horizontal = global_rotation.y
	_angle_modele = global_rotation.y
	global_basis = Basis.IDENTITY
	_modele.rotation.y = _angle_modele
	_angle_vertical = ANGLE_CAMERA_DEPART

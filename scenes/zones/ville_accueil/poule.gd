extends Node3D
class_name Poule
## Poule : elle picore, fait quelques pas en hochant la tête, glousse, et
## s'écarte en courant quand le héros arrive sur elle.
##
## Le modèle (`assets/modeles/animaux/poule.glb`) a deux morceaux : `Corps`
## et `Corps/Tete` (pivot à la base du cou). Pour picorer, la tête seule ne
## touche pas le sol : on penche aussi le corps vers l'avant.
## Elle reste dans un cercle de `rayon` mètres autour de `centre`, et
## contourne les murs et les objets, même en fuyant (voir `CheminDAnimal`).

enum Etat { PICORE, MARCHE, ATTEND, FUIT }

const MODELE: PackedScene = preload("res://assets/modeles/animaux/poule.glb")
const PENCHE_CORPS: float = deg_to_rad(24.0)
const PENCHE_TETE: float = deg_to_rad(65.0)
const COUPS_DE_BEC_PAR_SECONDE: float = 3.2
const VITESSE_MARCHE: float = 0.45
const VITESSE_FUITE: float = 2.4
const SAUTILLE: float = 0.025                # La poule sautille un peu en marchant.
const PAS_PAR_SECONDE: float = 5.0
const DISTANCE_DE_PEUR: float = 1.8
## En fuyant, elle essaie de partir à l'opposé du héros, puis de plus en plus
## de côté (radians) : elle garde la direction qui l'éloigne le plus.
const DIRECTIONS_DE_FUITE: Array[float] = [0.0, 0.7, -0.7, 1.4, -1.4]
const LONGUEUR_DE_FUITE: float = 2.5
## Coincée (aucun chemin plus long que ça), elle attend un peu avant de réessayer.
const FUITE_MINIMUM: float = 0.3
const PAUSE_SI_COINCEE: float = 0.4
const DUREE_ETAT: Vector2 = Vector2(1.5, 4.5)
const VOLUME_GLOUSSEMENT: float = -12.0
const CHANCE_DE_GLOUSSER: float = 0.07       # Par seconde.

@export var centre: Vector3 = Vector3.ZERO
@export var rayon: float = 2.0

var _corps: Node3D
var _tete: Node3D
var _repos_tete: Vector3
var _etat: Etat = Etat.ATTEND
var _duree: float = 0.0
var _temps: float = 0.0
var _chemin: CheminDAnimal = CheminDAnimal.new()
var _est_placee: bool = false                # Posée sur un endroit libre de la carte ?
var _pause_de_fuite: float = 0.0
var _heros: Node3D


func _ready() -> void:
	var modele: Node3D = MODELE.instantiate() as Node3D
	add_child(modele)
	_corps = modele.find_child("Corps", true, false) as Node3D
	_tete = modele.find_child("Tete", true, false) as Node3D
	_repos_tete = _tete.rotation
	_temps = randf() * 10.0
	scale = Vector3.ONE * randf_range(0.9, 1.08)
	_changer_d_etat()


func _process(delta: float) -> void:
	_temps += delta
	if _heros == null:
		_heros = get_tree().get_first_node_in_group(&"heros") as Node3D
	if not _est_placee and CheminDAnimal.carte_prete():
		_est_placee = true
		global_position = CheminDAnimal.point_libre(self, global_position)
	_pause_de_fuite -= delta
	if _heros != null and _est_placee and _etat != Etat.FUIT and _pause_de_fuite <= 0.0 and _heros.global_position.distance_to(global_position) < DISTANCE_DE_PEUR:
		_fuir()
	_duree -= delta
	if _duree <= 0.0:
		_changer_d_etat()
	var penche: float = 0.0
	var tete: float = 0.0
	match _etat:
		Etat.PICORE:
			var bec: float = maxf(0.0, sin(_temps * TAU * COUPS_DE_BEC_PAR_SECONDE))
			penche = PENCHE_CORPS
			tete = PENCHE_TETE * (0.55 + 0.45 * bec)
		Etat.MARCHE, Etat.FUIT:
			var vitesse: float = VITESSE_FUITE if _etat == Etat.FUIT else VITESSE_MARCHE
			if _avancer(vitesse, delta):
				_changer_d_etat()
			penche = 0.12
			tete = 0.25 * sin(_temps * TAU * PAS_PAR_SECONDE * 0.5)
			_corps.position.y = absf(sin(_temps * TAU * PAS_PAR_SECONDE * 0.5)) * SAUTILLE
		Etat.ATTEND:
			tete = sin(_temps * 1.7) * 0.15
			_tete.rotation.y = _repos_tete.y + sin(_temps * 0.9) * 0.6
	if _etat != Etat.MARCHE and _etat != Etat.FUIT:
		_corps.position.y = move_toward(_corps.position.y, 0.0, delta)
	_corps.rotation.x = lerp_angle(_corps.rotation.x, penche, minf(1.0, delta * 10.0))
	_tete.rotation.x = lerp_angle(_tete.rotation.x, _repos_tete.x + tete, minf(1.0, delta * 18.0))
	if randf() < delta * CHANCE_DE_GLOUSSER:
		Sons.jouer("poule", global_position, VOLUME_GLOUSSEMENT)


func _changer_d_etat() -> void:
	var tirage: float = randf()
	if tirage < 0.45:
		_etat = Etat.PICORE
	elif tirage < 0.8 and _est_placee:
		_etat = Etat.MARCHE
		var angle: float = randf() * TAU
		var but: Vector3 = centre + Vector3(cos(angle), 0.0, sin(angle)) * randf() * rayon
		_chemin.tracer(self, global_position, but)
	else:
		_etat = Etat.ATTEND
	_duree = randf_range(DUREE_ETAT.x, DUREE_ETAT.y)
	if _etat != Etat.ATTEND:
		_tete.rotation.y = _repos_tete.y


func _fuir() -> void:
	var loin: Vector3 = global_position - _heros.global_position
	loin.y = 0.0
	var meilleure_distance: float = 0.0
	var meilleur: CheminDAnimal = null
	for angle: float in DIRECTIONS_DE_FUITE:
		var but: Vector3 = global_position + loin.normalized().rotated(Vector3.UP, angle) * LONGUEUR_DE_FUITE
		# Elle ne sort pas de son coin : le but est ramené dans le cercle.
		var ecart: Vector3 = but - centre
		if ecart.length() > rayon * 1.3:
			but = centre + ecart.normalized() * rayon * 1.3
		var chemin: CheminDAnimal = CheminDAnimal.new()
		chemin.tracer(self, global_position, but)
		var arrivee: Vector3 = chemin.arrivee(global_position)
		if arrivee.distance_to(global_position) < FUITE_MINIMUM:
			continue
		var distance: float = arrivee.distance_to(_heros.global_position)
		if distance > meilleure_distance:
			meilleure_distance = distance
			meilleur = chemin
	if meilleur == null:
		_pause_de_fuite = PAUSE_SI_COINCEE
		return
	_etat = Etat.FUIT
	_duree = 1.5
	_chemin = meilleur
	Sons.jouer("poule", global_position, VOLUME_GLOUSSEMENT + 4.0)


# Avance sur son chemin en se tournant ; vrai quand elle est arrivée.
func _avancer(vitesse: float, delta: float) -> bool:
	var ecart: Vector3 = _chemin.ecart(global_position)
	if ecart == Vector3.ZERO:
		return true
	var angle: float = atan2(ecart.x, ecart.z)
	rotation.y = lerp_angle(rotation.y, angle, minf(1.0, delta * 8.0))
	global_position += ecart.normalized() * minf(vitesse * delta, ecart.length())
	return false

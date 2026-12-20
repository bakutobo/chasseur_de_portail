extends Node3D
class_name Cheval
## Cheval : un cheval au repos dans sa stalle.
##
## Le modèle (`assets/modeles/animaux/cheval.glb`, fait par
## `scripts_blender/animaux.py`) est en morceaux qui tournent autour de leur
## pivot : `Corps`, `Corps/Encolure` (le cou), `Corps/Encolure/Tete`,
## `Corps/Encolure/Tete/Oreilles`, `Corps/Queue`. Ce script les fait vivre
## par petites touches : il respire, chasse les mouches avec la queue, bouge
## la tête et les oreilles, baisse le cou pour manger le foin, s'ébroue.
## Tourner `rotation.x` dans le positif baisse le cou ou la tête.

const MODELE: PackedScene = preload("res://assets/modeles/animaux/cheval.glb")
## Les robes possibles (la couleur de la matière « RobeCheval »).
const ROBES: Array[Color] = [
	Color(0.42, 0.22, 0.11),   # bai
	Color(0.55, 0.3, 0.14),    # alezan
	Color(0.62, 0.6, 0.57),    # gris
	Color(0.16, 0.11, 0.08),   # bai brun
]
const RESPIRATION: float = 0.22               # Respirations par seconde.
const AMPLEUR_RESPIRATION: float = 0.008
const QUEUE_BALANCE: float = 0.12             # Radians, au repos.
const QUEUE_COUP: float = 0.55                # Un coup de queue contre les mouches.
## Le cou baissé pour manger (au plus 35°, voir le modèle), la tête qui finit le geste.
const COU_BAISSE: float = deg_to_rad(33.0)
const TETE_BAISSEE: float = deg_to_rad(30.0)
const DUREE_REPAS: Vector2 = Vector2(4.0, 9.0)
const DUREE_TETE_HAUTE: Vector2 = Vector2(5.0, 12.0)
const VITESSE_DU_COU: float = 1.2
const VOLUME_DES_SONS: float = -9.0
const PAUSE_ENTRE_SONS: Vector2 = Vector2(9.0, 22.0)

@export var robe: int = 0

var _corps: Node3D
var _encolure: Node3D
var _tete: Node3D
var _queue: Node3D
var _oreilles: Node3D
var _repos_encolure: Vector3
var _repos_tete: Vector3
var _repos_queue: Vector3
var _repos_oreilles: Vector3
var _temps: float = 0.0
var _mange: bool = false
var _prochain_changement: float = 0.0
var _prochain_son: float = 0.0
var _coup_de_queue: float = 0.0
var _secousse: float = 0.0
var _baisse: float = 0.0
var _decalage: float = 0.0


func _ready() -> void:
	var modele: Node3D = MODELE.instantiate() as Node3D
	add_child(modele)
	_corps = modele.find_child("Corps", true, false) as Node3D
	_encolure = modele.find_child("Encolure", true, false) as Node3D
	_tete = modele.find_child("Tete", true, false) as Node3D
	_queue = modele.find_child("Queue", true, false) as Node3D
	_oreilles = modele.find_child("Oreilles", true, false) as Node3D
	_repos_encolure = _encolure.rotation
	_repos_tete = _tete.rotation
	_repos_queue = _queue.rotation
	if _oreilles != null:
		_repos_oreilles = _oreilles.rotation
	_decalage = randf() * 100.0
	_prochain_changement = randf_range(DUREE_TETE_HAUTE.x, DUREE_TETE_HAUTE.y)
	_prochain_son = randf_range(PAUSE_ENTRE_SONS.x, PAUSE_ENTRE_SONS.y)
	_peindre_la_robe(modele)


func _process(delta: float) -> void:
	_temps += delta
	var t: float = _temps + _decalage
	# La respiration : le ventre gonfle un tout petit peu.
	var souffle: float = sin(t * TAU * RESPIRATION)
	_corps.scale = Vector3(1.0 + souffle * AMPLEUR_RESPIRATION, 1.0, 1.0 + souffle * AMPLEUR_RESPIRATION * 0.5)
	# Manger ou garder la tête haute.
	_prochain_changement -= delta
	if _prochain_changement <= 0.0:
		_mange = not _mange
		var duree: Vector2 = DUREE_REPAS if _mange else DUREE_TETE_HAUTE
		_prochain_changement = randf_range(duree.x, duree.y)
	_baisse = move_toward(_baisse, 1.0 if _mange else 0.0, delta * VITESSE_DU_COU)
	var douce: float = smoothstep(0.0, 1.0, _baisse)
	var machouille: float = sin(t * 7.0) * 0.03 * douce
	var regard: float = sin(t * 0.31) * 0.18 * (1.0 - douce)
	_secousse = move_toward(_secousse, 0.0, delta * 1.5)
	var tremble: float = sin(t * 28.0) * _secousse * 0.12
	_encolure.rotation = _repos_encolure + Vector3(COU_BAISSE * douce + sin(t * 0.5) * 0.03, regard + tremble, 0.0)
	_tete.rotation = _repos_tete + Vector3(TETE_BAISSEE * douce + machouille, regard * 0.6, tremble * 1.5)
	if _oreilles != null:
		_oreilles.rotation = _repos_oreilles + Vector3(sin(t * 0.9) * 0.12, sin(t * 0.37 + 1.0) * 0.2, 0.0)
	# La queue : un balancement, et de temps en temps un coup contre les mouches.
	if randf() < delta * 0.25:
		_coup_de_queue = 1.0
	_coup_de_queue = move_toward(_coup_de_queue, 0.0, delta * 1.2)
	var coup: float = sin(_coup_de_queue * PI * 2.0) * QUEUE_COUP * _coup_de_queue
	_queue.rotation = _repos_queue + Vector3(sin(t * 0.7) * 0.05, sin(t * 0.83) * QUEUE_BALANCE + coup, 0.0)
	# Il s'ébroue ou gratte du sabot, de temps en temps.
	_prochain_son -= delta
	if _prochain_son <= 0.0:
		_prochain_son = randf_range(PAUSE_ENTRE_SONS.x, PAUSE_ENTRE_SONS.y)
		if randf() < 0.6:
			_secousse = 1.0
			Sons.jouer("cheval_ebrouement", _tete.global_position, VOLUME_DES_SONS)
		elif randf() < 0.7:
			Sons.jouer("cheval_sabot", global_position, VOLUME_DES_SONS)
		else:
			Sons.jouer("cheval_hennissement", _tete.global_position, VOLUME_DES_SONS - 3.0)


# Une couleur de robe : on remplace la matière « RobeCheval » (et la queue, plus sombre).
func _peindre_la_robe(modele: Node3D) -> void:
	var couleur: Color = ROBES[posmod(robe, ROBES.size())]
	for noeud: Node in modele.find_children("*", "MeshInstance3D", true, false):
		var piece: MeshInstance3D = noeud as MeshInstance3D
		for i: int in piece.mesh.get_surface_count():
			var matiere: StandardMaterial3D = piece.mesh.surface_get_material(i) as StandardMaterial3D
			if matiere == null:
				continue
			if matiere.resource_name == "RobeCheval":
				var nouvelle: StandardMaterial3D = matiere.duplicate() as StandardMaterial3D
				nouvelle.albedo_color = couleur
				piece.set_surface_override_material(i, nouvelle)
			elif matiere.resource_name == "CrinsCheval" and robe == 2:
				var crins: StandardMaterial3D = matiere.duplicate() as StandardMaterial3D
				crins.albedo_color = Color(0.75, 0.73, 0.7)
				piece.set_surface_override_material(i, crins)

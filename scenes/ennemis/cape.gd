class_name Cape
extends Node
## Cape : fait flotter la cape d'une créature, comme du vrai tissu.
##
## Comment ça marche :
##   - Dans Blender, la cape a ses propres os : « Cape.1.1 », « Cape.1.2 »...
##     (rangée 1, os 1 ; rangée 1, os 2...). Voir `cape` dans
##     `assets/modeles/scripts_blender/atelier.py`.
##   - Ici, on demande à Godot de traiter chaque rangée d'os comme une corde
##     souple : elle pend, elle traîne derrière quand la créature avance, et
##     elle se balance quand elle frappe. C'est le travail d'un noeud tout
##     fait de Godot : `SpringBoneSimulator3D`.
##   - Des formes invisibles (le torse, les cuisses) empêchent la cape de
##     passer à travers le corps.
##
## Pour s'en servir : poser ce noeud dans la scène d'une créature dont le
## modèle a des os de cape. Rien d'autre à brancher.

## Plus c'est grand, plus la cape revient vite à sa place, dans le dos
## (tissu raide). Trop petit, elle part dans tous les sens.
@export var raideur: float = 1.6
## Plus c'est grand, plus la cape est freinée par l'air (elle se balance moins).
@export var frein: float = 0.75
## Le poids du tissu : il tire la cape vers le bas.
@export var poids: float = 1.0
## La force du vent qui fait onduler la cape, même à l'arrêt.
@export var vent: float = 0.12

const NOM_DES_OS: String = "Cape"
## L'épaisseur de la cape pour les contacts avec le corps (mètres).
const EPAISSEUR: float = 0.05
## Les parties du corps que la cape ne traverse pas :
## [nom de l'os, rayon, hauteur, décalage le long de l'os].
const CORPS: Array = [
	["DEF-spine.001", 0.21, 0.75, 0.2],
	["DEF-thigh.L", 0.13, 0.6, 0.22],
	["DEF-thigh.R", 0.13, 0.6, 0.22],
	["DEF-shin.L", 0.11, 0.55, 0.22],
	["DEF-shin.R", 0.11, 0.55, 0.22],
]

var _simulateur: SpringBoneSimulator3D
var _temps: float = 0.0


func _ready() -> void:
	var squelettes: Array[Node] = get_parent().find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty():
		return
	var squelette: Skeleton3D = squelettes[0]

	_simulateur = SpringBoneSimulator3D.new()
	_simulateur.name = "CapeSouple"
	squelette.add_child(_simulateur)

	# Une « corde » par rangée d'os. On compte les rangées et leurs os.
	var rangee: int = 1
	while squelette.find_bone("%s.%d.1" % [NOM_DES_OS, rangee]) != -1:
		var dernier: int = 1
		while squelette.find_bone("%s.%d.%d" % [NOM_DES_OS, rangee, dernier + 1]) != -1:
			dernier += 1
		var numero: int = rangee - 1
		_simulateur.setting_count = rangee
		_simulateur.set_root_bone_name(numero, "%s.%d.1" % [NOM_DES_OS, rangee])
		_simulateur.set_end_bone_name(numero, "%s.%d.%d" % [NOM_DES_OS, rangee, dernier])
		# Le dernier os bouge aussi : on prolonge la corde d'un petit bout.
		_simulateur.set_extend_end_bone(numero, true)
		_simulateur.set_end_bone_length(numero, 0.25)
		_simulateur.set_radius(numero, EPAISSEUR)
		_simulateur.set_stiffness(numero, raideur)
		_simulateur.set_drag(numero, frein)
		_simulateur.set_gravity(numero, poids)
		_simulateur.set_gravity_direction(numero, Vector3.DOWN)
		rangee += 1

	# Les formes invisibles du corps.
	for partie: Array in CORPS:
		if squelette.find_bone(partie[0]) == -1:
			continue
		var forme := SpringBoneCollisionCapsule3D.new()
		_simulateur.add_child(forme)
		forme.bone_name = partie[0]
		forme.radius = partie[1]
		forme.height = partie[2]
		forme.position_offset = Vector3(0.0, partie[3], 0.0)


func _process(delta: float) -> void:
	if _simulateur == null:
		return
	# Un petit vent qui change tout le temps : la cape ondule même à l'arrêt.
	_temps += delta
	_simulateur.external_force = Vector3(
			sin(_temps * 1.3) * vent, 0.0, sin(_temps * 0.8 + 1.0) * vent)

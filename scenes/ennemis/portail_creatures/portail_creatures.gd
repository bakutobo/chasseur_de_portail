extends Node3D
class_name PortailCreatures
## PortailCreatures : un portail d'où sortent des créatures, une par une.
##
## On lui donne une « vague » : la liste des créatures à faire sortir.
##
##     portail.lancer_vague([SCENE_RODEUR, SCENE_RODEUR, SCENE_COLOSSE])
##
## Il s'ouvre, fait sortir une créature toutes les 0,4 à 0,75 seconde (cahier
## des charges, « Le déroulement d'un donjon »), puis se referme. Quand toutes
## les créatures de la vague sont mortes, il annonce `vague_terminee`.
##
## Les créatures sont accrochées au PARENT du portail (la zone), pas au portail
## lui-même : elles sont libres de se promener, et elles disparaissent avec la
## zone quand on en change.
##
## Les créatures sortent par le devant du portail (-Z).

## Une créature vient de sortir.
signal creature_sortie(creature: Creature)
## Toutes les créatures de la vague sont mortes.
signal vague_terminee

## Temps entre deux sorties, tiré au hasard entre ces deux valeurs (secondes).
@export var delai_min: float = 0.4
@export var delai_max: float = 0.75
## Chance qu'une créature soit une élite (cahier des charges : 6 %).
@export var chance_elite: float = 0.06
## Les créatures sortent un peu décalées sur le côté, pour ne pas s'empiler.
@export var largeur_sortie: float = 1.2

var _file: Array[PackedScene] = []   # Celles qui attendent de sortir.
var _en_vie: int = 0                 # Celles qui sont sorties et pas encore mortes.
var _temps_avant_sortie: float = 0.0
var _facteur_vie: float = 1.0
var _facteur_degats: float = 1.0
var _est_en_vague: bool = false

@onready var _visuel: Portail = $Visuel


func _physics_process(delta: float) -> void:
	if _file.is_empty():
		return
	_temps_avant_sortie -= delta
	if _temps_avant_sortie <= 0.0:
		_temps_avant_sortie = randf_range(delai_min, delai_max)
		_faire_sortir(_file.pop_front())
		if _file.is_empty():
			_visuel.fermer()


## Lance une vague. `scenes` : les créatures, dans l'ordre de sortie.
## `facteur_vie` et `facteur_degats` les rendent plus fortes (1 = normal).
func lancer_vague(scenes: Array[PackedScene], facteur_vie: float = 1.0,
		facteur_degats: float = 1.0) -> void:
	_file.append_array(scenes)
	_facteur_vie = facteur_vie
	_facteur_degats = facteur_degats
	_est_en_vague = true
	_temps_avant_sortie = Portail.DUREE_OUVERTURE
	_visuel.ouvrir()
	Sons.jouer("portail_ouverture", global_position)


## Combien de créatures de la vague restent à battre (sorties ou pas encore).
func creatures_restantes() -> int:
	return _file.size() + _en_vie


func _faire_sortir(scene: PackedScene) -> void:
	var creature: Creature = scene.instantiate() as Creature
	if creature == null:
		push_warning("PortailCreatures : cette scène n'est pas une Creature.")
		return
	get_parent().add_child(creature, true)  # `true` : un nom lisible (Rodeur2, Rodeur3...)
	var cote: Vector3 = global_basis.x * randf_range(-largeur_sortie, largeur_sortie)
	creature.global_position = global_position + cote
	creature.renforcer(_facteur_vie, _facteur_degats)
	if randf() < chance_elite:
		creature.devenir_elite()
	creature.apparaitre(-global_basis.z)

	_en_vie += 1
	creature.mort.connect(_on_creature_mort)
	_visuel.pulser()
	creature_sortie.emit(creature)


func _on_creature_mort() -> void:
	_en_vie -= 1
	if _est_en_vague and creatures_restantes() == 0:
		_est_en_vague = false
		vague_terminee.emit()

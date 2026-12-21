extends Node3D
class_name PortailZone
## PortailZone : un portail dans lequel le héros entre pour changer de zone.
##
## On le pose dans une zone, on choisit la zone d'arrivée dans l'inspecteur
## (`zone`), et c'est tout : quand le héros marche dedans, il passe le portail
## comme à l'aller (`VoilePortail` : un éclair couvre l'écran pendant le
## changement de zone, puis il tombe d'un portail dans la nouvelle zone).
##
## La détection se fait avec un `Area3D` : une zone invisible qui prévient
## quand un corps entre dedans. Elle est sur la couche `interactions` et ne
## regarde que la couche `heros` : une créature ne peut pas la déclencher.

## Le fichier .tscn de la zone d'arrivée.
@export_file("*.tscn") var zone: String = ""
## Le texte affiché au-dessus du portail.
@export var titre: String = "":
	set(valeur):
		titre = valeur
		if is_node_ready():
			_etiquette.text = titre

var _est_franchi: bool = false

@onready var _visuel: Portail = $Visuel
@onready var _etiquette: Label3D = $Etiquette


func _ready() -> void:
	_etiquette.text = titre
	if zone != "":
		Partie.precharger(zone)   # la zone d'arrivée est prête avant qu'on entre


func _on_detection_body_entered(corps: Node3D) -> void:
	if zone == "":
		push_warning("PortailZone « %s » : aucune zone d'arrivée choisie." % name)
		return
	if _est_franchi:
		return
	_est_franchi = true
	_visuel.pulser()
	var heros: Heros = corps as Heros
	var distance_camera: float = heros.distance_camera if heros != null else 5.0
	if heros != null:
		heros.commencer_cinematique()
	var voile: VoilePortail = VoilePortail.new()
	get_tree().root.add_child(voile)
	voile.traverser(zone, _visuel.couleur, 0.2, distance_camera)

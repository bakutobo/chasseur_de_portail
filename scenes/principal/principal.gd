extends Node
## Principal : la scène lancée au démarrage du jeu.
##
## Elle reste ouverte pendant toute la partie. Elle contient ce qui ne
## disparaît jamais (le héros, l'interface) et un nœud vide, ZoneActuelle,
## dans lequel on accroche la zone où l'on joue.
##
## Changer de zone, c'est remplacer le contenu de ZoneActuelle.
## Le héros et l'interface ne bougent pas.

## Nom du point de départ que chaque zone doit contenir (un nœud Marker3D).
const NOM_DEPART_HEROS: String = "DepartHeros"

@onready var _zone_actuelle: Node3D = $ZoneActuelle


func _ready() -> void:
	Evenements.zone_changee.connect(_on_zone_changee)
	Partie.demarrer(_zone_actuelle)


# À chaque nouvelle zone, on pose le héros sur le point de départ de la zone.
func _on_zone_changee(zone: Node3D) -> void:
	var heros: Node3D = get_tree().get_first_node_in_group("heros")
	if heros == null:
		return  # Pas encore de héros dans le jeu.

	var depart: Node3D = zone.get_node_or_null(NOM_DEPART_HEROS)
	if depart == null:
		push_warning("La zone « %s » n'a pas de Marker3D nommé %s." % [zone.name, NOM_DEPART_HEROS])
		return

	heros.global_transform = depart.global_transform

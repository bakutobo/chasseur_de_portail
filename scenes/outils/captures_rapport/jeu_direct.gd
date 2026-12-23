extends "res://scenes/principal/principal.gd"
## Le vrai jeu (héros, interface), ouvert directement dans la zone `depart`,
## sans passer par la ville d'accueil. Sert à `captures_rapport.gd`.

static var depart: String = "res://scenes/zones/ville_accueil/ville_accueil.tscn"


func _ready() -> void:
	Evenements.zone_changee.connect(_on_zone_changee)
	Partie.set("_conteneur_zone", _zone_actuelle)
	Partie.changer_zone(depart)

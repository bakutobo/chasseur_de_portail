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

## Mettre `true` pour revoir toute l'interface : barre de vie, expérience,
## compétences, aide, compteur de coups, et tous les textes posés dans le
## décor (PV des créatures, « BAM ! », noms des portails...).
## Elle est cachée pour l'instant : on travaille d'abord l'aspect des
## personnages et les combats.
const INTERFACE_VISIBLE: bool = false
## Les textes posés dans le décor sont rangés sur ce calque d'affichage, que
## la caméra du héros ne regarde pas quand l'interface est cachée.
const CALQUE_DES_TEXTES: int = 2

@onready var _zone_actuelle: Node3D = $ZoneActuelle


func _ready() -> void:
	if not INTERFACE_VISIBLE:
		_cacher_l_interface()
	Evenements.zone_changee.connect(_on_zone_changee)
	Partie.demarrer(_zone_actuelle)


func _cacher_l_interface() -> void:
	$Interface.visible = false
	# Les textes du décor : on les range tous sur un calque à part, ceux qui
	# existent déjà comme ceux qui apparaîtront plus tard...
	for texte: Node in find_children("*", "Label3D", true, false):
		_ranger_le_texte(texte)
	get_tree().node_added.connect(_ranger_le_texte)
	# ... et la caméra du héros ne regarde pas ce calque.
	var camera: Camera3D = $Heros.find_children("*", "Camera3D", true, false)[0]
	camera.set_cull_mask_value(CALQUE_DES_TEXTES, false)


func _ranger_le_texte(noeud: Node) -> void:
	if noeud is Label3D:
		noeud.layers = 1 << (CALQUE_DES_TEXTES - 1)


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

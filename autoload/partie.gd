extends Node
## Partie : la mémoire de la partie en cours.
##
## Ce script est un autoload : Godot le charge tout seul au lancement,
## et on peut l'appeler depuis n'importe quel script en écrivant `Partie`.
##
## Il sait dans quelle zone on se trouve et il sait en changer.
## Plus tard, il retiendra aussi le donjon en cours et la difficulté.
##
## Changer de zone depuis n'importe quel script :
##     Partie.changer_zone("res://scenes/zones/qg/qg.tscn")

## La première zone chargée quand on lance le jeu.
const ZONE_DE_DEPART: String = "res://scenes/zones/salle_test/salle_test.tscn"

## La zone dans laquelle on joue en ce moment (null avant le premier chargement).
var zone_actuelle: Node3D = null

# Le nœud de la scène principale dans lequel on accroche la zone.
# Le « _ » au début du nom veut dire : privé, les autres scripts n'y touchent pas.
var _conteneur_zone: Node3D = null


## Appelée une seule fois par la scène principale, au lancement du jeu.
func demarrer(conteneur_zone: Node3D) -> void:
	_conteneur_zone = conteneur_zone
	changer_zone(ZONE_DE_DEPART)


## Remplace la zone actuelle par une autre.
## `chemin_scene` est le chemin du fichier .tscn de la nouvelle zone.
func changer_zone(chemin_scene: String) -> void:
	# call_deferred = « fais-le à la fin de l'image en cours ».
	# Godot n'aime pas qu'on supprime des objets pendant qu'il calcule les
	# collisions, par exemple quand le héros vient de toucher un portail.
	_changer_zone_maintenant.call_deferred(chemin_scene)


func _changer_zone_maintenant(chemin_scene: String) -> void:
	if _conteneur_zone == null:
		push_error("Partie.demarrer() doit être appelée avant de changer de zone.")
		return

	var scene: PackedScene = load(chemin_scene)
	if scene == null:
		push_error("Zone introuvable : " + chemin_scene)
		return

	# 1. On enlève l'ancienne zone, s'il y en a une.
	if zone_actuelle != null:
		_conteneur_zone.remove_child(zone_actuelle)
		zone_actuelle.queue_free()

	# 2. On fabrique la nouvelle zone et on l'accroche.
	zone_actuelle = scene.instantiate()
	_conteneur_zone.add_child(zone_actuelle)

	# 3. On prévient tout le monde.
	Evenements.zone_changee.emit(zone_actuelle)

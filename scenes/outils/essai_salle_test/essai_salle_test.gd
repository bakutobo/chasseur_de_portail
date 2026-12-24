extends "res://scenes/principal/principal.gd"
## EssaiSalleTest : lance le vrai jeu (héros, interface) directement dans la
## salle de test, où tous les fruits de pouvoir sont posés, avec des mannequins
## pour essayer les attaques. La sauvegarde n'est ni lue ni changée.
##
## LANCER :
##   - dans l'éditeur : ouvrir cette scène, F6 ;
##   - sans l'éditeur, depuis le dossier du jeu :
##         godot --path . res://scenes/outils/essai_salle_test/essai_salle_test.tscn
##
## Toucher un fruit suffit pour le manger. Le héros n'en porte qu'un : il
## suffit d'en toucher un autre pour changer.

const SALLE_DE_TEST: String = "res://scenes/zones/salle_test/salle_test.tscn"


func _ready() -> void:
	Evenements.zone_changee.connect(_on_zone_changee)
	# `Partie.demarrer` chargerait d'abord la ville d'accueil : on lui donne
	# seulement le nœud où accrocher les zones.
	Partie.set("_conteneur_zone", _zone_actuelle)
	Partie.changer_zone(SALLE_DE_TEST)

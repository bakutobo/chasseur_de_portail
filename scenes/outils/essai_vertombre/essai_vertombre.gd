extends "res://scenes/principal/principal.gd"
## EssaiVertombre : lance le vrai jeu (héros, interface) directement à Vertombre,
## la ville de la forêt, sans toucher à `Partie.ZONE_DE_DEPART`.
##
## LANCER :
##   - dans l'éditeur : ouvrir cette scène, F6 ;
##   - sans l'éditeur, depuis le dossier du jeu :
##         godot --path . res://scenes/outils/essai_vertombre/essai_vertombre.tscn
##     Ajouter `-- --delivree` pour voir la ville sans ses ronces.

const VERTOMBRE: String = "res://scenes/zones/vertombre/vertombre.tscn"


func _ready() -> void:
	if "--delivree" in OS.get_cmdline_user_args():
		Vertombre.etat_impose = Vertombre.DELIVREE
	Evenements.zone_changee.connect(_on_zone_changee)
	# `Partie.demarrer` chargerait d'abord la ville d'accueil : on lui donne
	# seulement le nœud où accrocher les zones.
	Partie.set("_conteneur_zone", _zone_actuelle)
	Partie.changer_zone(VERTOMBRE)

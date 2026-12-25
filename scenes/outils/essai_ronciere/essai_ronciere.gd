extends "res://scenes/principal/principal.gd"
## EssaiRonciere : lance le vrai jeu (héros, interface) directement dans la
## Roncière, sans toucher à `Partie.ZONE_DE_DEPART`.
##
## LANCER :
##   - dans l'éditeur : ouvrir cette scène, F6 ;
##   - sans l'éditeur, depuis le dossier du jeu :
##         godot --path . res://scenes/outils/essai_ronciere/essai_ronciere.tscn
##     Ajouter `-- --etape=4` pour partir du cœur (1 à 5, voir `Ronciere.LIEUX`).

const RONCIERE: String = "res://scenes/zones/ronciere/ronciere.tscn"


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--etape="):
			Partie.etapes_des_donjons["Ronciere"] = int(argument.trim_prefix("--etape="))
	Evenements.zone_changee.connect(_on_zone_changee)
	# `Partie.demarrer` chargerait d'abord la ville d'accueil : on lui donne
	# seulement le nœud où accrocher les zones.
	Partie.set("_conteneur_zone", _zone_actuelle)
	Partie.changer_zone(RONCIERE)

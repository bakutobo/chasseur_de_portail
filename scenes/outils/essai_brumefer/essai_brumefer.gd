extends "res://scenes/principal/principal.gd"
## EssaiBrumefer : lance le vrai jeu (héros, interface) directement à Brumefer,
## sans passer par la ville d'accueil et sans toucher à `Partie.ZONE_DE_DEPART`.
##
## LANCER :
##   - dans l'éditeur : ouvrir cette scène, F6 ;
##   - sans l'éditeur, depuis le dossier du jeu :
##         godot --path . res://scenes/outils/essai_brumefer/essai_brumefer.tscn
##     Ajouter `-- --mine` à la fin pour commencer dans la mine, ou
##     `-- --rallumee` pour voir la ville quand la forge brûle.
##
## La scène hérite de `principal.tscn` : tout ce qu'on ajoute au jeu y arrive
## tout seul.

const BRUMEFER: String = "res://scenes/zones/brumefer/brumefer.tscn"
const MINE: String = "res://scenes/zones/mine/mine.tscn"


func _ready() -> void:
	if "--rallumee" in OS.get_cmdline_user_args():
		Brumefer.etat_impose = Brumefer.RALLUMEE
	Evenements.zone_changee.connect(_on_zone_changee)
	# `Partie.demarrer` chargerait d'abord la ville d'accueil : on lui donne
	# seulement le nœud où accrocher les zones.
	Partie.set("_conteneur_zone", _zone_actuelle)
	Partie.changer_zone(MINE if "--mine" in OS.get_cmdline_user_args() else BRUMEFER)

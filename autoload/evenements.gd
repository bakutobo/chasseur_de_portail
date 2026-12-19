extends Node
## Evenements : le « haut-parleur » du jeu.
##
## Ce script est un autoload : Godot le charge tout seul au lancement,
## et on peut l'appeler depuis n'importe quel script en écrivant `Evenements`.
##
## Il ne fait rien lui-même. Il contient seulement des signaux, c'est-à-dire
## des annonces. Un script fait une annonce, et tous ceux que ça intéresse
## l'entendent, sans avoir besoin de se connaître.
##
## Faire une annonce :
##     Evenements.zone_changee.emit(ma_zone)
##
## Écouter une annonce (souvent dans _ready) :
##     Evenements.zone_changee.connect(_on_zone_changee)
##
## RÈGLE : on met ici seulement les annonces qui intéressent des parties
## éloignées du jeu (exemple : « un ennemi est mort » intéresse l'or, l'XP,
## les quêtes et l'interface). Un signal qui ne sert qu'entre un nœud et son
## parent reste dans le script du nœud.
##
## Le nom d'un signal dit ce qui vient de se passer : `zone_changee`,
## `ennemi_tue`, `heros_blesse`.
##
## La ligne `@warning_ignore("unused_signal")` évite un avertissement :
## Godot croit que le signal ne sert à rien, parce qu'il est émis depuis
## un autre script.

## Une nouvelle zone (salle, QG, donjon) vient d'être chargée.
@warning_ignore("unused_signal")
signal zone_changee(zone: Node3D)

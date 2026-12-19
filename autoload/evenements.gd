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

## Un coup du héros vient de toucher `cible`. La fiche `coup` dit combien de
## dégâts, si c'est un critique... (plus tard : chiffres de dégâts, compteur
## de coups, sons).
@warning_ignore("unused_signal")
signal coup_porte(coup: Coup, cible: Node3D)

## Une créature vient de mourir. (Plus tard : l'or, l'expérience et les quêtes
## écouteront cette annonce. `ennemi.experience` dit combien elle rapporte.)
@warning_ignore("unused_signal")
signal ennemi_tue(ennemi: Ennemi)

## Le héros vient de réussir un contre sur `attaquant`.
@warning_ignore("unused_signal")
signal contre_reussi(attaquant: Node3D)

## Le héros vient d'esquiver un coup au tout dernier moment.
@warning_ignore("unused_signal")
signal esquive_parfaite

## Le héros vient de prendre un coup.
@warning_ignore("unused_signal")
signal heros_blesse(coup: Coup)

## Le héros vient de changer d'arme.
@warning_ignore("unused_signal")
signal arme_changee(arme: Arme)

## Les points de vie du héros viennent de changer (coup reçu, soin, renaissance).
## L'affichage de la barre de vie écoute cette annonce.
@warning_ignore("unused_signal")
signal heros_vie_changee(points: int, maximum: int)

## Les points de vie du héros sont tombés à 0.
@warning_ignore("unused_signal")
signal heros_mort

## Le héros est revenu à la vie (provisoire : l'écran de défaite viendra plus tard).
@warning_ignore("unused_signal")
signal heros_renait

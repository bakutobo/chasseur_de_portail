extends RefCounted
class_name Coup
## Coup : la fiche d'un coup qui vient de toucher quelqu'un.
##
## Celui qui frappe remplit la fiche, celui qui est touché la lit.
## Le héros l'envoie à une créature avec `creature.recevoir_coup(coup)`,
## et une créature l'envoie au héros de la même façon.
##
## Pourquoi une fiche plutôt que dix paramètres : on peut ajouter une
## information plus tard (poison, feu...) sans réécrire toutes les fonctions.

## Les points de vie retirés.
var degats: int = 1
## Vers où la cible est poussée (une flèche à plat sur le sol, de longueur 1).
var direction: Vector3 = Vector3.ZERO
## La vitesse du recul, en unités par seconde. 0 = la cible ne bouge pas.
var force_recul: float = 0.0
## Vrai si c'est un coup critique (dégâts doublés).
var est_critique: bool = false
## Vrai si c'est la riposte d'un contre réussi.
var est_contre: bool = false
## Vrai si la garde ne peut rien contre ce coup (le saut écrasant d'un boss) :
## il faut l'esquiver ou sortir de la zone.
var est_imparable: bool = false
## Combien de secondes la cible reste sonnée. 0 = pas du tout.
var etourdissement: float = 0.0
## Si la cible décolle : jusqu'à quelle hauteur, et pendant combien de temps.
var hauteur_projection: float = 0.0
var duree_projection: float = 0.0
## Vrai pour une blessure qui fait perdre des PV sans faire broncher la cible
## (le saignement du Fruit de Ronce) : ni recul, ni sursaut, ni déséquilibre.
var est_sans_reaction: bool = false
## Vrai pour une flèche : elle a ses propres bruits (voir `fleche.gd`).
var est_une_fleche: bool = false
## Celui qui a donné le coup (pour savoir à qui renvoyer un contre).
var attaquant: Node3D = null
## Quel coup c'est, pour le dire au joueur s'il en tombe : une clé de
## `NomsDesCoups` (« Rodeur », « ChevalierNeant/charge »...).
var nom: StringName = &""
## Vrai si le héros avait levé son bouclier, mais que le coup est arrivé par
## derrière (rempli par le héros).
var a_contourne_le_bouclier: bool = false
## Vrai si le bras du héros venait de céder sous les coups précédents (rempli
## par le héros, voir `FatigueBouclier`).
var est_venu_bras_a_bout: bool = false

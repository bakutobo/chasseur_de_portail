extends Creature
class_name OmbreRapide
## OmbreRapide : très rapide, elle prévient à peine avant de trancher.
##
## Elle n'a rien de spécial à écrire : tout son comportement vient de
## `Creature` (creature.gd). Ce qui la rend dangereuse, ce sont ses chiffres,
## réglés dans la scène `ombre_rapide.tscn` : vitesse 7,5 (le héros marche à 7)
## et seulement 0,35 s d'avertissement. En échange, elle n'a que 2 PV.
##
## Ce script existe pour deux raisons : la règle « une scène et son script
## portent le même nom », et avoir un endroit où lui ajouter un comportement
## plus tard (zigzaguer, par exemple).

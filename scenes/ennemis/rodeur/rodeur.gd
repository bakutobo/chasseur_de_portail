extends Creature
class_name Rodeur
## Rodeur : la créature de base. Elle bondit sur sa cible, griffes en avant.
##
## Tout son comportement vient de `Creature` (creature.gd). Ce script ajoute
## une seule chose : au début de son attaque, elle fait un bond vers l'avant.
## C'est l'exemple le plus court pour écrire une nouvelle créature.
##
## Ses chiffres (3 PV, 15 dégâts, vitesse 3, portée 2, avertissement 0,6 s)
## sont réglés dans la scène `rodeur.tscn`, panneau Inspecteur.

## Le bond : pendant 0,12 s, elle fonce à 11 m/s (un bond d'environ 1,3 m).
const DUREE_BOND: float = 0.12
const VITESSE_BOND: float = 11.0
## Elle ne bondit pas si sa cible est déjà collée à elle.
const DISTANCE_SANS_BOND: float = 1.1


func _pendant_attaque(_delta: float) -> void:
	if _temps_etat > DUREE_BOND or not is_instance_valid(cible):
		return
	if global_position.distance_to(cible.global_position) > DISTANCE_SANS_BOND:
		vitesse_voulue = direction_regard() * VITESSE_BOND

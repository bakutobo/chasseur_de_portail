extends Resource
class_name Arme
## Arme : la fiche d'une des 4 armes du héros.
##
## Une fiche de réglages, sans calcul. Les chiffres viennent du cahier des
## charges (section « Les 4 armes »). Les 4 fiches sont écrites dans `armes.gd`.

@export var nom: String = ""
## La couleur des traînées et des étincelles de cette arme.
@export var couleur: Color = Color.WHITE
## Les dégâts de base d'un coup.
@export var degats: int = 1
## Jusqu'où l'arme touche, en unités (1 unité = 1 mètre).
@export var portee: float = 2.2
## Le temps d'attente entre deux coups, en secondes.
@export var attente: float = 0.2
## Chance de critique en plus des 15 % de base (0.2 = + 20 %).
@export var bonus_critique: float = 0.0
## La même chose, mais pour le 3e coup du combo.
@export var bonus_critique_final: float = 0.0
## Les dégâts sont multipliés par ce chiffre si on frappe dans le dos.
@export var multiplicateur_dos: float = 1.0
## Les 3 coups du combo, dans l'ordre.
@export var coups: Array[CoupArme] = []

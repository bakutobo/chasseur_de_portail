extends Resource
class_name Arme
## Arme : la fiche d'une des 4 armes du héros.
##
## Une fiche de réglages, sans calcul. Les chiffres viennent du cahier des
## charges (section « Les 4 armes »). Les 4 fiches sont écrites dans `armes.gd`.

@export var nom: String = ""
## Vrai pour l'arc : il n'a ni lame ni combo, il tire (voir `arc_heros.gd`).
@export var est_a_distance: bool = false
## La couleur des traînées et des étincelles de cette arme.
@export var couleur: Color = Color.WHITE
## Les dégâts de base d'un coup.
@export var degats: int = 1
## Jusqu'où le héros cherche une créature à viser, en unités (1 unité = 1 mètre).
## Ce n'est plus la distance de touche : c'est la lame elle-même qui touche.
@export var portee: float = 2.2
## La part de la longueur de l'arme qui ne touche pas (le manche).
## 0.25 = le premier quart ne coupe pas. Voir `lame.gd`.
@export var part_du_manche: float = 0.25
## L'épaisseur de la lame pour les touches, en mètres.
@export var rayon_lame: float = 0.08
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

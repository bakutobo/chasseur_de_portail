extends Resource
class_name CoupArme
## CoupArme : la recette d'un des 3 coups du combo d'une arme.
##
## C'est une fiche de réglages, sans aucun calcul. Tous les chiffres viennent
## du cahier des charges (section « Les combos ») et du code de la V33.
## Les 12 fiches du jeu (4 armes × 3 coups) sont écrites dans `armes.gd`.

## La forme de la zone touchée, vue de dessus.
enum Forme {
	CONE,   ## Une part de tarte devant le héros.
	LIGNE,  ## Un couloir étroit devant le héros : transperce tout ce qui est dedans.
}

## Ce que le coup fait en plus des dégâts.
enum Special {
	AUCUN,
	ONDE_DE_CHOC,    ## Poings, final : étourdit aussi tout autour du héros.
	PAS_DE_L_OMBRE,  ## Dague, final : le héros traverse la ligne d'un bond.
	ONDE_DE_LAME,    ## Katana, final : un croissant part droit devant.
}

## Le mouvement du corps pendant le coup (en attendant les vraies animations).
enum Geste {
	BALAYAGE,  ## Le corps pivote : la lame balaie de côté.
	ESTOC,     ## Le corps plonge vers l'avant.
	UPPERCUT,  ## Le corps se baisse puis bondit vers le haut.
}

@export var nom: String = ""

@export_group("Zone touchee")
@export var forme: Forme = Forme.CONE
## La portée de l'arme est multipliée par ce chiffre (1,25 pour un final).
@export var multiplicateur_portee: float = 1.0
## Pour un cône : sa largeur. 1 = un trait droit devant, 0 = tout le demi-cercle
## de devant, en dessous de 0 = déborde aussi un peu derrière.
@export var ouverture: float = 0.3
## Pour une ligne : la moitié de la largeur du couloir.
@export var demi_largeur: float = 0.85

@export_group("Degats et effets")
## Les dégâts de base sont multipliés par ce chiffre.
@export var multiplicateur_degats: float = 1.0
## La vitesse à laquelle la créature recule.
@export var force_recul: float = 12.0
## Le recul part vers l'avant (1), sur le côté (1 = à droite, -1 = à gauche),
## ou un mélange des deux.
@export var poussee_avant: float = 1.0
@export var poussee_cote: float = 0.0
## Combien de secondes la créature reste sonnée.
@export var etourdissement: float = 0.0
## Si la créature décolle : hauteur et durée du vol.
@export var hauteur_projection: float = 0.0
@export var duree_projection: float = 0.0
## Durée de l'arrêt sur image quand le coup touche.
@export var arret_image: float = 0.05
@export var special: Special = Special.AUCUN

@export_group("Rythme du geste")
## Durée totale du geste, en secondes.
@export var duree: float = 0.3
## Le moment où le coup touche, compté depuis le début du geste.
@export var moment_touche: float = 0.12
## Le petit pas en avant du héros pendant le coup, en unités.
@export var pas: float = 0.5
@export var geste: Geste = Geste.BALAYAGE
## Pour un balayage : 1 = de droite à gauche, -1 = de gauche à droite.
@export var sens: float = 1.0
## Pour un balayage : de combien le corps pivote (en radians).
@export var amplitude: float = 0.9

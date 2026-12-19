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
## Le nom du geste à jouer (voir `animation_heros.gd`), et celui du retour en
## garde qui le suit si on n'enchaîne pas (vide = pas de retour à part).
@export var animation: StringName = &""
@export var animation_retour: StringName = &""
## Combien de temps le héros est pris par son coup, en secondes. Après, il
## peut bouger ou enchaîner. Ces temps sont réglés sur le geste de l'animateur.
@export var duree: float = 0.3
## La lame peut toucher entre ces deux moments du geste (la partie « active »).
@export var debut_frappe: float = 0.08
@export var fin_frappe: float = 0.2
## Le moment le plus fort du coup, compté depuis le début du geste.
@export var moment_touche: float = 0.12
## Le pas en avant que le héros fait pendant le coup, en mètres. Il le fait
## entre le début du geste et le moment où le coup touche, et ses jambes
## font vraiment le pas (voir `elan_du_corps.gd`). À laisser à 0 si le geste
## de l'animateur avance déjà tout seul (les coups d'épée).
@export var pas: float = 0.0
## De combien de degrés les hanches et le buste tournent pour porter le coup.
## Plus de 0 : l'épaule droite part devant (coup du poing droit). Moins de
## 0 : c'est l'épaule gauche (coup du poing gauche). 0 = le corps ne tourne pas.
@export var rotation_du_corps: float = 0.0
## De combien le héros plie les genoux en armant son coup, en mètres.
@export var flexion: float = 0.0
## Vrai pour l'uppercut : le poing droit monte de la hanche au menton.
@export var est_un_uppercut: bool = false

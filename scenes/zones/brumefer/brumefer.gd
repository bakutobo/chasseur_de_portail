extends Node3D
class_name Brumefer
## Brumefer : la ville des mineurs, au fond d'une gorge enneigée.
##
## Une rue monte tout droit vers la mine, par trois terrasses :
##   - la terrasse basse (sol à 0) : l'arrivée, les maisons, les potions ;
##   - la terrasse de la forge (sol à 5) : la grande forge, le puits, et sur le
##     côté est, la route du futur fort, fermée ;
##   - la terrasse de la mine (sol à 10) : l'entrepôt, le treuil et la mine.
##
## La ville a deux visages (`etat`) :
##   - « eteinte » : la mine a été prise. La forge est froide, la moitié des
##     fenêtres sont noires, il n'y a presque personne dehors ;
##   - « rallumee » : le feu de la forge brûle, les fenêtres sont éclairées et
##     les gens sont revenus. C'est le cas une fois le boss de la mine vaincu.
##
## Le décor vient de Blender (`assets/modeles/scripts_blender/brumefer.py`). La
## scène contient ce qu'on règle à la main : la lumière, `DepartHeros`,
## `DepartRouteDuFort`, le portail de la mine et les habitants, rangés dans
## `Habitants/Toujours`, `Habitants/SiEteinte` et `Habitants/SiRallumee`. Un repère regarde vers −Z,
## comme un personnage. L'avant est −Z : on monte vers −Z.

const ETEINTE: String = "eteinte"
const RALLUMEE: String = "rallumee"
## Le donjon qui rallume la ville quand son boss est vaincu (voir `Partie.donjons_liberes`).
const DONJON_A_LIBERER: String = "Mine"

## Le visage de la ville au chargement.
@export_enum("eteinte", "rallumee") var etat: String = ETEINTE

## Mis à vrai par la mine quand on en ressort : on arrive alors devant l'entrée
## de la mine, tout en haut, et pas en bas de la ville.
static var vient_de_la_mine: bool = false
## Pour les outils d'essai : s'il n'est pas vide, il remplace `etat`.
static var etat_impose: String = ""

@onready var _navigation: NavigationRegion3D = $Navigation
@onready var _depart_heros: Marker3D = $DepartHeros
@onready var _retour_de_la_mine: Marker3D = $RetourDeLaMine
@onready var _ambiance: AmbianceBrumefer = $Ambiance


## La musique de la ville, selon son visage (demandée par `Sons`).
func musique() -> String:
	return "brumefer_rallumee" if etat == RALLUMEE else "brumefer_eteinte"


## Vrai quand le boss est vaincu (les habitants changent alors de réplique).
func est_sauvee() -> bool:
	return etat == RALLUMEE


# Avant que les habitants ne se préparent : on enlève ceux de l'autre visage.
func _enter_tree() -> void:
	if etat_impose != "":
		etat = etat_impose
	elif DONJON_A_LIBERER in Partie.donjons_liberes:
		etat = RALLUMEE
	var absents: Node = get_node_or_null(^"Habitants/SiEteinte" if etat == RALLUMEE else ^"Habitants/SiRallumee")
	if absents != null:
		absents.free()


func _ready() -> void:
	if vient_de_la_mine:
		vient_de_la_mine = false
		_depart_heros.transform = _retour_de_la_mine.transform
	_ambiance.regler(etat == RALLUMEE)
	# Tant que la carte n'est pas calculée, les habitants marchent tout droit.
	CirculationVille.carte_prete = false
	_navigation.bake_finished.connect(func() -> void: CirculationVille.carte_prete = true)
	_navigation.bake_navigation_mesh(true)

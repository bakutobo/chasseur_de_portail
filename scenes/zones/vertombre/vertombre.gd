extends Node3D
class_name Vertombre
## Vertombre : la ville de la forêt.
##
## Des bûcherons vivent au pied du Grand Chêne et dans ses branches. On avance
## vers −Z, de la porte de la ville jusqu'à la Roncière, l'arbre mort au fond :
##   - la rue basse (sol à 0) : la porte, les maisons, la scierie, l'escalier ;
##   - les hauteurs (8 à 10 m) : une plateforme autour du Grand Chêne, puis deux
##     autres arbres, reliés par des ponts de bois au-dessus du ravin ;
##   - la clairière (sol à 2), de l'autre côté du ravin : la Roncière.
##
## La ville a deux visages (`etat`), et son CHEMIN change avec eux :
##   - « etouffee » : c'est l'automne, les ronces ferment l'arche sous le Grand
##     Chêne, le pont de racines et tout le quartier ouest. Pour atteindre la
##     clairière, il faut monter et passer par les ponts ;
##   - « delivree » : les ronces sont mortes et la forêt a reverdi. La rue
##     traverse tout droit sous le Grand Chêne, et le quartier ouest est ouvert.
##     C'est le cas une fois le boss de la Roncière vaincu.
##
## Le décor vient de Blender (`assets/modeles/scripts_blender/vertombre.py`), où
## se trouvent toutes les mesures. Ce qui n'existe qu'avec un seul visage y porte
## un nom qui commence par `Etouffee_` ou `Delivree_`. La scène contient ce qu'on
## règle à la main : la lumière, `DepartHeros` et les habitants, rangés dans
## `Habitants/Toujours`, `Habitants/SiEtouffee` et `Habitants/SiDelivree`. Un
## repère regarde vers −Z, comme un personnage.

const ETOUFFEE: String = "etouffee"
const DELIVREE: String = "delivree"
## Le donjon qui délivre la ville quand son boss est vaincu (voir `Partie.donjons_liberes`).
const DONJON_A_LIBERER: String = "Ronciere"
## Le milieu du ravin (z) : de quel côté on remonte après une chute.
const MILIEU_DU_RAVIN: float = -31.0

## Le visage de la ville au chargement.
@export_enum("etouffee", "delivree") var etat: String = ETOUFFEE

## Mis à vrai par la Roncière quand on en ressort : on arrive alors devant elle.
static var vient_de_la_ronciere: bool = false
## Pour les outils d'essai : s'il n'est pas vide, il remplace `etat`.
static var etat_impose: String = ""

@onready var _navigation: NavigationRegion3D = $Navigation
@onready var _depart_heros: Marker3D = $DepartHeros
@onready var _retour_de_la_ronciere: Marker3D = $RetourDeLaRonciere
@onready var _ambiance: AmbianceVertombre = $Ambiance


## La musique de la ville, selon son visage (demandée par `Sons`).
func musique() -> String:
	return "vertombre_delivree" if etat == DELIVREE else "vertombre_etouffee"


## Vrai quand le boss est vaincu (les habitants changent alors de réplique).
func est_sauvee() -> bool:
	return etat == DELIVREE


# Avant que le décor et les habitants ne se préparent : on enlève ce qui
# n'existe qu'avec l'autre visage.
func _enter_tree() -> void:
	if etat_impose != "":
		etat = etat_impose
	elif DONJON_A_LIBERER in Partie.donjons_liberes:
		etat = DELIVREE
	var absents: Node = get_node_or_null(^"Habitants/SiEtouffee" if etat == DELIVREE else ^"Habitants/SiDelivree")
	if absents != null:
		absents.free()
	var autre_visage: String = "Etouffee_" if etat == DELIVREE else "Delivree_"
	for morceau: Node in $Navigation/Decor/Ville.get_children():
		if morceau.name.begins_with(autre_visage):
			morceau.free()


func _ready() -> void:
	if vient_de_la_ronciere:
		vient_de_la_ronciere = false
		_depart_heros.transform = _retour_de_la_ronciere.transform
	_ambiance.regler(etat == DELIVREE)
	# Tant que la carte n'est pas calculée, les habitants marchent tout droit.
	CirculationVille.carte_prete = false
	_navigation.bake_finished.connect(func() -> void: CirculationVille.carte_prete = true)
	_navigation.bake_navigation_mesh(true)


# Tomber dans le ravin ramène devant le Grand Chêne ou dans la clairière.
func _on_ravin_body_entered(corps: Node3D) -> void:
	if corps is Heros:
		var bord: Marker3D = $BordSud if corps.global_position.z > MILIEU_DU_RAVIN else $BordNord
		(corps as Heros).teleporter.call_deferred(bord.global_position, -bord.global_basis.z)

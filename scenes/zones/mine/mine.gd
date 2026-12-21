extends Node3D
class_name Mine
## Mine : la mine de Brumefer, un donjon qui s'enfonce dans la montagne.
##
## Cinq lieux, l'un sous l'autre :
##   1. l'entrée (sol à 0) : une halle de bois, le portail du retour ;
##   2. le puits (0 → −14) : des passerelles descendent le long des murs, autour
##      d'un grand vide, puis un pont le traverse. Quelques garde-corps sont
##      cassés : on peut tomber ;
##   3. la galerie noire (−14 → −20) : étroite, coudée, presque sans lumière ;
##   4. la grande veine (−20 → −23) : une caverne sur deux niveaux ;
##   5. la fonderie (−27) : la salle du boss, 30 m sur 30, quatre piliers.
##
## TOMBER DANS LE VIDE : la zone `Vide` attend au fond du puits. Le héros
## revient sur le repère de `RetoursAuBord` le plus proche du dernier endroit
## où il avait les pieds au sol. `Filet`, sous toute la mine, fait pareil au cas
## où il passerait à travers le décor.
##
## Le décor vient de Blender (`assets/modeles/scripts_blender/mine.py`), sa lumière
## de `AmbianceMine`. La fonderie attend son boss : `BossSol` (le milieu du sol),
## `BossApparition` et `SeuilDuBoss` sont prêts. L'avant est −Z.

## Le puits : la moitié de son côté, la moitié du vide, le milieu (en z).
const PUITS: float = 16.0
const VIDE: float = 11.5
const Z_PUITS: float = -46.0
const FOND_DU_PUITS: float = -34.0
## L'ouverture d'un garde-corps cassé.
const LARGEUR_BRECHE: float = 4.0

## La fonderie : son milieu, au sol, la moitié de son côté, et la distance des
## piliers à son milieu.
const FONDERIE: Vector3 = Vector3(24, -27, -182)
const DEMI_FONDERIE: float = 15.0
const ECART_DES_PILIERS: float = 8.0

# Le dernier endroit où le héros avait les pieds au sol.
var _dernier_sol: Vector3 = Vector3.ZERO

@onready var _navigation: NavigationRegion3D = $Navigation
@onready var _depart_heros: Marker3D = $DepartHeros
@onready var _retours_au_bord: Node3D = $RetoursAuBord


func _ready() -> void:
	_dernier_sol = _depart_heros.global_position
	_navigation.bake_navigation_mesh(true)


func _physics_process(_delta: float) -> void:
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if heros != null and heros.is_on_floor():
		_dernier_sol = heros.global_position


# Le héros est tombé : on le repose au bord, là où il marchait en dernier.
func _on_vide_body_entered(corps: Node3D) -> void:
	var heros: Heros = corps as Heros
	if heros == null:
		return
	var plus_proche: Marker3D = _depart_heros
	var distance: float = INF
	for repere: Marker3D in _retours_au_bord.get_children():
		var ecart: float = repere.global_position.distance_to(_dernier_sol)
		if ecart < distance:
			distance = ecart
			plus_proche = repere
	heros.teleporter.call_deferred(plus_proche.global_position, -plus_proche.global_basis.z)


# On ressort de la mine : Brumefer nous posera devant son entrée.
func _on_portail_du_retour_body_entered(_corps: Node3D) -> void:
	Brumefer.vient_de_la_mine = true

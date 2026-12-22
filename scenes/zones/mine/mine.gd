extends Node3D
class_name Mine
## Mine : la mine de Brumefer, en MAQUETTE GRISE (des blocs, aucune finition).
##
## Cinq lieux qui s'enfoncent dans la montagne :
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
## Pas encore d'ennemis : les repères de `Apparitions` disent où ils sortiront
## (`Puits_01`, `Veine_03`...), `BossApparition` et `SeuilDuBoss` serviront au
## boss. L'avant est −Z.

const COULEUR_LANTERNE: Color = Color(1.0, 0.72, 0.42)
const COULEUR_VEINE: Color = Color(0.45, 0.75, 1.0)
const COULEUR_FONTE: Color = Color(1.0, 0.42, 0.12)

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
	var blocs := BlocsGris.new($Navigation/Decor)
	_poser_l_entree(blocs)
	_poser_le_puits(blocs)
	_poser_la_galerie_noire(blocs)
	_poser_la_grande_veine(blocs)
	_poser_la_fonderie(blocs)
	_navigation.bake_navigation_mesh(true)


func _physics_process(_delta: float) -> void:
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if heros != null and heros.is_on_floor():
		_dernier_sol = heros.global_position


func _poser_l_entree(blocs: BlocsGris) -> void:
	blocs.salle("Entree", Vector3(-7, 0, -20), Vector3(7, 8, 10), {"nord": [[-3, 3, 0, 5]]})
	for z: float in [-15.0, -7.0, 1.0]:
		for sens: float in [-1.0, 1.0]:
			blocs.bloc_tourne("Etai", Vector3(sens * 6.4, 3.6, z), Vector3(0.8, 7.2, 0.8), Basis.IDENTITY, BlocsGris.GRIS_BOIS)
		blocs.bloc("Poutre", Vector3(-7, 7.2, z - 0.4), Vector3(7, 8, z + 0.4), BlocsGris.GRIS_BOIS)
		blocs.lampe(Vector3(0, 6.2, z), COULEUR_LANTERNE, 3.0, 13.0)
	blocs.bloc("Wagonnet", Vector3(3.6, 0, -12.5), Vector3(5.2, 1.4, -10), BlocsGris.GRIS_BOIS)
	blocs.bloc("Caisses", Vector3(-5.8, 0, -5), Vector3(-4.2, 1.5, -2.6), BlocsGris.GRIS_BOIS)
	blocs.couloir("PassageDuPuits", Vector3(0, 0, -21), Vector3(0, 0, -29), 6.0, 5.0)


# Le grand vide, carré. On longe trois murs en descendant (ouest, nord, est), on
# revient sous l'entrée, et le pont ramène au nord, vers la galerie noire.
func _poser_le_puits(blocs: BlocsGris) -> void:
	var bois: Color = BlocsGris.GRIS_BOIS
	var sud: float = Z_PUITS + PUITS
	var nord: float = Z_PUITS - PUITS
	var bord_sud: float = Z_PUITS + VIDE
	var bord_nord: float = Z_PUITS - VIDE
	var milieu: float = (PUITS + VIDE) / 2.0
	var largeur: float = PUITS - VIDE
	blocs.salle("Puits", Vector3(-PUITS, FOND_DU_PUITS, nord), Vector3(PUITS, 12, sud),
			{"sud": [[-3, 3, 0, 5]], "nord": [[-2.5, 2.5, -14, -9.5]]})
	# Les paliers.
	_palier(blocs, Vector3(-PUITS, 0, bord_sud), Vector3(6, 0, sud))
	_palier(blocs, Vector3(-PUITS, -4, nord), Vector3(-VIDE, -4, bord_nord))
	_palier(blocs, Vector3(VIDE, -8, nord), Vector3(PUITS, -8, bord_nord))
	_palier(blocs, Vector3(-3, -12, bord_sud), Vector3(PUITS, -12, sud))
	_palier(blocs, Vector3(-4, -14, nord), Vector3(4, -14, bord_nord))
	# Les passerelles en pente, et le pont.
	blocs.rampe("Passerelle", Vector3(-milieu, 0, bord_sud), Vector3(-milieu, -4, bord_nord), largeur, bois)
	blocs.rampe("Passerelle", Vector3(-VIDE, -4, Z_PUITS - milieu), Vector3(VIDE, -8, Z_PUITS - milieu), largeur, bois)
	blocs.rampe("Passerelle", Vector3(milieu, -8, bord_nord), Vector3(milieu, -12, bord_sud), largeur, bois)
	blocs.rampe("Pont", Vector3(0, -12, bord_sud), Vector3(0, -14, bord_nord), 4.0, bois)
	# Les garde-corps cassés le long du vide...
	_garde_corps_casse(blocs, Vector3(-VIDE - 0.15, 0, bord_sud), Vector3(-VIDE - 0.15, -4, bord_nord))
	# (au nord, la brèche est décalée : au milieu, on tomberait sur le pont)
	_garde_corps_casse(blocs, Vector3(-VIDE, -4, bord_nord - 0.15), Vector3(VIDE, -8, bord_nord - 0.15), 0.76)
	_garde_corps_casse(blocs, Vector3(VIDE + 0.15, -8, bord_nord), Vector3(VIDE + 0.15, -12, bord_sud))
	for x: float in [-1.85, 1.85]:
		_garde_corps_casse(blocs, Vector3(x, -12, bord_sud), Vector3(x, -14, bord_nord))
	# ... et ceux des paliers, entiers.
	for bouts: Array in [
			[Vector3(-VIDE, 0, bord_sud + 0.15), Vector3(6, 0, bord_sud + 0.15)],
			[Vector3(5.85, 0, bord_sud), Vector3(5.85, 0, sud)],
			[Vector3(-3, -12, bord_sud + 0.15), Vector3(-2, -12, bord_sud + 0.15)],
			[Vector3(2, -12, bord_sud + 0.15), Vector3(VIDE, -12, bord_sud + 0.15)],
			[Vector3(-2.85, -12, bord_sud), Vector3(-2.85, -12, sud)],
			[Vector3(-4, -14, bord_nord - 0.15), Vector3(-2, -14, bord_nord - 0.15)],
			[Vector3(2, -14, bord_nord - 0.15), Vector3(4, -14, bord_nord - 0.15)],
			[Vector3(-3.85, -14, nord), Vector3(-3.85, -14, bord_nord)],
			[Vector3(3.85, -14, nord), Vector3(3.85, -14, bord_nord)]]:
		blocs.garde_corps("GardeCorps", bouts[0], bouts[1])
	blocs.lampe(Vector3(0, 9, Z_PUITS), Color(0.7, 0.8, 1.0), 6.0, 34.0, true)
	for point: Vector3 in [Vector3(-14, 3.5, -32), Vector3(-14, -0.5, -59.5), Vector3(14, -4.5, -59.5),
			Vector3(14, -8.5, -32), Vector3(0, -10.5, -59.5), Vector3(0, -8.5, -32)]:
		blocs.lampe(point, COULEUR_LANTERNE, 3.0, 12.0)


# Un plancher à plat : `mini.y` et `maxi.y` sont la hauteur où l'on marche.
func _palier(blocs: BlocsGris, mini: Vector3, maxi: Vector3) -> void:
	blocs.bloc("Palier", mini + Vector3.DOWN * BlocsGris.EPAISSEUR_RAMPE, maxi, BlocsGris.GRIS_BOIS)


# Un garde-corps avec une brèche : on peut tomber par là. `ou` : à quel
# endroit entre `a` (0) et `b` (1).
func _garde_corps_casse(blocs: BlocsGris, a: Vector3, b: Vector3, ou: float = 0.5) -> void:
	var demi_breche: Vector3 = (b - a).normalized() * LARGEUR_BRECHE / 2.0
	blocs.garde_corps("GardeCorps", a, a.lerp(b, ou) - demi_breche)
	blocs.garde_corps("GardeCorps", a.lerp(b, ou) + demi_breche, b)


func _poser_la_galerie_noire(blocs: BlocsGris) -> void:
	blocs.couloir("Galerie", Vector3(0, -14, -63), Vector3(0, -16, -81), 5.0, 4.5)
	blocs.salle("Coude", Vector3(-4, -16, -90), Vector3(4, -11.5, -82),
			{"sud": [[-2.5, 2.5, -16, -11.5]], "est": [[-88.5, -83.5, -16, -11.5]]})
	blocs.couloir("Galerie", Vector3(5, -16, -86), Vector3(19, -18, -86), 5.0, 4.5)
	blocs.salle("Coude", Vector3(20, -18, -90), Vector3(28, -13.5, -82),
			{"ouest": [[-88.5, -83.5, -18, -13.5]], "nord": [[21.5, 26.5, -18, -13.5]]})
	blocs.couloir("Galerie", Vector3(24, -18, -91), Vector3(24, -20, -109), 5.0, 4.5)
	# Deux lueurs faibles, pour deviner les coudes. Le reste est noir.
	blocs.lampe(Vector3(0, -13, -86), COULEUR_LANTERNE, 0.9, 7.0)
	blocs.lampe(Vector3(24, -15, -86), COULEUR_LANTERNE, 0.9, 7.0)


func _poser_la_grande_veine(blocs: BlocsGris) -> void:
	blocs.salle("Veine", Vector3(4, -23, -150), Vector3(44, -6, -110),
			{"sud": [[21.5, 26.5, -20, -15.5]], "nord": [[21, 27, -23, -18]]})
	# Le niveau haut, et la rampe large qui en descend.
	blocs.bloc("VeineHaut", Vector3(4, -23, -122), Vector3(44, -20, -110), BlocsGris.GRIS_SOL)
	blocs.rampe("VeineRampe", Vector3(24, -20, -122), Vector3(24, -23, -131), 10.0)
	# La rampe est creuse dessous : on bouche ses côtés.
	for x: float in [19.0, 28.5]:
		blocs.bloc("VeineTalus", Vector3(x, -23, -127), Vector3(x + 0.5, -21.8, -122), BlocsGris.GRIS_ROCHE)
	# La veine elle-même : une traînée de minerai qui brille, en travers de la salle.
	blocs.bloc_tourne("Minerai", Vector3(24, -7.0, -138), Vector3(42, 1.6, 4), Basis(Vector3.UP, 0.35), COULEUR_VEINE, false, 1.6)
	blocs.bloc_tourne("Minerai", Vector3(43.6, -14, -133), Vector3(1.4, 18, 4), Basis(Vector3.RIGHT, 0.4), COULEUR_VEINE, false, 1.6)
	blocs.bloc_tourne("Minerai", Vector3(4.4, -14, -143), Vector3(1.4, 18, 4), Basis(Vector3.RIGHT, -0.3), COULEUR_VEINE, false, 1.6)
	# Des rochers pour couper les lignes de vue, loin des murs.
	for rocher: Array in [[Vector3(12, -20.5, -138), 4.0], [Vector3(35, -20.5, -140), 5.0], [Vector3(14, -17.5, -116), 3.0]]:
		blocs.bloc_tourne("Rocher", rocher[0], Vector3(rocher[1], 5.0, rocher[1]), Basis(Vector3.UP, 0.5), BlocsGris.GRIS_ROCHE)
	for point: Vector3 in [Vector3(12, -12, -140), Vector3(38, -12, -134), Vector3(24, -11, -118)]:
		blocs.lampe(point, COULEUR_VEINE, 4.0, 24.0)
	blocs.lampe(Vector3(24, -17, -146), COULEUR_LANTERNE, 3.0, 12.0)
	blocs.couloir("DescenteFonderie", Vector3(24, -23, -151), Vector3(24, -27, -166), 6.0, 5.0)
	blocs.lampe(Vector3(24, -21, -158), COULEUR_FONTE, 2.0, 10.0)


func _poser_la_fonderie(blocs: BlocsGris) -> void:
	var demi: float = DEMI_FONDERIE
	blocs.salle("Fonderie", FONDERIE + Vector3(-demi, 0, -demi), FONDERIE + Vector3(demi, 13, demi),
			{"sud": [[21, 27, -27, -22]]})
	for x: float in [-ECART_DES_PILIERS, ECART_DES_PILIERS]:
		for z: float in [-ECART_DES_PILIERS, ECART_DES_PILIERS]:
			blocs.bloc_tourne("Pilier", FONDERIE + Vector3(x, 6.5, z), Vector3(2.2, 13, 2.2), Basis.IDENTITY)
	# Le haut fourneau, au fond, et deux coulées de fonte dans les murs.
	blocs.bloc("HautFourneau", FONDERIE + Vector3(-5, 0, -demi), FONDERIE + Vector3(5, 10, -demi + 2.5), BlocsGris.GRIS_ROCHE)
	blocs.bloc_tourne("Fonte", FONDERIE + Vector3(0, 2.4, -demi + 2.5), Vector3(4, 3.4, 0.3), Basis.IDENTITY, COULEUR_FONTE, false, 3.0)
	for sens: float in [-1.0, 1.0]:
		blocs.bloc_tourne("Fonte", FONDERIE + Vector3(sens * demi, 5, 0), Vector3(0.4, 10, 2.0), Basis.IDENTITY, COULEUR_FONTE, false, 3.0)
		blocs.lampe(FONDERIE + Vector3(sens * 12.5, 4, 0), COULEUR_FONTE, 4.0, 18.0)
	blocs.lampe(FONDERIE + Vector3(0, 5, -9), COULEUR_FONTE, 5.0, 22.0, true)
	blocs.lampe(FONDERIE + Vector3(0, 10, 6), COULEUR_LANTERNE, 3.0, 22.0)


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

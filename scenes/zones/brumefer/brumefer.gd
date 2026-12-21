extends Node3D
class_name Brumefer
## Brumefer : la ville minière, en MAQUETTE GRISE (des blocs, aucune finition).
##
## Une rue monte tout droit vers la mine, par trois terrasses :
##   - la terrasse basse (sol à 0) : l'arrivée, les maisons, les potions ;
##   - la terrasse de la forge (sol à 5) : la grande forge, le puits, et sur le
##     côté est, la route du futur fort, fermée ;
##   - la terrasse de la mine (sol à 10) : les entrepôts et l'entrée de la mine.
## La forge borde la rue sans la barrer : dès l'arrivée, on voit la mine.
##
## La scène contient ce qu'on règle à la main : la lumière, `DepartHeros`, les
## repères vides (`Forgeron`, `MarchandPotions`, `Habitante`,
## `DepartRouteDuFort`) et le portail de la mine. Un repère regarde vers −Z,
## comme un personnage. Ce script pose les blocs et calcule le navmesh.
## L'avant est −Z : on monte vers −Z.

const HAUT_FORGE: float = 5.0
const HAUT_MINE: float = 10.0
const LARGEUR_ESCALIER: float = 10.0
## La demi-largeur de la ville, et le fond (sous tout le reste).
const BORD: float = 24.0
const FOND: float = -4.0

const COULEUR_FEU: Color = Color(1.0, 0.55, 0.22)

## Mis à vrai par la mine quand on en ressort : on arrive alors devant l'entrée
## de la mine, tout en haut, et pas en bas de la ville.
static var vient_de_la_mine: bool = false

@onready var _navigation: NavigationRegion3D = $Navigation
@onready var _depart_heros: Marker3D = $DepartHeros
@onready var _retour_de_la_mine: Marker3D = $RetourDeLaMine


func _ready() -> void:
	if vient_de_la_mine:
		vient_de_la_mine = false
		_depart_heros.transform = _retour_de_la_mine.transform
	var blocs := BlocsGris.new($Navigation/Decor)
	_poser_les_terrasses(blocs)
	_poser_les_falaises(blocs)
	_poser_les_maisons(blocs)
	_poser_la_forge(blocs)
	_poser_la_route_du_fort(blocs)
	_poser_l_entree_de_la_mine(blocs)
	_navigation.bake_navigation_mesh(true)


func _poser_les_terrasses(blocs: BlocsGris) -> void:
	var demi: float = LARGEUR_ESCALIER / 2.0
	blocs.bloc("TerrasseBasse", Vector3(-BORD, FOND, 10), Vector3(BORD, 0, 62), BlocsGris.GRIS_SOL)
	blocs.bloc("TerrasseForge", Vector3(-BORD, FOND, -38), Vector3(BORD, HAUT_FORGE, 10), BlocsGris.GRIS_SOL)
	blocs.bloc("TerrasseMine", Vector3(-BORD, FOND, -80), Vector3(BORD, HAUT_MINE, -38), BlocsGris.GRIS_SOL)
	# Les deux escaliers de la rue, entre deux murets en pente.
	for volee: Array in [[Vector3(0, 0, 22), Vector3(0, HAUT_FORGE, 10)],
			[Vector3(0, HAUT_FORGE, -26), Vector3(0, HAUT_MINE, -38)]]:
		var bas: Vector3 = volee[0]
		var haut: Vector3 = volee[1]
		blocs.escalier("Escalier", bas, haut, LARGEUR_ESCALIER, bas.y)
		for sens: float in [-1.0, 1.0]:
			var cote := Vector3(sens * (demi + 0.15), 0, 0)
			blocs.garde_corps("MuretEscalier", bas + cote, haut + cote, BlocsGris.GRIS_MUR)
			blocs.garde_corps("MuretTerrasse", Vector3(sens * demi, haut.y, haut.z - 0.15),
					Vector3(sens * BORD, haut.y, haut.z - 0.15), BlocsGris.GRIS_MUR)


# La ville est au fond d'une gorge : des falaises des deux côtés, de plus en
# plus hautes vers la mine, et une porte fermée derrière l'arrivée.
func _poser_les_falaises(blocs: BlocsGris) -> void:
	var roche: Color = BlocsGris.GRIS_ROCHE
	blocs.bloc("Falaise", Vector3(-36, FOND, 10), Vector3(-BORD, 14, 62), roche)
	blocs.bloc("Falaise", Vector3(-38, FOND, -38), Vector3(-BORD, 20, 10), roche)
	blocs.bloc("Falaise", Vector3(-40, FOND, -84), Vector3(-BORD, 30, -38), roche)
	blocs.bloc("Falaise", Vector3(BORD, FOND, 10), Vector3(36, 12, 62), roche)
	blocs.mur_perce("Falaise", Vector3(BORD, FOND, -38), Vector3(42, 18, 10), [[-21, -13, HAUT_FORGE, 18]], roche)
	blocs.bloc("Falaise", Vector3(BORD, FOND, -84), Vector3(40, 28, -38), roche)
	# La porte de la ville, fermée, derrière le héros qui arrive.
	blocs.bloc("MurPorte", Vector3(-36, FOND, 60), Vector3(36, 8, 63), BlocsGris.GRIS_MUR)
	blocs.bloc("Porte", Vector3(-3, 0, 59.6), Vector3(3, 6, 60), BlocsGris.GRIS_BOIS)
	for x: float in [-6.5, 3.5]:
		blocs.bloc("TourPorte", Vector3(x, 0, 58), Vector3(x + 3, 12, 60), BlocsGris.GRIS_MUR)
	# Les montagnes, au loin : seulement un dessin.
	for sommet: Array in [[Vector3(-70, 10, -120), 70.0], [Vector3(20, 14, -150), 90.0], [Vector3(85, 5, -90), 70.0],
			[Vector3(-95, 0, -20), 60.0], [Vector3(95, 0, 20), 60.0]]:
		blocs.bloc_tourne("Lointain", sommet[0], Vector3.ONE * float(sommet[1]),
				Basis.from_euler(Vector3(0.7, 0.6, 0.5)), roche, false)


func _poser_les_maisons(blocs: BlocsGris) -> void:
	# Terrasse basse : deux maisons de chaque côté de la rue.
	_maison(blocs, Vector3(-BORD, 0, 42), Vector3(-9, 6, 54))
	_maison(blocs, Vector3(-BORD, 0, 28), Vector3(-10, 5, 38))
	_maison(blocs, Vector3(10, 0, 44), Vector3(BORD, 5, 55))
	_maison(blocs, Vector3(12, 0, 28), Vector3(BORD, 6, 40))
	# L'étal des potions, devant la maison de droite.
	blocs.bloc("EtalPotions", Vector3(8.2, 0, 32), Vector3(9.2, 1.1, 36), BlocsGris.GRIS_BOIS)
	blocs.bloc("AuventPotions", Vector3(7.8, 2.9, 31.5), Vector3(12, 3.1, 36.5), BlocsGris.GRIS_BOIS)
	blocs.pancarte("Potions", Vector3(9.5, 4.0, 34))
	# Terrasse de la forge : deux maisons à droite, le puits du village.
	_maison(blocs, Vector3(12, HAUT_FORGE, -6), Vector3(BORD, HAUT_FORGE + 6, 6))
	_maison(blocs, Vector3(11, HAUT_FORGE, -35), Vector3(BORD, HAUT_FORGE + 5, -24))
	blocs.cylindre("PuitsDuVillage", Vector3(8.5, HAUT_FORGE, -10), 1.3, 0.9)
	# Terrasse de la mine : l'entrepôt et la salle des treuils.
	_maison(blocs, Vector3(-BORD, HAUT_MINE, -58), Vector3(-11, HAUT_MINE + 7, -44))
	_maison(blocs, Vector3(12, HAUT_MINE, -56), Vector3(BORD, HAUT_MINE + 6, -45))


# Un volume de maison : les murs et un toit dont le faîte suit la rue.
func _maison(blocs: BlocsGris, mini: Vector3, maxi: Vector3) -> void:
	blocs.bloc("Maison", mini, maxi)
	blocs.toit("Toit", Vector3(mini.x - 0.5, maxi.y, mini.z - 0.5), Vector3(maxi.x + 0.5, maxi.y + 3.5, maxi.z + 0.5))


# La grande forge : une halle ouverte sur la rue, un four, une cheminée.
func _poser_la_forge(blocs: BlocsGris) -> void:
	var sol: float = HAUT_FORGE
	var haut: float = sol + 8.0
	blocs.bloc("ForgeFond", Vector3(-BORD, sol, -20), Vector3(-22, haut, 2))
	blocs.bloc("ForgeMur", Vector3(-22, sol, 1), Vector3(-8, haut, 2))
	blocs.bloc("ForgeMur", Vector3(-22, sol, -20), Vector3(-8, haut, -19))
	for z: float in [-13.3, -5.7]:
		blocs.bloc("ForgePilier", Vector3(-9, sol, z - 0.5), Vector3(-8, haut, z + 0.5))
	blocs.toit("ForgeToit", Vector3(-24.5, haut, -20.8), Vector3(-7, haut + 5.0, 2.8))
	blocs.bloc("ForgeFour", Vector3(-22, sol, -12.5), Vector3(-18, sol + 4.5, -6.5), BlocsGris.GRIS_ROCHE)
	blocs.bloc_tourne("ForgeFeu", Vector3(-17.95, sol + 1.5, -9.5), Vector3(0.2, 1.8, 3.0), Basis.IDENTITY,
			COULEUR_FEU, false, 3.0)
	blocs.bloc("ForgeCheminee", Vector3(-22, haut, -11.5), Vector3(-18, sol + 20.0, -7.5), BlocsGris.GRIS_ROCHE)
	blocs.bloc("Enclume", Vector3(-14.4, sol, -9.9), Vector3(-13.6, sol + 0.9, -8.9), BlocsGris.GRIS_ROCHE)
	blocs.lampe(Vector3(-15.5, sol + 3.0, -9.5), COULEUR_FEU, 5.0, 16.0, true)
	blocs.pancarte("La grande forge", Vector3(-7.5, sol + 6.5, -9.5))


# La route du futur fort : elle part vers l'est, barrée après quelques mètres.
func _poser_la_route_du_fort(blocs: BlocsGris) -> void:
	var sol: float = HAUT_FORGE
	blocs.bloc("RouteDuFort", Vector3(42, FOND, -21), Vector3(56, sol, -13), BlocsGris.GRIS_SOL)
	for z: float in [-20.0, -18.0, -16.0, -14.0]:
		blocs.bloc("Barriere", Vector3(33, sol, z - 0.6), Vector3(33.6, sol + 4.5, z + 0.6), BlocsGris.GRIS_BOIS)
	for y: float in [1.2, 3.2]:
		blocs.bloc("Barriere", Vector3(32.8, sol + y, -21), Vector3(33.8, sol + y + 0.5, -13), BlocsGris.GRIS_BOIS)
	blocs.pancarte("Route du fort (fermée)", Vector3(31, sol + 5.5, -17))


# L'entrée de la mine : une grande bouche éclairée dans la falaise, sous un
# chevalement (la tour qui porte la roue du puits). On la voit depuis l'arrivée.
func _poser_l_entree_de_la_mine(blocs: BlocsGris) -> void:
	var sol: float = HAUT_MINE
	var roche: Color = BlocsGris.GRIS_ROCHE
	blocs.mur_perce("FalaiseMine", Vector3(-BORD, sol, -76), Vector3(BORD, 32, -64), [[-6, 6, sol, sol + 12]], roche)
	blocs.bloc("FondDuTunnel", Vector3(-BORD, sol, -84), Vector3(BORD, 32, -76), roche)
	# Le cadre de bois, puis un passage plus étroit autour du portail.
	for sens: float in [-1.0, 1.0]:
		blocs.bloc_tourne("CadreMine", Vector3(sens * 6.6, sol + 6.4, -63.6), Vector3(1.2, 12.8, 1.2),
				Basis.IDENTITY, BlocsGris.GRIS_CLAIR)
		blocs.bloc_tourne("Etai", Vector3(sens * 4.0, sol + 6.0, -70), Vector3(4.0, 12.0, 1.0),
				Basis.IDENTITY, BlocsGris.GRIS_BOIS)
		blocs.bloc_tourne("LanterneMine", Vector3(sens * 8.4, sol + 7.0, -63.4), Vector3(1.2, 1.8, 1.2),
				Basis.IDENTITY, COULEUR_FEU, false, 4.0)
		blocs.lampe(Vector3(sens * 7.0, sol + 6.5, -61.5), COULEUR_FEU, 6.0, 20.0)
	blocs.bloc("CadreMine", Vector3(-8, sol + 12.8, -64.2), Vector3(8, sol + 14.2, -63.0), BlocsGris.GRIS_CLAIR)
	# Les rails et deux wagonnets.
	for x: float in [-0.7, 0.6]:
		blocs.bloc("Details_Rail", Vector3(x, sol, -76), Vector3(x + 0.1, sol + 0.06, -42), roche, false)
	for z: float in [-56.0, -52.5]:
		blocs.bloc("Wagonnet", Vector3(5.5, sol, z), Vector3(7.1, sol + 1.4, z + 2.4), BlocsGris.GRIS_BOIS)
	# Le chevalement, en haut de la falaise.
	for x: float in [-3.2, 3.2]:
		for z: float in [-74.0, -67.0]:
			blocs.bloc_tourne("Chevalement", Vector3(x, 39, z), Vector3(0.9, 15, 0.9),
					Basis(Vector3.BACK, x * 0.03), BlocsGris.GRIS_BOIS, false)
	blocs.bloc("Chevalement", Vector3(-4, 45.5, -75), Vector3(4, 46.5, -66), BlocsGris.GRIS_BOIS, false)
	blocs.cylindre("RoueDuPuits", Vector3(0, 49.5, -65.7), 3.2, 0.6, BlocsGris.GRIS_BOIS,
			Basis(Vector3.RIGHT, -PI / 2.0), false)

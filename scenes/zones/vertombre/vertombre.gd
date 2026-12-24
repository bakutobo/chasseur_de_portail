extends Node3D
class_name Vertombre
## Vertombre : la ville de la forêt, en MAQUETTE GRISE (des blocs, aucune finition).
##
## Des bûcherons vivent au pied du Grand Chêne et dans ses branches. On avance
## vers −Z, de la porte de la ville jusqu'à la Roncière, l'arbre mort au fond :
##   - la rue basse (sol à 0) : la porte, les maisons, la scierie, l'escalier ;
##   - les hauteurs (8 à 10 m) : une plateforme autour du Grand Chêne, puis deux
##     autres arbres, reliés par des ponts de bois au-dessus du ravin ;
##   - la clairière (sol à 2), de l'autre côté du ravin : la Roncière.
##
## La ville a deux visages (`etat`), et son CHEMIN change avec eux :
##   - « etouffee » : les ronces ferment l'arche sous le Grand Chêne, le pont de
##     racines et tout le quartier ouest. Pour atteindre la clairière, il faut
##     monter et passer par les ponts ;
##   - « delivree » : les ronces sont mortes. La rue traverse tout droit sous le
##     Grand Chêne, et le quartier ouest est ouvert. C'est le cas une fois le
##     boss de la Roncière vaincu.
##
## La scène contient ce qu'on règle à la main : la lumière, `DepartHeros`, la
## porte de la ville et les repères des futurs habitants. Ce script pose les
## blocs et calcule le navmesh. Un repère regarde vers −Z, comme un personnage.

const ETOUFFEE: String = "etouffee"
const DELIVREE: String = "delivree"
## Le donjon qui délivre la ville quand son boss est vaincu (voir `Partie.donjons_liberes`).
const DONJON_A_LIBERER: String = "Ronciere"

# --- Le plan ------------------------------------------------------------------
const OUEST: float = -44.0
const EST: float = 50.0
const SUD: float = 60.0
const NORD: float = -92.0
const FOND: float = -10.0
const SOL_CLAIRIERE: float = 2.0
## Le ravin coupe la ville d'ouest en est, entre ces deux z.
const RAVIN_SUD: float = -26.0
const RAVIN_NORD: float = -36.0

## Les arbres habités : le milieu de leur plateforme, le rayon du tronc, celui du bord.
const CHENE := Vector3(4, 9, -8)
const CHENE_TRONC: float = 9.0
const CHENE_BORD: float = 13.5
const ARBRE_OUEST := Vector3(-30, 9.5, 0)
const ARBRE_EST := Vector3(36, 10, -16)
const ARBRE_NORD := Vector3(28, 8, -52)
const ARBRE_TRONC: float = 4.3
const ARBRE_BORD: float = 8.5
## L'arche sous le Grand Chêne : son milieu en x, sa demi-largeur, sa hauteur.
const ARCHE_X: float = 4.0
const ARCHE_DEMI: float = 3.5
const ARCHE_HAUT: float = 7.6
## La Roncière, l'arbre mort du donjon.
const RONCIERE := Vector3(-24, SOL_CLAIRIERE, -80)
const RONCIERE_TRONC: float = 11.0

const ECORCE: Color = Color(0.4, 0.36, 0.32)
const ECORCE_MORTE: Color = Color(0.5, 0.5, 0.5)
const RONCE: Color = Color(0.16, 0.12, 0.14)
const FEUILLAGE_D_AUTOMNE: Color = Color(0.5, 0.34, 0.2)
const FEUILLAGE_VERT: Color = Color(0.32, 0.42, 0.22)
const EAU: Color = Color(0.22, 0.32, 0.36)
const LUEUR_DU_DONJON: Color = Color(0.55, 0.75, 0.35)
const HASARD: int = 2026

## Le visage de la ville au chargement.
@export_enum("etouffee", "delivree") var etat: String = ETOUFFEE

## Mis à vrai par la Roncière quand on en ressort : on arrive alors devant elle.
static var vient_de_la_ronciere: bool = false
## Pour les outils d'essai : s'il n'est pas vide, il remplace `etat`.
static var etat_impose: String = ""

var _hasard := RandomNumberGenerator.new()

@onready var _navigation: NavigationRegion3D = $Navigation
@onready var _depart_heros: Marker3D = $DepartHeros
@onready var _retour_de_la_ronciere: Marker3D = $RetourDeLaRonciere


func _ready() -> void:
	if etat_impose != "":
		etat = etat_impose
	elif DONJON_A_LIBERER in Partie.donjons_liberes:
		etat = DELIVREE
	if vient_de_la_ronciere:
		vient_de_la_ronciere = false
		_depart_heros.transform = _retour_de_la_ronciere.transform
	_hasard.seed = HASARD
	var blocs := BlocsGris.new($Navigation/Decor)
	_poser_le_sol(blocs)
	_poser_la_foret(blocs)
	_poser_le_grand_chene(blocs)
	_poser_les_hauteurs(blocs)
	_poser_la_rue(blocs)
	_poser_le_quartier_ouest(blocs)
	_poser_la_clairiere(blocs)
	if etat == ETOUFFEE:
		_poser_les_ronces(blocs)
	_navigation.bake_navigation_mesh(true)


func _poser_le_sol(blocs: BlocsGris) -> void:
	var sol: Color = BlocsGris.GRIS_SOL
	blocs.bloc("Sol", Vector3(OUEST, FOND - 2, RAVIN_SUD), Vector3(EST, 0, SUD + 6), sol)
	blocs.bloc("Sol", Vector3(OUEST, FOND - 2, NORD), Vector3(EST, SOL_CLAIRIERE, RAVIN_NORD), sol)
	blocs.bloc("FondDuRavin", Vector3(OUEST, FOND - 2, RAVIN_NORD), Vector3(EST, FOND, RAVIN_SUD), BlocsGris.GRIS_ROCHE)
	blocs.bloc("Eau", Vector3(OUEST, FOND, RAVIN_NORD), Vector3(EST, FOND + 1.0, RAVIN_SUD), EAU, false)
	# Le pont de racines, dans l'axe de l'arche, et les garde-corps du ravin.
	var demi: float = ARCHE_DEMI - 0.5
	blocs.rampe("PontDeRacines", Vector3(ARCHE_X, 0, RAVIN_SUD), Vector3(ARCHE_X, SOL_CLAIRIERE, RAVIN_NORD), demi * 2.0 + 2.0, ECORCE)
	for sens: float in [-1.0, 1.0]:
		var x: float = ARCHE_X + sens * (demi + 0.9)
		blocs.tube("RacineDuPont", [Vector3(x + sens * 2.0, -1.5, -18), Vector3(x + sens * 0.4, 0.5, -25), Vector3(x, 1.7, -31),
				Vector3(x + sens * 0.4, 2.4, -37), Vector3(x + sens * 3.0, 1.0, -43)], [1.8, 1.1, 0.9, 1.0, 0.5], ECORCE)
		blocs.tube("RacineDuPont", [Vector3(x - sens, -2.6, -24), Vector3(x - sens * 1.5, -1.0, -31), Vector3(x - sens, -0.6, -38)],
				[1.6, 0.9, 1.3], ECORCE)
		var bout: float = OUEST if sens < 0.0 else EST
		blocs.garde_corps("GardeCorps", Vector3(x, 0, RAVIN_SUD + 0.4), Vector3(bout, 0, RAVIN_SUD + 0.4))
		blocs.garde_corps("GardeCorps", Vector3(x, SOL_CLAIRIERE, RAVIN_NORD - 0.4), Vector3(bout, SOL_CLAIRIERE, RAVIN_NORD - 0.4))


# Autour de la ville : des talus trop hauts pour les franchir, puis la forêt,
# des troncs géants qu'on ne fait que voir.
func _poser_la_foret(blocs: BlocsGris) -> void:
	var terre: Color = BlocsGris.GRIS_ROCHE
	blocs.bloc("Talus", Vector3(OUEST - 14, FOND, NORD - 14), Vector3(OUEST, 7, SUD + 6), terre)
	blocs.bloc("Talus", Vector3(EST, FOND, NORD - 14), Vector3(EST + 14, 7, SUD + 6), terre)
	blocs.bloc("Talus", Vector3(OUEST, FOND, NORD - 14), Vector3(EST, 10, NORD), terre)
	# Des blocs penchés cassent la ligne droite des talus.
	for z: float in range(-88, 60, 11):
		for x: float in [OUEST - 1.0, EST + 1.0]:
			blocs.bloc_tourne("Rocher", Vector3(x, _hasard.randf_range(1, 5), z), Vector3(6, 9, 9),
					Basis.from_euler(Vector3(_hasard.randf() * 0.5, _hasard.randf() * TAU, _hasard.randf() * 0.5)), terre)
	var feuilles: Color = FEUILLAGE_D_AUTOMNE if etat == ETOUFFEE else FEUILLAGE_VERT
	for i: int in 110:
		var place := Vector3(_hasard.randf_range(-105, 110), 0, _hasard.randf_range(-160, 105))
		if place.x > OUEST - 5.0 and place.x < EST + 5.0 and place.z > NORD - 5.0 and place.z < SUD + 8.0:
			continue
		var rayon: float = _hasard.randf_range(1.4, 3.6)
		var haut: float = _hasard.randf_range(38, 58)
		var penche := Vector3(_hasard.randf_range(-4, 4), 0, _hasard.randf_range(-4, 4))
		blocs.tube("Lointain_Tronc", [place + Vector3.UP * 2.0, place + Vector3.UP * 9.0, place + penche + Vector3.UP * haut],
				[rayon * 1.7, rayon, rayon * 0.6], ECORCE, false)
		_feuillage(blocs, "Lointain_Feuillage", place + penche + Vector3.UP * haut, _hasard.randf_range(14, 24), feuilles)


# Le Grand Chêne : deux piles de bois de chaque côté de l'arche, puis le tronc,
# les grosses racines qui dessinent la rue, et les branches maîtresses.
func _poser_le_grand_chene(blocs: BlocsGris) -> void:
	var pied := Vector3(CHENE.x, 0, CHENE.z)
	for sens: float in [-1.0, 1.0]:
		var contour: PackedVector2Array = [Vector2(ARCHE_X + sens * ARCHE_DEMI, pied.z + CHENE_TRONC * 0.9)]
		for i: int in 9:
			var angle: float = lerpf(1.15, -1.15, i / 8.0)
			contour.append(Vector2(pied.x + sens * cos(angle) * (CHENE_TRONC + 0.6), pied.z + sin(angle) * (CHENE_TRONC + 0.6)))
		contour.append(Vector2(ARCHE_X + sens * ARCHE_DEMI, pied.z - CHENE_TRONC * 0.9))
		blocs.prisme("PileDuChene", contour, FOND, ARCHE_HAUT + 1.0, ECORCE)
		# Deux racines font l'arche, devant et derrière.
		for bout: float in [-1.0, 1.0]:
			var z: float = pied.z + bout * (CHENE_TRONC * 0.9 + 0.3)
			blocs.tube("RacineDeLArche", [Vector3(ARCHE_X, ARCHE_HAUT + 1.3, z), Vector3(ARCHE_X + sens * 2.9, ARCHE_HAUT + 0.2, z),
					Vector3(ARCHE_X + sens * 4.6, 4.0, z + bout * 0.6), Vector3(ARCHE_X + sens * 6.4, -0.5, z + bout * 2.2)],
					[1.4, 1.4, 1.3, 1.9], ECORCE)
	blocs.bloc("DessusDeLArche", Vector3(ARCHE_X - ARCHE_DEMI, ARCHE_HAUT, pied.z - 8.4), Vector3(ARCHE_X + ARCHE_DEMI, ARCHE_HAUT + 1.0, pied.z + 8.4), ECORCE)
	blocs.tube("TroncDuChene", [pied + Vector3.UP * (ARCHE_HAUT + 0.6), pied + Vector3.UP * 18.0, pied + Vector3(-1, 34, 1), pied + Vector3(1, 52, -1)],
			[CHENE_TRONC + 0.4, CHENE_TRONC - 0.6, 7.4, 5.0], ECORCE)
	# Les racines : celle de l'ouest borde la rue, celle de l'est enjambe le passage.
	blocs.tube("Racine", [Vector3(-3, 6.5, -3), Vector3(-9, 5.0, 6), Vector3(-12, 2.8, 16), Vector3(-11, 0.9, 25), Vector3(-12, -1.2, 31)], [3.0, 2.6, 2.2, 1.6, 0.7], ECORCE)
	blocs.tube("Racine", [Vector3(10, 6.0, -1), Vector3(13, 4.0, 6), Vector3(14, 1.8, 14), Vector3(13.4, -0.9, 23)], [2.4, 1.9, 1.5, 0.7], ECORCE)
	blocs.tube("Racine", [Vector3(11, 5.0, -12), Vector3(18, 6.2, -16), Vector3(24, 4.0, -19), Vector3(27, -0.6, -21)], [2.0, 1.2, 1.1, 1.1], ECORCE)
	blocs.tube("Racine", [Vector3(-4, 6.0, -11), Vector3(-10, 3.6, -15), Vector3(-15, 0.5, -20), Vector3(-17, -5, -26.5), Vector3(-17, -10, -29)], [2.6, 2.0, 1.6, 1.3, 0.8], ECORCE)
	blocs.tube("Racine", [Vector3(9, -2.0, -19), Vector3(13, -2.0, -24), Vector3(16, -4, -27.5), Vector3(15, -10, -30)], [2.0, 1.6, 1.3, 0.8], ECORCE)
	var feuilles: Color = FEUILLAGE_D_AUTOMNE if etat == ETOUFFEE else FEUILLAGE_VERT
	for i: int in 7:
		var angle: float = TAU * i / 7.0 + 0.3
		var vers := Vector3(cos(angle), 0, sin(angle))
		var bas: Vector3 = pied + Vector3.UP * (27.0 + 3.0 * (i % 3)) + vers * 5.0
		blocs.tube("Branche", [bas, bas + vers * 10.0 + Vector3.UP * 4.0, bas + vers * 21.0 + Vector3.UP * 10.0], [2.4, 1.5, 0.6], ECORCE, false)
		_feuillage(blocs, "Feuillage", bas + vers * 21.0 + Vector3.UP * 13.0, 18.0, feuilles)
	_feuillage(blocs, "Feuillage", pied + Vector3.UP * 56.0, 36.0, feuilles)


func _poser_les_hauteurs(blocs: BlocsGris) -> void:
	# L'escalier monte à droite de la rue, en deux volées, jusqu'à un palier.
	blocs.escalier("Escalier", Vector3(20, 0, 28), Vector3(20, 4.5, 17.2), 4.0, 0.0)
	blocs.bloc("PalierEscalier", Vector3(18, 0, 13.2), Vector3(22, 4.5, 17.2))
	blocs.escalier("Escalier", Vector3(20, 4.5, 13.2), Vector3(20, 9, 2.4), 4.0, 0.0)
	for x: float in [17.85, 22.15]:
		blocs.garde_corps("GardeCorps", Vector3(x, 0, 28), Vector3(x, 4.5, 17.2))
		blocs.garde_corps("GardeCorps", Vector3(x, 4.5, 17.2), Vector3(x, 4.5, 13.2))
		blocs.garde_corps("GardeCorps", Vector3(x, 4.5, 13.2), Vector3(x, 9, 2.4))
	var haut: float = CHENE.y
	blocs.bloc("Palier", Vector3(12, haut - 0.5, -4), Vector3(26, haut, 2.4), BlocsGris.GRIS_BOIS)
	for pilier: Vector3 in [Vector3(25, 0, 1.4), Vector3(25, 0, -3), Vector3(16, 0, 1.4)]:
		blocs.cylindre("Pilier", pilier, 0.4, haut - 0.5, BlocsGris.GRIS_BOIS)
	blocs.garde_corps("GardeCorps", Vector3(22.2, haut, 2.25), Vector3(26, haut, 2.25))
	blocs.garde_corps("GardeCorps", Vector3(25.85, haut, 2.4), Vector3(25.85, haut, -4))
	blocs.garde_corps("GardeCorps", Vector3(17.3, haut, -3.85), Vector3(26, haut, -3.85))
	blocs.garde_corps("GardeCorps", Vector3(12.8, haut, 2.25), Vector3(17.8, haut, 2.25))

	# La plateforme du Grand Chêne, ouverte sur le palier, les deux ponts et l'auberge.
	var ouest := Vector3(-9.3, haut, -5.5)
	var est := Vector3(17.2, haut, -10.0)
	blocs.anneau("Plateforme", CHENE, CHENE_TRONC - 0.8, CHENE_BORD, [[Vector3(16.6, 0, -3.2), 3.0], [Vector3(15.6, 0, -1.2), 3.2],
			[Vector3(14, 0, 0.9), 3.2], [Vector3(12.6, 0, 2.2), 2.2], [est, 3.0], [Vector3(-3.4, 0, -19.2), 7.0]]
			+ ([[ouest, 3.0]] if etat == DELIVREE else []))
	# L'auberge, sur une terrasse au-dessus du ravin : on y voit la Roncière.
	blocs.bloc("TerrasseAuberge", Vector3(-13, haut - 0.5, -30), Vector3(-1, haut, -17), BlocsGris.GRIS_BOIS)
	_maison(blocs, Vector3(-12.4, haut, -28), Vector3(-6.4, haut + 4, -18.5))
	blocs.garde_corps("GardeCorps", Vector3(-13, haut, -29.85), Vector3(-1, haut, -29.85))
	blocs.garde_corps("GardeCorps", Vector3(-1.15, haut, -20.6), Vector3(-1.15, haut, -30))
	blocs.garde_corps("GardeCorps", Vector3(-12.85, haut, -17), Vector3(-12.85, haut, -30))
	blocs.garde_corps("GardeCorps", Vector3(-13, haut, -17.15), Vector3(-6.2, haut, -17.15))
	for pilier: Array in [[Vector3(-12.4, FOND, -29.4), Vector3(-11, haut - 0.4, -29)], [Vector3(-3, FOND, -29.4), Vector3(-2, haut - 0.4, -29)],
			[Vector3(-12, 0, -21), Vector3(-12, haut - 0.4, -18)]]:
		blocs.tube("Pilier", pilier, [0.6, 0.45], BlocsGris.GRIS_BOIS)
	blocs.pancarte("L'auberge", Vector3(-6, haut + 6.4, -21))

	# Les deux arbres habités de l'est et du nord, et leurs ponts.
	_arbre_habite(blocs, ARBRE_EST, 0.0, [[Vector3(27.9, 0, -13.8), 3.0], [Vector3(35.4, 0, -24.4), 3.0], [Vector3(43.6, 0, -13), 4.0]])
	blocs.passerelle("PontEst", est, Vector3(28.0, ARBRE_EST.y, -13.8), 3.0, 0.5)
	blocs.passerelle("PontDuRavin", Vector3(35.4, ARBRE_EST.y, -24.2), Vector3(29.2, ARBRE_NORD.y, -43.7), 3.0, 1.2)
	blocs.bloc("BalconEst", Vector3(43, ARBRE_EST.y - 0.5, -17), Vector3(50, ARBRE_EST.y, -8), BlocsGris.GRIS_BOIS)
	_maison(blocs, Vector3(45.4, ARBRE_EST.y, -16.6), Vector3(50, ARBRE_EST.y + 3.6, -8.4))
	blocs.garde_corps("GardeCorps", Vector3(43.4, ARBRE_EST.y, -8.15), Vector3(45.4, ARBRE_EST.y, -8.15))
	blocs.garde_corps("GardeCorps", Vector3(43.15, ARBRE_EST.y, -11.2), Vector3(43.15, ARBRE_EST.y, -8))
	blocs.garde_corps("GardeCorps", Vector3(43.6, ARBRE_EST.y, -16.85), Vector3(45.4, ARBRE_EST.y, -16.85))
	_arbre_habite(blocs, ARBRE_NORD, SOL_CLAIRIERE, [[Vector3(29.2, 0, -43.6), 3.0], [Vector3(19.6, 0, -52), 4.0]])
	# On redescend dans la clairière.
	blocs.escalier("Escalier", Vector3(9.0, SOL_CLAIRIERE, -52), Vector3(19.4, ARBRE_NORD.y, -52), 4.0, SOL_CLAIRIERE)
	blocs.bloc("Palier", Vector3(19.4, ARBRE_NORD.y - 0.5, -54), Vector3(21.4, ARBRE_NORD.y, -50), BlocsGris.GRIS_BOIS)
	for z: float in [-54.15, -49.85]:
		blocs.garde_corps("GardeCorps", Vector3(9.0, SOL_CLAIRIERE, z), Vector3(19.4, ARBRE_NORD.y, z))
	# L'arbre de l'ouest : son pont est tombé, et revient quand la ville est délivrée.
	var escalier_ouest := Vector3(-30, 9.5, 8.7)
	_arbre_habite(blocs, ARBRE_OUEST, 0.0, [[escalier_ouest, 4.0]] + ([[Vector3(-21.9, 0, -1.5), 3.0]] if etat == DELIVREE else []))
	blocs.escalier("Escalier", Vector3(-30, 0, 24.5), escalier_ouest, 4.0, 0.0)
	blocs.bloc("Palier", Vector3(-32, 9.0, 6.8), Vector3(-28, 9.5, 8.7), BlocsGris.GRIS_BOIS)
	for x: float in [-32.15, -27.85]:
		blocs.garde_corps("GardeCorps", Vector3(x, 0, 24.5), Vector3(x, 9.5, 8.7))
	if etat == DELIVREE:
		blocs.passerelle("PontOuest", ouest, Vector3(-21.8, 9.5, -1.5), 3.0, 0.6)


# Un arbre avec sa plateforme. `sol` : la hauteur de la terre à son pied.
func _arbre_habite(blocs: BlocsGris, milieu: Vector3, sol: float, ouvertures: Array) -> void:
	var pied := Vector3(milieu.x, sol, milieu.z)
	blocs.tube("Tronc", [pied + Vector3.DOWN, pied + Vector3.UP * 4.0, pied + Vector3.UP * 14.0, pied + Vector3(1.5, 46, 1)],
			[ARBRE_TRONC * 1.4, ARBRE_TRONC, ARBRE_TRONC * 0.9, ARBRE_TRONC * 0.6], ECORCE)
	blocs.anneau("Plateforme", milieu, ARBRE_TRONC - 0.6, ARBRE_BORD, ouvertures)
	for i: int in 5:
		var vers := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 5.0 + 0.5)
		blocs.tube("Racine", [pied + vers * 3.0 + Vector3.UP * 2.0, pied + vers * 6.4 + Vector3.UP * 0.5, pied + vers * 8.6 + Vector3.DOWN * 0.8],
				[1.3, 0.9, 0.4], ECORCE)
		# Les bras de bois qui portent la plateforme.
		blocs.tube("Bras", [pied.lerp(milieu, 0.45) + vers * 3.6, Vector3(milieu.x, milieu.y - 0.4, milieu.z) + vers * (ARBRE_BORD - 1.0)], [0.3, 0.3], BlocsGris.GRIS_BOIS, false)
	_feuillage(blocs, "Feuillage", pied + Vector3(1.5, 46, 1), 24.0, FEUILLAGE_D_AUTOMNE if etat == ETOUFFEE else FEUILLAGE_VERT)


# Une couronne : une grosse masse, et de plus petites tout autour.
func _feuillage(blocs: BlocsGris, nom: String, centre: Vector3, largeur: float, couleur: Color) -> void:
	blocs.boule(nom, centre, Vector3(0.8, 0.5, 0.8) * largeur, couleur)
	for i: int in 5:
		var vers := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 5.0 + _hasard.randf())
		blocs.boule(nom, centre + vers * largeur * 0.36 + Vector3.UP * _hasard.randf_range(-0.16, 0.12) * largeur,
				Vector3(0.5, 0.36, 0.5) * largeur * _hasard.randf_range(0.8, 1.25), couleur.darkened(0.12 * (i % 3)))


func _poser_la_rue(blocs: BlocsGris) -> void:
	# La porte de la ville, fermée derrière le héros : une palissade et deux tours.
	blocs.bloc("Palissade", Vector3(OUEST, 0, SUD), Vector3(EST, 7, SUD + 3), BlocsGris.GRIS_BOIS)
	blocs.bloc("Porte", Vector3(-3, 0, SUD - 0.4), Vector3(3, 6, SUD), BlocsGris.GRIS_CLAIR)
	for x: float in [-7.0, 3.6]:
		blocs.bloc("TourPorte", Vector3(x, 0, SUD - 2.6), Vector3(x + 3.4, 12, SUD), BlocsGris.GRIS_BOIS)
		blocs.toit("Toit", Vector3(x - 0.5, 12, SUD - 3.1), Vector3(x + 3.9, 15, SUD + 0.5))
	# Une vieille racine passe au-dessus de la rue : elle encadre le Grand Chêne.
	blocs.tube("RacineDeLaRue", [Vector3(-15, -1, 40), Vector3(-10, 6.0, 39), Vector3(-1, 8.6, 38), Vector3(8, 7.2, 38.5), Vector3(13, 2.0, 40), Vector3(14, -1.5, 41)],
			[2.0, 1.5, 1.2, 1.2, 1.4, 1.7], ECORCE)
	# Les maisons de l'est.
	_maison(blocs, Vector3(8, 0, 45), Vector3(21, 5.5, 56))
	_maison(blocs, Vector3(27, 0, 40), Vector3(39, 6, 52))
	_maison(blocs, Vector3(28, 0, 25), Vector3(40, 5, 35))
	# Des piles de bois et deux étals resserrent la rue, sans cacher l'escalier.
	for pile: Array in [[Vector3(9.5, 0, 30.5), 5.0], [Vector3(11.5, 0, 25), 3.4], [Vector3(-5.5, 0, 25), 4.0]]:
		for i: int in 3:
			blocs.cylindre("PileDeBois", pile[0] + Vector3([0.0, 1.0, 0.5][i], [0.5, 0.5, 1.35][i], 0), 0.5, pile[1],
					ECORCE, Basis(Vector3.RIGHT, PI / 2.0))
	for etal: Vector3 in [Vector3(-6.6, 0, 47), Vector3(-6.6, 0, 34.5)]:
		blocs.bloc("Etal", etal, etal + Vector3(1.2, 1.1, 3.4), BlocsGris.GRIS_BOIS)
		blocs.bloc("Auvent", etal + Vector3(-0.8, 2.6, -0.4), etal + Vector3(1.7, 2.75, 3.8), BlocsGris.GRIS_BOIS)
	# La scierie : une halle ouverte, l'établi du forgeron et des troncs coupés.
	for coin: Vector3 in [Vector3(28, 0, 2), Vector3(28, 0, 11), Vector3(28, 0, 20), Vector3(44, 0, 2), Vector3(44, 0, 11), Vector3(44, 0, 20)]:
		blocs.cylindre("Pilier", coin, 0.45, 6.0, BlocsGris.GRIS_BOIS)
	blocs.bloc("MurScierie", Vector3(44, 0, 2), Vector3(45, 6, 20))
	blocs.toit("Toit", Vector3(26.5, 6, 0.6), Vector3(46, 10.5, 21.4))
	blocs.bloc("Etabli", Vector3(31, 0, 9), Vector3(33.4, 1, 13), BlocsGris.GRIS_BOIS)
	for i: int in 3:
		blocs.cylindre("Billot", Vector3(37.0 + (i % 2) * 1.0, 0.7 + (i / 2) * 1.2, 4), 0.7, 11.0, ECORCE, Basis(Vector3.RIGHT, PI / 2.0))
	blocs.pancarte("La scierie", Vector3(29, 7.5, 11))
	blocs.pancarte("Les potions", Vector3(23, CHENE.y + 3.4, 0.5))
	blocs.bloc("EtalPotions", Vector3(22, CHENE.y, 0.4), Vector3(25, CHENE.y + 1.1, 1.4), BlocsGris.GRIS_BOIS)
	blocs.pancarte("Le Grand Chêne", Vector3(4, 15, 3))


# Le quartier ouest : fermé par les ronces au début, à découvrir ensuite.
func _poser_le_quartier_ouest(blocs: BlocsGris) -> void:
	_maison(blocs, Vector3(-27, 0, 42), Vector3(-15, 6, 55))
	_maison(blocs, Vector3(-42, 0, 34), Vector3(-32, 5, 48))
	_maison(blocs, Vector3(-42, 0, 14), Vector3(-34.5, 5, 26))
	_maison(blocs, Vector3(-24, 0, 16), Vector3(-17, 4.5, 27))
	blocs.cylindre("Puits", Vector3(-24, 0, 35), 1.4, 0.9)
	blocs.pancarte("Le vieux quartier", Vector3(-22, 9.5, 34))


# De l'autre côté du ravin : quelques ruines, et la Roncière.
func _poser_la_clairiere(blocs: BlocsGris) -> void:
	var sol: float = SOL_CLAIRIERE
	# Un vieux foyer de pierre, au milieu, là où tous les chemins se rejoignent.
	blocs.cylindre("Foyer", Vector3(ARCHE_X - 6.0, sol, -51), 2.2, 1.1)
	_maison(blocs, Vector3(4, sol, -74), Vector3(16, sol + 5, -64))
	_maison(blocs, Vector3(30, sol, -80), Vector3(42, sol + 6, -68))
	for morceau: Array in [[Vector3(-38, sol, -48), Vector3(-37, sol + 3.5, -40)], [Vector3(-38, sol, -41), Vector3(-30, sol + 2, -40)]]:
		blocs.bloc("Ruine", morceau[0], morceau[1])
	# L'arbre mort : un tronc brisé, plus haut que tout le reste, une bouche noire.
	var pied: Vector3 = RONCIERE
	blocs.tube("TroncMort", [pied + Vector3.DOWN * 2.0, pied + Vector3.UP * 8.0, pied + Vector3(2, 34, -1), pied + Vector3(-1, 66, 2), pied + Vector3(3, 78, 2)],
			[RONCIERE_TRONC * 1.3, RONCIERE_TRONC, 9.0, 5.5, 1.0], ECORCE_MORTE)
	for i: int in 6:
		var vers := Vector3.RIGHT.rotated(Vector3.UP, TAU * i / 6.0)
		var bas: Vector3 = pied + Vector3.UP * (30.0 + 7.0 * (i % 4)) + vers * 5.0
		blocs.tube("BrancheMorte", [bas, bas + vers * 12.0 + Vector3.UP * 3.0, bas + vers * 20.0 + Vector3.UP * 12.0, bas + vers * 27.0 + Vector3.UP * 13.0],
				[2.2, 1.3, 0.7, 0.2], ECORCE_MORTE, false)
	var devant: float = pied.z + RONCIERE_TRONC + 1.6
	blocs.bloc_tourne("Bouche", Vector3(pied.x, sol + 4.0, devant - 1.2), Vector3(7, 8, 2), Basis.IDENTITY, Color(0.05, 0.05, 0.05))
	blocs.bloc_tourne("Lueur", Vector3(pied.x, sol + 2.6, devant - 0.1), Vector3(3.4, 5.2, 0.1), Basis.IDENTITY, LUEUR_DU_DONJON, false, 1.6)
	blocs.lampe(Vector3(pied.x, sol + 4.0, devant + 3.0), LUEUR_DU_DONJON, 3.0, 16.0)
	for sens: float in [-1.0, 1.0]:
		blocs.tube("RacineMorte", [Vector3(pied.x, sol + 10.0, devant - 1.5), Vector3(pied.x + sens * 4.2, sol + 7.5, devant - 0.4),
				Vector3(pied.x + sens * 6.0, sol + 3.0, devant + 2.0), Vector3(pied.x + sens * 9.0, sol - 0.8, devant + 7.0)], [1.6, 1.6, 1.5, 0.8], ECORCE_MORTE)
	blocs.pancarte("La Roncière", Vector3(pied.x, sol + 13.0, devant + 2.0))


# Les ronces, et derrière elles un mur qu'on ne voit pas.
func _poser_les_ronces(blocs: BlocsGris) -> void:
	# L'arche, des deux côtés, et le pont de racines.
	_mur_de_ronces(blocs, Vector3(ARCHE_X - ARCHE_DEMI, 0, 0.8), Vector3(ARCHE_X + ARCHE_DEMI, 0, 0.8), 7.5)
	_mur_de_ronces(blocs, Vector3(ARCHE_X - ARCHE_DEMI, 0, -17), Vector3(ARCHE_X + ARCHE_DEMI, 0, -17), 7.5)
	_mur_de_ronces(blocs, Vector3(ARCHE_X - 4.5, 0.2, -26.5), Vector3(ARCHE_X + 4.5, 0.2, -26.5), 5.0)
	_mur_de_ronces(blocs, Vector3(ARCHE_X - 4.5, SOL_CLAIRIERE, -36.5), Vector3(ARCHE_X + 4.5, SOL_CLAIRIERE, -36.5), 4.0)
	# Le quartier ouest, le long de la rue puis derrière le Grand Chêne.
	_mur_de_ronces(blocs, Vector3(-9.5, 0, 30), Vector3(-8.6, 0, SUD), 6.5)
	_mur_de_ronces(blocs, Vector3(-10, 0, 0), Vector3(-9.5, 0, 30), 5.5)
	_mur_de_ronces(blocs, Vector3(-9, 0, RAVIN_SUD), Vector3(-6, 0, -12), 6.0)
	# Elles ont grimpé sur les maisons, sur l'arbre de l'ouest et sur la Roncière.
	for maison: Vector3 in [Vector3(-21, 0, 48), Vector3(-37, 0, 41), Vector3(-38, 0, 20), Vector3(-20, 0, 21)]:
		for i: int in 5:
			_ronce(blocs, maison + _au_hasard(8.0), maison + _au_hasard(8.0), _hasard.randf_range(7, 11), 0.35)
	for i: int in 8:
		_ronce_qui_grimpe(blocs, Vector3(ARBRE_OUEST.x, 0, ARBRE_OUEST.z), 6.6, ARBRE_TRONC + 0.4, _hasard.randf_range(9, 17), TAU * i / 8.0, 0.4)
	for i: int in 13:
		# Elles partent de chaque côté de la bouche du donjon, qui reste libre.
		_ronce_qui_grimpe(blocs, RONCIERE, RONCIERE_TRONC * 1.6, RONCIERE_TRONC * 0.95, _hasard.randf_range(12, 34),
				PI / 2.0 + 0.62 + (TAU - 1.6) * i / 13.0, _hasard.randf_range(0.6, 1.0))


# Une ronce qui s'enroule en montant autour d'un tronc.
func _ronce_qui_grimpe(blocs: BlocsGris, pied: Vector3, loin: float, pres: float, haut: float, angle: float, rayon: float) -> void:
	var points: Array = []
	var rayons: Array = []
	var tour: float = _hasard.randf_range(0.5, 1.1)
	for k: int in 7:
		var t: float = k / 6.0
		var ecart: float = lerpf(loin, pres, minf(t * 3.0, 1.0)) - maxf(t - 0.34, 0.0) * pres * 0.2
		var a: float = angle + tour * maxf(t - 0.15, 0.0) + _hasard.randf_range(-0.06, 0.06)
		points.append(pied + Vector3(cos(a) * ecart, haut * t * t * 0.6 + haut * t * 0.4 - 0.6 + sin(t * PI) * 1.5, sin(a) * ecart))
		rayons.append(rayon * (1.0 - 0.8 * t))
		if k > 0:
			for i: int in 3:
				var base: Vector3 = points[k - 1].lerp(points[k], i / 3.0)
				var dehors: Vector3 = (base - pied) * Vector3(1, 0, 1)
				blocs.tube("Epine", [base, base + (dehors.normalized() + _au_hasard(0.8) + Vector3.UP * _hasard.randf_range(-0.5, 0.8)).normalized() * rayon * 2.8],
						[rayons[k] * 0.6, 0.01], RONCE, false)
	blocs.tube("Ronce", points, rayons, RONCE, false)


# Un fouillis de ronces entre deux points du sol, qu'on ne traverse pas.
func _mur_de_ronces(blocs: BlocsGris, a: Vector3, b: Vector3, haut: float) -> void:
	var longueur: float = a.distance_to(b)
	var cote: Vector3 = (b - a).normalized().cross(Vector3.UP)
	for i: int in ceili(longueur * 0.9) + 3:
		var debut: float = _hasard.randf_range(-0.05, 0.85)
		var fin: float = minf(debut + _hasard.randf_range(4.0, 11.0) / longueur, 1.05)
		var ecart: Vector3 = cote * _hasard.randf_range(-1.2, 1.2)
		_ronce(blocs, a.lerp(b, debut) + ecart, a.lerp(b, fin) - ecart, _hasard.randf_range(0.25, 1.05) * haut, _hasard.randf_range(0.2, 0.42))
	var solide := StaticBody3D.new()
	var forme := BoxShape3D.new()
	forme.size = Vector3(1.6, haut + 8.0, longueur + 0.6)
	var collision := CollisionShape3D.new()
	collision.shape = forme
	solide.add_child(collision)
	solide.name = "MurDeRonces"
	$Navigation/Decor.add_child(solide, true)
	solide.look_at_from_position((a + b) / 2.0 + Vector3.UP * (haut + 8.0) / 2.0, b + Vector3.UP * (haut + 8.0) / 2.0 + (b - a) * 0.0001)


# Une grosse tige qui part du sol, monte et retombe, avec quelques épines.
func _ronce(blocs: BlocsGris, depart: Vector3, arrivee: Vector3, haut: float, rayon: float) -> void:
	var milieu: Vector3 = depart.lerp(arrivee, 0.5) + Vector3.UP * haut + _au_hasard(0.8)
	var points: Array = [depart + Vector3.DOWN * 0.4, depart.lerp(milieu, 0.55) + _au_hasard(1.0) + Vector3.UP * haut * 0.2, milieu,
			arrivee.lerp(milieu, 0.55) + _au_hasard(1.0), arrivee + Vector3.DOWN * 0.4]
	blocs.tube("Ronce", points, [rayon, rayon * 0.9, rayon * 0.75, rayon * 0.55, rayon * 0.35], RONCE, false)
	for i: int in 6:
		var a: Vector3 = points[1].lerp(points[2], i / 5.0) if i < 3 else points[2].lerp(points[3], (i - 2) / 4.0)
		blocs.tube("Epine", [a, a + (_au_hasard(1.0) + Vector3.UP * _hasard.randf_range(-0.6, 1.0)).normalized() * rayon * 3.2], [rayon * 0.5, 0.01], RONCE, false)


func _au_hasard(ecart: float) -> Vector3:
	return Vector3(_hasard.randf_range(-ecart, ecart), 0, _hasard.randf_range(-ecart, ecart))


# Un volume de maison : les murs et un toit dont le faîte suit la rue.
func _maison(blocs: BlocsGris, mini: Vector3, maxi: Vector3) -> void:
	blocs.bloc("Maison", mini, maxi)
	blocs.toit("Toit", Vector3(mini.x - 0.5, maxi.y, mini.z - 0.5), Vector3(maxi.x + 0.5, maxi.y + 3.5, maxi.z + 0.5))


# Tomber dans le ravin ramène devant le Grand Chêne ou dans la clairière.
func _on_ravin_body_entered(corps: Node3D) -> void:
	if corps is Heros:
		var bord: Marker3D = $BordSud if corps.global_position.z > (RAVIN_SUD + RAVIN_NORD) / 2.0 else $BordNord
		(corps as Heros).teleporter.call_deferred(bord.global_position, -bord.global_basis.z)

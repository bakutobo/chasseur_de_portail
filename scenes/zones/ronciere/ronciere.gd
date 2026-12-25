extends Node3D
class_name Ronciere
## Ronciere : le donjon de Vertombre, en MAQUETTE GRISE (des blocs, aucune finition).
##
## L'intérieur d'un arbre géant mort. La mine de Brumefer descend ; ici, on
## MONTE, de 32 mètres, autour d'un grand vide :
##   1. la bouche (sol à 0) : un tunnel entre deux racines, le portail du retour ;
##   2. le pied du tronc (0) : une salle ronde de 44 m. Des ronces ferment la corniche ;
##   3. la montée (0 à 14) : la corniche tourne contre l'écorce ; elle est effondrée
##      à l'ouest, on traverse le vide sur une ronce géante ;
##   4. la branche morte (14 à 22) : dehors, au-dessus de la forêt. On sort de
##      l'arbre par une branche, on y rentre par une autre ;
##   5. le cœur (22) : un plancher troué, le combat le plus dur, d'autres ronces ;
##   6. la dernière corniche (22 à 32) ;
##   7. le jardin (32) : la cime cassée, à ciel ouvert, la salle du boss.
##
## LES RONCES (`RonceACasser`) ne craignent pas l'épée. Un Colosse les arrache
## s'il frappe à côté : on l'attire contre elles. S'il meurt avant, un autre
## vient : on ne peut pas rester bloqué.
##
## TOMBER : dès que le héros est `CHUTE_MAXIMUM` plus bas que son dernier sol,
## il revient sur le repère de `BORDS` le plus proche de ce sol. Une bête aussi.
##
## LES MESURES : tout est rond. `_point(angle, rayon, hauteur)` donne un point
## autour de l'axe du tronc ; 0° est à l'est (+X), 90° au sud (+Z, la bouche),
## 180° à l'ouest, 270° au nord. On tourne toujours dans le même sens en montant.

const COLOSSE: PackedScene = preload("res://scenes/ennemis/colosse/colosse.tscn")

# --- Le plan ------------------------------------------------------------------
## L'axe du tronc, le rayon du vide intérieur, l'épaisseur de l'écorce.
const AXE := Vector3(0, 0, -45)
const RAYON: float = 22.0
const ECORCE_EPAISSE: float = 2.0
const COTES: int = 24
const PAS: float = 360.0 / COTES
## La corniche, contre l'écorce.
const CORNICHE_DEDANS: float = 16.6
const CORNICHE_DEHORS: float = 22.4
const CORNICHE_MILIEU: float = 19.2
## Les étages.
const HAUT_BRANCHE: float = 14.0
const HAUT_COEUR: float = 22.0
const HAUT_JARDIN: float = 32.0
const HAUT_ECORCE: float = 38.0
## Le trou du plancher du cœur.
const TROU_DU_COEUR: float = 4.5
## Les angles : la bouche, puis où commence et finit chaque corniche.
const ANGLE_BOUCHE: float = 90.0
const CORNICHE_1: Array[float] = [-75.0, 90.0]     # de 0 à 7,5 m
const HAUT_PONT_SUD: float = 7.5
const HAUT_PONT_NORD: float = 9.0
const CORNICHE_2: Array[float] = [270.0, 345.0]    # de 9 à 14 m
const ANGLE_SORTIE: float = 360.0                  # la porte vers la branche
const ANGLE_RETOUR: float = 315.0                  # la porte du cœur
const CORNICHE_3: Array[float] = [120.0, 300.0]    # de 22 à 32 m
## Au-dessus de la fin de la corniche 3, le plancher du jardin est ouvert.
const OUVERTURE_DU_JARDIN: Array[float] = [217.5, 292.5]
## Dehors : la fourche où les deux branches se rejoignent.
const FOURCHE := Vector3(52, 17.5, -62)
const RAYON_FOURCHE: float = 8.0

const ECORCE: Color = Color(0.46, 0.43, 0.4)
const BOIS_MORT: Color = Color(0.4, 0.36, 0.33)
const RONCE: Color = Color(0.17, 0.11, 0.13)
const SEVE: Color = Color(1.0, 0.62, 0.2)
const FEUILLAGE: Color = Color(0.5, 0.34, 0.2)

## Tombé de plus haut que ça, on est ramené au bord.
const CHUTE_MAXIMUM: float = 6.0
const IMAGES_AU_SOL: int = 12
const DELAI_AVANT_UN_AUTRE_COLOSSE: float = 3.0

## Les étapes : là où l'on reprend, le nom du lieu, vers où l'on regarde (angle
## du chemin), et le centre du seuil qui les note.
const LIEUX: Array[String] = ["la bouche de la Roncière", "la corniche", "la branche morte", "le cœur", "le jardin"]

## Le premier et le deuxième mur de ronces.
var ronces: Array[RonceACasser] = []

var _hasard := RandomNumberGenerator.new()
var _colosses: Array[Creature] = []
var _bords: Array[Transform3D] = []
var _derniers_sols: Dictionary = {}   # numéro du corps → son dernier sol
var _images_au_sol: Dictionary = {}

@onready var _navigation: NavigationRegion3D = $Navigation
@onready var _depart_heros: Marker3D = $DepartHeros


func _ready() -> void:
	_hasard.seed = 2027
	var blocs := BlocsGris.new($Navigation/Decor)
	_poser_la_foret(blocs)
	_poser_la_bouche(blocs)
	_poser_l_ecorce(blocs)
	_poser_la_montee(blocs)
	_poser_la_branche_morte(blocs)
	_poser_le_coeur(blocs)
	_poser_le_jardin(blocs)
	_poser_les_bords()
	var etape: int = clampi(Partie.etape_du_donjon(name), 0, LIEUX.size())
	if etape > 0:
		_depart_heros.transform = _portes()[etape - 1]
	_poser_les_seuils()
	# Les chemins sont calculés sans les ronces : une fois cassées, ils sont bons.
	_navigation.bake_navigation_mesh(true)
	_poser_les_ronces(etape)


## On rentre sans avoir fini : la ville où aller (voir `EcranDefaite`).
func preparer_le_retour() -> String:
	Vertombre.vient_de_la_ronciere = true
	return "Vertombre"


## Là où l'on reprend si l'on tombe maintenant (pour l'écran de défaite).
func lieu_de_reprise() -> String:
	return LIEUX[clampi(Partie.etape_du_donjon(name), 1, LIEUX.size()) - 1]


## Le milieu du jardin, où le boss attendra.
func milieu_du_jardin() -> Vector3:
	return AXE + Vector3.UP * HAUT_JARDIN


# --- Les mesures rondes ---------------------------------------------------------

static func _point(angle: float, rayon: float, hauteur: float) -> Vector3:
	var a: float = deg_to_rad(angle)
	return AXE + Vector3(cos(a) * rayon, hauteur, sin(a) * rayon)


# Le sens dans lequel on marche à cet angle, en tournant vers les angles plus grands.
static func _sens(angle: float) -> Vector3:
	var a: float = deg_to_rad(angle)
	return Vector3(-sin(a), 0, cos(a))


static func _tourne_vers(place: Vector3, sens: Vector3) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(-sens.x, -sens.z)), place)


# Une part d'anneau à plat, entre deux angles.
func _anneau(blocs: BlocsGris, nom: String, de: float, a: float, dedans: float, dehors: float, hauteur: float,
		couleur: Color = BlocsGris.GRIS_SOL) -> void:
	var parts: int = maxi(1, roundi((a - de) / 7.5))
	for i: int in parts:
		var contour: PackedVector2Array = []
		for coin: Vector2 in [Vector2(i, dedans), Vector2(i, dehors), Vector2(i + 1, dehors), Vector2(i + 1, dedans)]:
			var p: Vector3 = _point(lerpf(de, a, coin.x / parts), coin.y, 0)
			contour.append(Vector2(p.x, p.z))
		blocs.prisme(nom, contour, hauteur - 0.6, hauteur, couleur)


# La corniche monte de `bas` à `haut` entre deux angles, avec un palier à
# plat à chaque bout. `breches` : les angles où son garde-corps manque.
func _corniche(blocs: BlocsGris, de: float, a: float, bas: float, haut: float, breches: Array = []) -> void:
	const PALIER: float = 9.0
	# 3 cm au-dessus du sol : deux faces au même endroit clignoteraient.
	_anneau(blocs, "Corniche", de - PALIER, de, CORNICHE_DEDANS, CORNICHE_DEHORS, bas + 0.03, BOIS_MORT)
	_anneau(blocs, "Corniche", a, a + PALIER, CORNICHE_DEDANS, CORNICHE_DEHORS, haut, BOIS_MORT)
	var parts: int = ceili((a - de) / 5.0)
	var largeur: float = CORNICHE_DEHORS - CORNICHE_DEDANS
	for i: int in parts:
		var angle: float = lerpf(de, a, float(i) / parts)
		var suivant: float = lerpf(de, a, float(i + 1) / parts)
		var p: Vector3 = _point(angle, CORNICHE_MILIEU + 0.3, lerpf(bas, haut, float(i) / parts))
		var q: Vector3 = _point(suivant, CORNICHE_MILIEU + 0.3, lerpf(bas, haut, float(i + 1) / parts))
		var debord: Vector3 = (q - p).normalized() * 0.15   # les morceaux se recouvrent : pas de fente au dehors
		blocs.rampe("Corniche", p - debord, q + debord, largeur, BOIS_MORT)
		if not breches.any(func(b: float) -> bool: return absf(b - (angle + suivant) / 2.0) < 6.0):
			blocs.garde_corps("GardeCorps", _point(angle, CORNICHE_DEDANS + 0.3, lerpf(bas, haut, float(i) / parts)),
					_point(suivant, CORNICHE_DEDANS + 0.3, lerpf(bas, haut, float(i + 1) / parts)), BlocsGris.GRIS_CLAIR)


# Le garde-corps d'un bord rond, à plat.
func _balustrade(blocs: BlocsGris, de: float, a: float, rayon: float, hauteur: float) -> void:
	var parts: int = maxi(1, roundi((a - de) / 7.5))
	for i: int in parts:
		blocs.garde_corps("GardeCorps", _point(lerpf(de, a, float(i) / parts), rayon, hauteur),
				_point(lerpf(de, a, float(i + 1) / parts), rayon, hauteur), BlocsGris.GRIS_CLAIR)


# --- Les lieux --------------------------------------------------------------------

# Ce qu'on voit dehors, depuis la branche et le jardin.
func _poser_la_foret(blocs: BlocsGris) -> void:
	blocs.bloc("Terre", Vector3(-150, -3, -190), Vector3(170, -1, 90), BlocsGris.GRIS_ROCHE)
	for i: int in 120:
		var place := Vector3(_hasard.randf_range(-140, 160), -1, _hasard.randf_range(-180, 80))
		var loin_du_tronc: float = Vector2(place.x - AXE.x, place.z - AXE.z).length()
		var loin_de_la_fourche: float = Vector2(place.x - FOURCHE.x, place.z - FOURCHE.z).length()
		if loin_du_tronc < 38.0 or loin_de_la_fourche < 22.0 or (absf(place.x) < 12.0 and place.z > -30.0) \
				or (place.x > 0.0 and place.x < 60.0 and absf(place.z - AXE.z) < 32.0):
			continue
		var haut: float = _hasard.randf_range(8, 21)
		var rayon: float = _hasard.randf_range(0.9, 2.2)
		blocs.tube("Lointain_Tronc", [place, place + Vector3.UP * haut], [rayon * 1.5, rayon * 0.7], BOIS_MORT, false)
		blocs.boule("Lointain_Feuillage", place + Vector3.UP * haut, Vector3(12, 11, 12) * _hasard.randf_range(0.8, 1.4), FEUILLAGE)


# Un tunnel entre deux racines, un peu tordu, du portail au pied du tronc.
func _poser_la_bouche(blocs: BlocsGris) -> void:
	blocs.salle("Bouche", Vector3(-5, 0, -1), Vector3(5, 6.5, 11), {"nord": [[-3.5, 3.5, 0, 6]]}, BOIS_MORT)
	blocs.couloir("Tunnel", Vector3(0, 0, -1.5), Vector3(0, 0, AXE.z + RAYON - 0.2), 7.0, 6.0, BOIS_MORT)
	for sens: float in [-1.0, 1.0]:
		blocs.tube("Racine", [Vector3(sens * 4.5, -0.5, 9), Vector3(sens * 3.9, 2.2, 0), Vector3(sens * 3.8, 1.2, -9),
				Vector3(sens * 4.4, 3.4, -20), Vector3(sens * 9, 9, -25)], [0.8, 0.9, 0.7, 1.1, 1.6], ECORCE)
	blocs.lampe(Vector3(0, 4, 4), Color(1.0, 0.8, 0.55), 2.0, 12.0)
	blocs.lampe(Vector3(0, 4, -12), SEVE, 1.6, 12.0)
	blocs.pancarte("LA RONCIÈRE", Vector3(0, 4.6, -1.5))


# L'écorce : un mur rond à 24 côtés, percé de trois portes. Le haut est cassé.
func _poser_l_ecorce(blocs: BlocsGris) -> void:
	var portes: Dictionary = {
		_cote_a(ANGLE_BOUCHE): [0.0, 6.0],
		_cote_a(ANGLE_SORTIE): [HAUT_BRANCHE, HAUT_BRANCHE + 5.0],
		_cote_a(ANGLE_RETOUR): [HAUT_COEUR, HAUT_COEUR + 5.0],
	}
	var largeur: float = 2.0 * (RAYON + ECORCE_EPAISSE) * tan(deg_to_rad(PAS / 2.0)) + 0.1
	for i: int in COTES:
		var angle: float = i * PAS
		var haut: float = HAUT_ECORCE + _hasard.randf_range(-2.0, 5.0)
		var morceaux: Array = [[-1.0, haut]]
		if portes.has(i):
			morceaux = [[-1.0, portes[i][0]], [portes[i][1], haut]]
		for m: Array in morceaux:
			var centre: Vector3 = _point(angle, RAYON + ECORCE_EPAISSE / 2.0, (m[0] + m[1]) / 2.0)
			blocs.bloc_tourne("Ecorce", centre, Vector3(largeur, m[1] - m[0], ECORCE_EPAISSE),
					Basis(Vector3.UP, atan2(centre.x - AXE.x, centre.z - AXE.z)), ECORCE)
	_anneau(blocs, "Sol", 0, 360, 0.0, RAYON + 1.0, 0.0)
	# Les coulées de sève éclairent le tronc de bas en haut.
	for coulee: Array in [[20.0, 1.0, 12.0], [150.0, 0.5, 20.0], [205.0, 6.0, 21.0], [250.0, 0.5, 8.0], [60.0, 23.0, 31.0], [180.0, 23.0, 31.0]]:
		var p: Vector3 = _point(coulee[0], RAYON - 0.1, (coulee[1] + coulee[2]) / 2.0)
		blocs.bloc_tourne("Seve", p, Vector3(1.1, coulee[2] - coulee[1], 0.3),
				Basis(Vector3.UP, atan2(p.x - AXE.x, p.z - AXE.z)), SEVE, false, 1.6)
		blocs.lampe(_point(coulee[0], RAYON - 3.0, (coulee[1] + coulee[2]) / 2.0), SEVE, 3.0, 17.0)
	blocs.pancarte("Le pied du tronc\n(premier combat : les Souches)", _point(0, 0, 5))


static func _cote_a(angle: float) -> int:
	return roundi(fposmod(angle, 360.0) / PAS) % COTES


func _poser_la_montee(blocs: BlocsGris) -> void:
	_corniche(blocs, CORNICHE_1[0], CORNICHE_1[1], 0.0, HAUT_PONT_SUD, [10.0, 60.0])
	# Effondrée à l'ouest : une ronce géante traverse le vide, du sud au nord.
	var sud: Vector3 = _point(ANGLE_BOUCHE + 4.0, CORNICHE_DEDANS + 0.6, HAUT_PONT_SUD)
	var nord: Vector3 = _point(CORNICHE_2[0] - 4.0, CORNICHE_DEDANS + 0.6, HAUT_PONT_NORD)
	blocs.passerelle("PontDeRonce", sud, nord, 3.6, 0.8)
	blocs.tube("RonceGeante", [_point(100, 23, 3), sud + Vector3(-3.0, -1.4, 0), AXE + Vector3(-3.2, HAUT_PONT_SUD - 1.2, 0),
			nord + Vector3(-3.0, -1.2, 0), _point(262, 23, 14)], [1.6, 1.2, 1.0, 1.1, 1.5], RONCE)
	_corniche(blocs, CORNICHE_2[0], CORNICHE_2[1], HAUT_PONT_NORD, HAUT_BRANCHE, [310.0])
	_anneau(blocs, "Corniche", 354.0, 372.0, CORNICHE_DEDANS, RAYON + 0.2, HAUT_BRANCHE, BOIS_MORT)
	_balustrade(blocs, 354.0, 372.0, CORNICHE_DEDANS + 0.3, HAUT_BRANCHE)
	for bout: Array in [[99.0, HAUT_PONT_SUD], [261.0, HAUT_PONT_NORD], [372.0, HAUT_BRANCHE]]:
		blocs.garde_corps("GardeCorps", _point(bout[0], CORNICHE_DEDANS, bout[1]), _point(bout[0], RAYON, bout[1]), BlocsGris.GRIS_CLAIR)
	# D'autres ronces géantes, juste pour les yeux.
	blocs.tube("RonceGeante", [_point(160, 24, 2), _point(170, 8, 12), _point(350, 9, 17), _point(10, 24, 20)], [1.8, 1.3, 1.1, 0.8], RONCE, false)
	blocs.tube("RonceGeante", [_point(220, 24, 10), _point(215, 12, 14), _point(120, 10, 16), _point(110, 24, 21)], [1.5, 1.2, 1.0, 0.7], RONCE, false)
	blocs.pancarte("La montée", _point(30, 17, 9))


# Dehors : on suit une branche morte jusqu'à une fourche, puis une autre qui remonte.
func _poser_la_branche_morte(blocs: BlocsGris) -> void:
	for bout: Array in [[ANGLE_SORTIE, HAUT_BRANCHE], [ANGLE_RETOUR, HAUT_COEUR]]:
		# Tout droit pour passer la porte, puis un coude vers la fourche.
		var porte: Vector3 = _point(bout[0], RAYON - 0.3, bout[1])
		var coude: Vector3 = _point(bout[0], RAYON + 7.0, bout[1])
		var vers_la_fourche: Vector3 = ((FOURCHE - coude) * Vector3(1, 0, 1)).normalized()
		_branche(blocs, porte, coude)
		blocs.cylindre("Coude", coude + Vector3.DOWN * 0.8, 2.6, 0.8, BOIS_MORT)
		_branche(blocs, coude, FOURCHE - vers_la_fourche * (RAYON_FOURCHE - 1.0))
	var contour: PackedVector2Array = []
	for i: int in 16:
		var p: Vector2 = Vector2.from_angle(TAU * i / 16) * RAYON_FOURCHE
		contour.append(Vector2(FOURCHE.x, FOURCHE.z) + p)
	blocs.prisme("Fourche", contour, FOURCHE.y - 1.2, FOURCHE.y, BOIS_MORT)
	blocs.tube("BrancheMorte", [FOURCHE + Vector3(-3, -16, 6), FOURCHE + Vector3(-1, -7, 2), FOURCHE + Vector3(0, -1.6, 0)], [3.2, 2.6, 4.5], ECORCE)
	blocs.tube("BrancheMorte", [FOURCHE + Vector3(6, -1.5, -1), FOURCHE + Vector3(16, 4, -6), FOURCHE + Vector3(24, 14, -8)], [2.2, 1.2, 0.3], ECORCE)
	blocs.pancarte("La branche morte\n(combat : le premier Semeur)", FOURCHE + Vector3.UP * 5.0)


# Une branche sur laquelle on marche : dessus plat, dessous rond, sans garde-corps.
func _branche(blocs: BlocsGris, de: Vector3, a: Vector3) -> void:
	const LARGEUR: float = 4.6
	const BOUT: float = 2.0
	var a_plat: Vector3 = ((a - de) * Vector3(1, 0, 1)).normalized() * BOUT
	blocs.rampe("BrancheMorte", de - a_plat * 0.5, de + a_plat, LARGEUR, BOIS_MORT)
	blocs.rampe("BrancheMorte", de + a_plat, a - a_plat, LARGEUR, BOIS_MORT)
	blocs.rampe("BrancheMorte", a - a_plat, a + a_plat * 0.5, LARGEUR, BOIS_MORT)
	blocs.tube("BrancheMorte_Dessous", [de + Vector3.DOWN * 2.6, (de + a) / 2.0 + Vector3.DOWN * 2.5, a + Vector3.DOWN * 2.4],
			[2.4, 2.2, 2.1], ECORCE, false)


func _poser_le_coeur(blocs: BlocsGris) -> void:
	_anneau(blocs, "Coeur", 0, 360, TROU_DU_COEUR, RAYON + 0.4, HAUT_COEUR, BOIS_MORT)
	_balustrade(blocs, 0, 150, TROU_DU_COEUR + 0.3, HAUT_COEUR)
	_balustrade(blocs, 210, 330, TROU_DU_COEUR + 0.3, HAUT_COEUR)
	# Quatre fibres du tronc, derrière lesquelles se cacher.
	for angle: float in [20.0, 75.0, 175.0, 235.0]:
		blocs.tube("Fibre", [_point(angle, 12.5, HAUT_COEUR - 0.5), _point(angle + 4, 12.0, HAUT_COEUR + 5), _point(angle, 13.0, HAUT_JARDIN)],
				[1.5, 1.0, 1.6], ECORCE)
	_corniche(blocs, CORNICHE_3[0], CORNICHE_3[1], HAUT_COEUR, HAUT_JARDIN, [200.0])
	blocs.pancarte("Le cœur\n(le combat le plus dur)", _point(0, 0, HAUT_COEUR + 5))


# La cime : un plancher rond, ouvert là où la corniche arrive, sous le ciel.
func _poser_le_jardin(blocs: BlocsGris) -> void:
	_anneau(blocs, "Jardin", 0, 360, 0.0, CORNICHE_DEDANS, HAUT_JARDIN)
	_anneau(blocs, "Jardin", OUVERTURE_DU_JARDIN[1] + 16.5, OUVERTURE_DU_JARDIN[0] + 360.0, CORNICHE_DEDANS, RAYON + 0.4, HAUT_JARDIN)
	_balustrade(blocs, OUVERTURE_DU_JARDIN[0], OUVERTURE_DU_JARDIN[1] + 5.0, CORNICHE_DEDANS - 0.2, HAUT_JARDIN)
	var bord: float = OUVERTURE_DU_JARDIN[0]
	blocs.garde_corps("GardeCorps", _point(bord, CORNICHE_DEDANS, HAUT_JARDIN), _point(bord, RAYON, HAUT_JARDIN), BlocsGris.GRIS_CLAIR)
	# Les quatre racines où le Jardinier boira la force de l'arbre.
	for i: int in 4:
		var angle: float = 45.0 + i * 90.0
		blocs.tube("RacineNourriciere", [_point(angle, 21, HAUT_JARDIN + 7), _point(angle, 15, HAUT_JARDIN + 6), _point(angle, 12, HAUT_JARDIN - 0.5)],
				[1.3, 1.1, 1.0], SEVE.darkened(0.45))
	blocs.pancarte("Le jardin\n(le boss : le Jardinier)", milieu_du_jardin() + Vector3.UP * 5.0)


# --- Les ronces et les Colosses -----------------------------------------------------

# Le premier mur ferme la première corniche, le second la dernière. Ceux d'avant
# l'étape où l'on reprend sont déjà cassés.
func _poser_les_ronces(etape: int) -> void:
	var fiches: Array = [
		{"angle": CORNICHE_1[0] - 1.0, "hauteur": 0.0, "colosse": _point(200, 9, 0), "etape": 2},
		{"angle": CORNICHE_3[0] - 1.0, "hauteur": HAUT_COEUR, "colosse": _point(30, 14, HAUT_COEUR), "etape": 5},
	]
	for i: int in fiches.size():
		var fiche: Dictionary = fiches[i]
		var ronce := RonceACasser.poser(self, _point(fiche["angle"], CORNICHE_MILIEU, fiche["hauteur"]),
				_sens(fiche["angle"]), CORNICHE_DEHORS - CORNICHE_DEDANS + 1.0, 4.4)
		ronces.append(ronce)
		_colosses.append(null)
		if etape >= int(fiche["etape"]):
			ronce.casser()
			continue
		_faire_venir_un_colosse.call_deferred(i, fiche["colosse"])


func _faire_venir_un_colosse(numero: int, place: Vector3) -> void:
	if not is_inside_tree() or ronces[numero] == null or not is_instance_valid(ronces[numero]) or ronces[numero].est_cassee:
		return
	var vers_l_axe: Vector3 = (AXE - place) * Vector3(1, 0, 1)
	var colosse: Creature = COLOSSE.instantiate() as Creature
	add_child(colosse)
	colosse.global_transform = _tourne_vers(place + Vector3.UP * 0.1, vers_l_axe)
	_colosses[numero] = colosse
	# Mort trop tôt : un autre arrive, sinon le chemin resterait fermé.
	colosse.mort.connect(func() -> void:
		get_tree().create_timer(DELAI_AVANT_UN_AUTRE_COLOSSE).timeout.connect(_faire_venir_un_colosse.bind(numero, place)))


# --- Reprendre et tomber ------------------------------------------------------------

func _portes() -> Array[Transform3D]:
	return [
		Transform3D(Basis.IDENTITY, Vector3.ZERO),
		_tourne_vers(_point(CORNICHE_1[0] + 6.0, CORNICHE_MILIEU, 0.6), _sens(CORNICHE_1[0])),
		_tourne_vers(_point(ANGLE_SORTIE, CORNICHE_MILIEU, HAUT_BRANCHE), Vector3.RIGHT),
		_tourne_vers(_point(ANGLE_RETOUR, CORNICHE_MILIEU, HAUT_COEUR), AXE - _point(ANGLE_RETOUR, CORNICHE_MILIEU, 0)),
		_tourne_vers(_point(CORNICHE_3[1] + 4.0, CORNICHE_MILIEU, HAUT_JARDIN), AXE - _point(CORNICHE_3[1] + 4.0, CORNICHE_MILIEU, 0)),
	]


# Passer un seuil note l'étape : c'est là qu'on reprendra.
func _poser_les_seuils() -> void:
	var portes: Array[Transform3D] = _portes()
	for i: int in portes.size():
		var zone := Area3D.new()
		zone.name = "Seuil%d" % (i + 1)
		zone.collision_layer = 1 << 6    # couche 7 : interactions
		zone.collision_mask = 1 << 1     # couche 2 : le héros
		var forme := BoxShape3D.new()
		forme.size = Vector3(6.0, 4.0, 1.0)
		var collision := CollisionShape3D.new()
		collision.shape = forme
		collision.position.y = 2.0
		zone.add_child(collision)
		zone.transform = portes[i].translated_local(Vector3.FORWARD * 1.5)
		zone.body_entered.connect(func(_corps: Node3D) -> void:
			if i + 1 > Partie.etape_du_donjon(name):
				Partie.noter_l_etape(i + 1))
		add_child(zone)


func _poser_les_bords() -> void:
	_bords = _portes()
	for bord: Array in [[-30.0, 2.0], [30.0, 4.8], [88.0, HAUT_PONT_SUD]]:
		_bords.append(_tourne_vers(_point(bord[0], CORNICHE_MILIEU, bord[1] + 0.2), _sens(bord[0])))
	for bord: Array in [[272.0, HAUT_PONT_NORD], [330.0, 13.0], [140.0, 23.2], [200.0, 26.5], [250.0, 29.3]]:
		_bords.append(_tourne_vers(_point(bord[0], CORNICHE_MILIEU, bord[1] + 0.2), _sens(bord[0])))
	# Sur le plancher du cœur : jamais plus loin que les ronces de la corniche.
	for angle: float in [0.0, 90.0, 180.0, 250.0]:
		_bords.append(_tourne_vers(_point(angle, 9.0, HAUT_COEUR + 0.1), _sens(angle)))
	_bords.append(_tourne_vers(FOURCHE + Vector3.UP * 0.1, AXE - FOURCHE))


func _physics_process(_delta: float) -> void:
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if heros != null and _est_tombe(heros):
		var bord: Transform3D = _bord_le_plus_proche(_derniers_sols[heros.get_instance_id()])
		heros.teleporter(bord.origin, -bord.basis.z)
	for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var ennemi: Ennemi = noeud as Ennemi
		if ennemi != null and not ennemi.est_mort and _est_tombe(ennemi):
			ennemi.velocity = Vector3.ZERO
			ennemi.global_position = _bord_le_plus_proche(_derniers_sols[ennemi.get_instance_id()]).origin
			ennemi.reset_physics_interpolation()


# Retient le dernier sol de ce corps ; vrai s'il en est tombé de trop haut.
func _est_tombe(corps: CharacterBody3D) -> bool:
	var numero: int = corps.get_instance_id()
	_images_au_sol[numero] = _images_au_sol.get(numero, 0) + 1 if corps.is_on_floor() else 0
	if _images_au_sol[numero] >= IMAGES_AU_SOL or not _derniers_sols.has(numero):
		_derniers_sols[numero] = corps.global_position
	return corps.global_position.y < _derniers_sols[numero].y - CHUTE_MAXIMUM


func _bord_le_plus_proche(sol: Vector3) -> Transform3D:
	var plus_proche: Transform3D = _bords[0]
	for bord: Transform3D in _bords:
		if bord.origin.distance_to(sol) < plus_proche.origin.distance_to(sol):
			plus_proche = bord
	return plus_proche


# On ressort : Vertombre nous posera devant la Roncière.
func _on_portail_du_retour_body_entered(_corps: Node3D) -> void:
	Vertombre.vient_de_la_ronciere = true

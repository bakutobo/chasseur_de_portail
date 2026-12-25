extends Node3D
class_name Ronciere
## Ronciere : le donjon de Vertombre.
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
## LE BOSS attend dans le jardin (voir `EntreeDuJardinier`). À sa mort, le portail du
## retour monte jusqu'à lui : on ne redescend pas tout l'arbre.
##
## LE DÉCOR vient de Blender (`assets/modeles/scripts_blender/ronciere.py`), avec
## ses murs invisibles ; `AmbianceRonciere` l'habille et l'éclaire.
##
## LES MESURES (les mêmes que dans `ronciere.py`) : tout est rond. `_point(angle, rayon, hauteur)` donne un point
## autour de l'axe du tronc ; 0° est à l'est (+X), 90° au sud (+Z, la bouche),
## 180° à l'ouest, 270° au nord. On tourne toujours dans le même sens en montant.

const SOUCHE: PackedScene = preload("res://scenes/ennemis/souche/souche.tscn")
const SEMEUR: PackedScene = preload("res://scenes/ennemis/semeur/semeur.tscn")
const COLOSSE: PackedScene = preload("res://scenes/ennemis/colosse/colosse.tscn")

# --- Le plan ------------------------------------------------------------------
## L'axe du tronc et le rayon du vide intérieur.
const AXE := Vector3(0, 0, -45)
const RAYON: float = 22.0
## La corniche, contre l'écorce.
const CORNICHE_DEDANS: float = 16.6
const CORNICHE_DEHORS: float = 22.4
const CORNICHE_MILIEU: float = 19.2
## Les étages.
const HAUT_BRANCHE: float = 14.0
const HAUT_COEUR: float = 22.0
const HAUT_JARDIN: float = 32.0
## Les angles : où commence et finit chaque corniche.
const ANGLE_BOUCHE: float = 90.0
const CORNICHE_1: Array[float] = [-75.0, 90.0]     # de 0 à 7,5 m
const HAUT_PONT_SUD: float = 7.5
const HAUT_PONT_NORD: float = 9.0
const CORNICHE_2: Array[float] = [270.0, 345.0]    # de 9 à 14 m
const ANGLE_SORTIE: float = 360.0                  # la porte vers la branche
const ANGLE_RETOUR: float = 315.0                  # la porte du cœur
const CORNICHE_3: Array[float] = [120.0, 300.0]    # de 22 à 32 m
## Dehors : la fourche où les deux branches se rejoignent.
const FOURCHE := Vector3(52, 17.5, -62)
const RAYON_FOURCHE: float = 8.0

## Tombé de plus haut que ça, on est ramené au bord.
const CHUTE_MAXIMUM: float = 6.0
const IMAGES_AU_SOL: int = 12
const DELAI_AVANT_UN_AUTRE_COLOSSE: float = 3.0

## Les étapes : là où l'on reprend, le nom du lieu, vers où l'on regarde (angle
## du chemin), et le centre du seuil qui les note.
const LIEUX: Array[String] = ["la bouche de la Roncière", "la corniche", "la branche morte", "le cœur", "le jardin"]

## Les maudits de l'arbre : [qui, angle, distance à l'axe, hauteur, étape]. Si l'on
## reprend à cette étape ou après, ils ne sont plus là. Les Souches attendent plantées
## parmi les vraies ; un Semeur guette toujours un peu plus loin sur le chemin.
const MAUDITS: Array[Array] = [
	[SOUCHE, 118.0, 12.0, 0.0, 2], [SOUCHE, 58.0, 13.0, 0.0, 2], [SOUCHE, 228.0, 14.5, 0.0, 2], [SEMEUR, 262.0, 12.0, 0.0, 2],
	[SOUCHE, -22.0, 19.6, 2.5, 3], [SEMEUR, 42.0, 19.2, 5.4, 3], [SOUCHE, 74.0, 18.8, 6.9, 3],
	[SOUCHE, 298.0, 19.4, 10.9, 3], [SEMEUR, 334.0, 19.4, 13.3, 3],
	[SOUCHE, 85.0, 12.5, HAUT_COEUR, 5], [SOUCHE, 262.0, 12.5, HAUT_COEUR, 5], [SEMEUR, 178.0, 11.5, HAUT_COEUR, 5],
	[SOUCHE, 168.0, 19.4, 24.7, 5], [SEMEUR, 212.0, 19.2, 27.2, 5], [SOUCHE, 252.0, 19.4, 29.4, 5],
]
## Ceux de la fourche, dehors : [qui, écart au milieu, étape].
const MAUDITS_DE_LA_FOURCHE: Array[Array] = [[SEMEUR, Vector3(2.5, 0.0, -3.0), 4], [SOUCHE, Vector3(-2.0, 0.0, 3.4), 4]]

## Les Souches et les Semeurs (certains sont peut-être déjà morts).
var maudits: Array[Creature] = []
## Le premier et le deuxième mur de ronces.
var ronces: Array[RonceACasser] = []

var _etape: int = 0                   # Celle où l'on a repris en arrivant.
var _entree_du_boss: EntreeDuJardinier = null
var _colosses: Array[Creature] = []
var _bords: Array[Transform3D] = []
var _derniers_sols: Dictionary = {}   # numéro du corps → son dernier sol
var _images_au_sol: Dictionary = {}

@onready var _navigation: NavigationRegion3D = $Navigation
@onready var _depart_heros: Marker3D = $DepartHeros


func _ready() -> void:
	_poser_les_bords()
	var etape: int = clampi(Partie.etape_du_donjon(name), 0, LIEUX.size())
	if etape > 0:
		_depart_heros.transform = _portes()[etape - 1]
	_poser_les_seuils()
	# Les chemins sont calculés sans les ronces : une fois cassées, ils sont bons.
	_navigation.bake_navigation_mesh(true)
	_poser_les_ronces(etape)
	_poser_les_maudits(etape)
	_etape = etape
	_entree_du_boss = EntreeDuJardinier.new()
	_entree_du_boss.name = "EntreeDuJardinier"
	add_child(_entree_du_boss)


func entree_du_boss() -> EntreeDuJardinier:
	return _entree_du_boss


## Vrai si l'on recommence le combat du boss après y être tombé.
func est_une_revanche() -> bool:
	return _etape == EntreeDuJardinier.ETAPE_DU_BOSS


## Le portail du retour change de place (dans le monde). Un seul portail dans tout
## le donjon : deux liraient la même ville en même temps.
func deplacer_le_portail(place: Transform3D) -> void:
	($PortailDuRetour as Node3D).global_transform = place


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


# --- Les Souches et les Semeurs -------------------------------------------------------

func _poser_les_maudits(etape: int) -> void:
	for fiche: Array in MAUDITS:
		if etape < int(fiche[4]):
			_poser_un_maudit(fiche[0], _point(fiche[1], fiche[2], fiche[3]), -_sens(fiche[1]))
	for fiche: Array in MAUDITS_DE_LA_FOURCHE:
		if etape < int(fiche[2]):
			_poser_un_maudit(fiche[0], FOURCHE + fiche[1], AXE - FOURCHE)


func _poser_un_maudit(scene: PackedScene, place: Vector3, regard: Vector3) -> void:
	var maudit: Creature = scene.instantiate() as Creature
	if maudit is Souche:
		(maudit as Souche).plantee = true
	add_child(maudit)
	maudit.global_transform = _tourne_vers(place + Vector3.UP * 0.3, regard * Vector3(1, 0, 1))
	maudits.append(maudit)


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

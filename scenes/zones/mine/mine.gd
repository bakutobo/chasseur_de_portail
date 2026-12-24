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
## Les créatures qui tombent reviennent aussi au bord, là où elles marchaient,
## mais jamais tout contre le héros : une salle ne peut pas rester bloquée.
##
## LES COMBATS : une salle par lieu, sauf la fonderie (tableau SALLES, voir
## `SalleMine`).
##
## REPRENDRE : un héros qui tombe, ou qui revient, arrive à la porte de la salle à
## faire (`Partie.etapes_des_donjons`, `PORTES`) ; celles d'avant restent vides.
##
## Le décor vient de Blender (`assets/modeles/scripts_blender/mine.py`), sa lumière
## de `AmbianceMine`. Le combat de la fonderie est dans `EntreeDuContremaitre`
## (repères `BossApparition` et `SeuilDuBoss`). L'avant est −Z.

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
## Le coin de chaque pilier (Pilier1_Fonderie, Pilier2_Fonderie... dans `mine.py`),
## et la lampe accrochée dessus, vue du pied du pilier (tournée vers le milieu).
const COINS_DES_PILIERS: Array[Vector2] = [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]
const LAMPE_DU_PILIER: Vector3 = Vector3(0, 3.4, 1.4)
## Les deux bacs d'où le métal déborde sous la moitié de vie du boss, au pied
## des coulées des murs ouest et est.
const BACS_DE_FONTE: Array[Vector3] = [Vector3(-13.6, 0, 0), Vector3(13.6, 0, 0)]

const PIOCHEUR: PackedScene = preload("res://scenes/ennemis/piocheur/piocheur.tscn")
const PORTE_LANTERNE: PackedScene = preload("res://scenes/ennemis/porte_lanterne/porte_lanterne.tscn")
const RODEUR: PackedScene = preload("res://scenes/ennemis/rodeur/rodeur.tscn")
const OMBRE_RAPIDE: PackedScene = preload("res://scenes/ennemis/ombre_rapide/ombre_rapide.tscn")
const MAGE_NEANT: PackedScene = preload("res://scenes/ennemis/mage_neant/mage_neant.tscn")
const COLOSSE: PackedScene = preload("res://scenes/ennemis/colosse/colosse.tscn")

## Les combats. `seuil` : la bande qui ferme la salle quand le héros la
## franchit ; `herses` : ses barrières [au sol, largeur, hauteur] ; `groupes` :
## qui vient, d'où et quand (voir `SalleMine`).
const SALLES: Array[Dictionary] = [
	# Trois Piocheurs seuls, pour apprendre leur coup. Le portail reste ouvert.
	{"nom": "L'entrée de la mine", "seuil": Vector3(0, 2, -2.5), "taille_seuil": Vector3(14, 4, 1),
		"herses": [[Vector3(0, 0, -22.5), 6.0, 4.0]],
		"annonce": Vector3(0, 4.6, -12),
		"groupes": [
			{"dormeurs": [[PIOCHEUR, Vector3(-4.0, 0, -15.8), Vector3.LEFT], [PIOCHEUR, Vector3(4.0, 0, -17.6), Vector3.RIGHT]]},
			{"reste": 2, "dormeurs": [[PIOCHEUR, Vector3(-3.4, 0, -19.4), Vector3.FORWARD]]},
		]},
	# Un groupe par palier. Il sort toujours de la galerie du palier SUIVANT, à
	# plus de vingt mètres, et monte à la rencontre du héros.
	{"nom": "Le puits", "seuil": Vector3(-3.5, 2, -32.25), "taille_seuil": Vector3(1, 4, 5),
		"herses": [[Vector3(0, 0, -29.3), 6.0, 4.0], [Vector3(0, -14.05, -63.4), 5.0, 3.6]],
		"annonce": Vector3(0, -3, -46),
		"rattrapage": [Vector3(0, -11, -45), Vector3(5, 5, 1)],
		"groupes": [
			{"galeries": [[Vector3(-18, -4, -59.75), Vector3(-13.6, -4, -59.75), [RODEUR, RODEUR]]]},
			{"endroit": [Vector3(-13.75, -1, -51), Vector3(5, 6, 1)],
				"galeries": [[Vector3(18, -8, -59.75), Vector3(13.6, -8, -59.75), [OMBRE_RAPIDE, PIOCHEUR]]]},
			{"endroit": [Vector3(-1, -4, -59.75), Vector3(1, 6, 5)],
				"galeries": [[Vector3(18, -12, -32.25), Vector3(13.6, -12, -32.25), [PIOCHEUR, OMBRE_RAPIDE]]]},
			{"endroit": [Vector3(13.75, -7, -56), Vector3(5, 6, 1)],
				"galeries": [[Vector3(18, -12, -32.25), Vector3(13.6, -12, -32.25), [RODEUR, PIOCHEUR]]]},
		]},
	# Étroit et noir : le premier Porte-lanterne attend au second coude.
	{"nom": "La galerie noire", "seuil": Vector3(0, -12.7, -70), "taille_seuil": Vector3(5, 4, 1),
		"herses": [[Vector3(0, -14.33, -66), 5.0, 3.5], [Vector3(24, -18.15, -92.4), 5.0, 3.5]],
		"annonce": Vector3(0, -13.4, -84),
		"groupes": [
			{"dormeurs": [[PIOCHEUR, Vector3(-2.6, -16, -87.5), Vector3.LEFT], [PIOCHEUR, Vector3(2.4, -16, -88.6), Vector3.FORWARD]]},
			{"endroit": [Vector3(4.6, -14.2, -86), Vector3(1, 5, 5)],
				"galeries": [[Vector3(30, -18, -86), Vector3(25.6, -18, -86), [PIOCHEUR, PORTE_LANTERNE, PIOCHEUR]]]},
		]},
	# Le combat le plus dur : les deux galeries du haut, puis celles du bas.
	{"nom": "La grande veine", "seuil": Vector3(24, -18, -113.5), "taille_seuil": Vector3(40, 4, 1),
		"herses": [[Vector3(24, -19.95, -108.6), 5.0, 3.6], [Vector3(24, -23, -151.2), 6.0, 4.0]],
		"annonce": Vector3(24, -14, -128),
		"groupes": [
			{"galeries": [[Vector3(2, -20, -114.5), Vector3(6.6, -20, -115.5), [PIOCHEUR, RODEUR]],
				[Vector3(46, -20, -114.5), Vector3(41.4, -20, -115.5), [PIOCHEUR, RODEUR]]]},
			{"reste": 1,
				"galeries": [[Vector3(2, -23, -138), Vector3(6.8, -23, -138), [COLOSSE, MAGE_NEANT]],
					[Vector3(46, -23, -138), Vector3(41.4, -23, -138), [PIOCHEUR, PORTE_LANTERNE, OMBRE_RAPIDE]]]},
		]},
]
## Les étapes : une par salle (1 à 4), puis le boss. À chacune, sa porte (là où
## l'on reprend) et son nom.
const ETAPE_DU_BOSS: int = 5
const PORTES: Array[Array] = [
	[Vector3(0, 0, 0), "l'entrée de la mine"],
	[Vector3(0, 0, -27.4), "la porte du puits"],
	[Vector3(0, -14.05, -64.6), "la porte de la galerie noire"],
	[Vector3(24, -19.65, -106.8), "la porte de la grande veine"],
	[Vector3(24, -27, -165.0), "la porte de la fonderie"],
]
## Une créature tombée ne revient pas à moins de cette distance du héros.
const ECART_AU_RETOUR: float = 5.0
## Un endroit compte comme « le dernier sol » après tant d'images de suite les
## pieds par terre : frôler une poutre en tombant ne compte pas.
const IMAGES_AU_SOL: int = 12

# Le dernier endroit où le héros avait les pieds au sol, et chaque créature.
var _dernier_sol: Vector3 = Vector3.ZERO
var _derniers_sols: Dictionary = {}
var _images_au_sol: Dictionary = {}
var _salles: Array[SalleMine] = []
var _piliers: Array[PilierFonderie] = []
var _coulees: Array[CouleeMetal] = []
var _entree_du_boss: EntreeDuContremaitre = null
# L'étape où l'on en était en arrivant (0 = on commence la mine).
var _etape: int = 0

@onready var _navigation: NavigationRegion3D = $Navigation
@onready var _depart_heros: Marker3D = $DepartHeros
@onready var _ambiance: AmbianceMine = $Ambiance
@onready var _retours_au_bord: Node3D = $RetoursAuBord


func _ready() -> void:
	_etape = mini(Partie.etape_du_donjon(name), PORTES.size())
	if _etape > 0:
		_depart_heros.position = PORTES[_etape - 1][0]
	_dernier_sol = _depart_heros.global_position
	_preparer_la_fonderie()   # avant la carte des chemins : elle contourne les piliers
	_navigation.bake_navigation_mesh(true)
	for i: int in SALLES.size():
		var salle := SalleMine.new()
		salle.configurer(i + 1, SALLES[i], [] as Array[PackedScene])
		if salle.numero < _etape:
			salle.laisser_nettoyee()
		salle.salle_fermee.connect(Partie.noter_l_etape)
		salle.salle_terminee.connect(func(numero: int) -> void: Partie.noter_l_etape(numero + 1))
		add_child(salle)
		_salles.append(salle)
	_entree_du_boss = EntreeDuContremaitre.new()
	add_child(_entree_du_boss)


## Vrai si le héros revient affronter le boss : son entrée est la version courte.
func est_une_revanche() -> bool:
	return _etape == ETAPE_DU_BOSS


## On rentre sans avoir fini : répond la ville où aller (une clé de `Sauvegarde.VILLES`).
## Le héros y arrivera devant l'entrée de la mine.
func preparer_le_retour() -> String:
	Brumefer.vient_de_la_mine = true
	return "Brumefer"


## Là où l'on reprend si l'on tombe maintenant (pour l'écran de défaite).
func lieu_de_reprise() -> String:
	return PORTES[clampi(Partie.etape_du_donjon(name), 1, PORTES.size()) - 1][1]


## Les salles de combat, dans l'ordre de la descente.
func salles() -> Array[SalleMine]:
	return _salles


## Le combat de la fonderie, avec son boss.
func entree_du_boss() -> EntreeDuContremaitre:
	return _entree_du_boss


## Les quatre piliers de la fonderie, entiers ou cassés.
func piliers() -> Array[PilierFonderie]:
	return _piliers


## Les coulées de métal, à ouvrir (`couler`) et à arrêter (`refroidir`).
func coulees() -> Array[CouleeMetal]:
	return _coulees


## Appelé par `Prechauffage` au chargement : les effets propres à la mine.
func montrer_ses_effets(devant: Vector3) -> Array[Node3D]:
	return [PilierFonderie.montrer_un_apercu(self, devant)]


func _preparer_la_fonderie() -> void:
	for i: int in COINS_DES_PILIERS.size():
		var coin: Vector2 = COINS_DES_PILIERS[i]
		var pied: Vector3 = FONDERIE + Vector3(coin.x, 0.0, coin.y) * ECART_DES_PILIERS
		var entier := $Navigation/Decor.find_child("Pilier%d_Fonderie" % (i + 1), true, false) as MeshInstance3D
		var lampe: Light3D = _ambiance.lampe_pres_de(pied + LAMPE_DU_PILIER * Vector3(1, 1, -coin.y))
		_piliers.append(PilierFonderie.poser(_navigation, pied, entier, lampe))
	for bac: Vector3 in BACS_DE_FONTE:
		var coulee := CouleeMetal.new()
		add_child(coulee)
		coulee.global_position = FONDERIE + bac
		_coulees.append(coulee)


func _physics_process(_delta: float) -> void:
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if heros != null and _tient_au_sol(heros):
		_dernier_sol = heros.global_position
	for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var ennemi: Ennemi = noeud as Ennemi
		if ennemi != null and (_tient_au_sol(ennemi) or not _derniers_sols.has(ennemi.get_instance_id())):
			_derniers_sols[ennemi.get_instance_id()] = ennemi.global_position


func _tient_au_sol(corps: CharacterBody3D) -> bool:
	var numero: int = corps.get_instance_id()
	_images_au_sol[numero] = _images_au_sol.get(numero, 0) + 1 if corps.is_on_floor() else 0
	return _images_au_sol[numero] >= IMAGES_AU_SOL


# Quelqu'un est tombé : on le repose au bord, là où il marchait en dernier.
func _on_vide_body_entered(corps: Node3D) -> void:
	if corps is Heros:
		var bord: Marker3D = _bord_le_plus_proche(_dernier_sol, Vector3.INF)
		(corps as Heros).teleporter.call_deferred(bord.global_position, -bord.global_basis.z)
	elif corps is Ennemi and not (corps as Ennemi).est_mort:
		_remonter.call_deferred(corps as Ennemi)


func _remonter(ennemi: Ennemi) -> void:
	if not is_instance_valid(ennemi) or ennemi.est_mort:
		return
	var heros: Node3D = get_tree().get_first_node_in_group(&"heros") as Node3D
	var loin_de: Vector3 = heros.global_position if heros != null else Vector3.INF
	var sol: Vector3 = _derniers_sols.get(ennemi.get_instance_id(), ennemi.global_position)
	ennemi.velocity = Vector3.ZERO
	ennemi.global_position = _bord_le_plus_proche(sol, loin_de).global_position
	ennemi.reset_physics_interpolation()


# Le repère le plus proche de `sol`, mais pas à côté de `loin_de`.
func _bord_le_plus_proche(sol: Vector3, loin_de: Vector3) -> Marker3D:
	var plus_proche: Marker3D = _depart_heros
	var distance: float = INF
	for repere: Marker3D in _retours_au_bord.get_children():
		if loin_de != Vector3.INF and repere.global_position.distance_to(loin_de) < ECART_AU_RETOUR:
			continue
		var ecart: float = repere.global_position.distance_to(sol)
		if ecart < distance:
			distance = ecart
			plus_proche = repere
	return plus_proche


# On ressort de la mine : Brumefer nous posera devant son entrée.
func _on_portail_du_retour_body_entered(_corps: Node3D) -> void:
	Brumefer.vient_de_la_mine = true

extends Node3D
class_name DonjonVille
## DonjonVille : le premier donjon, « Ville en ruine » (rang E).
##
## Un couloir droit de 22 unités de large. On avance vers -Z :
## l'entrée, trois salles de combat (5, 7 puis 9 créatures), puis la salle du
## boss. Le décor est fabriqué au lancement avec le kit `KitDecor`, et tout ce
## qui est solide est posé sous le nœud `Navigation` pour que les créatures
## trouvent leur chemin (voir ARCHITECTURE.md, « Les chemins »).
##
## Pour changer la taille du couloir ou le nombre de créatures : les constantes
## juste en dessous. Pour ajouter un obstacle : une ligne dans `_poser_obstacles`.
##
## LE BOSS : il n'existe pas encore (tâche 16). Le Marker3D `EmplacementBoss`
## marque l'endroit où il apparaîtra. En attendant, le portail de sortie
## s'ouvre quelques secondes après l'entrée dans la salle du boss.

const RODEUR: PackedScene = preload("res://scenes/ennemis/rodeur/rodeur.tscn")
const OMBRE_RAPIDE: PackedScene = preload("res://scenes/ennemis/ombre_rapide/ombre_rapide.tscn")
const COLOSSE: PackedScene = preload("res://scenes/ennemis/colosse/colosse.tscn")
const MAGE_NEANT: PackedScene = preload("res://scenes/ennemis/mage_neant/mage_neant.tscn")
const PORTAIL_ZONE: PackedScene = preload("res://scenes/zones/portail_zone/portail_zone.tscn")
const ZONE_DE_RETOUR: String = "res://scenes/zones/salle_test/salle_test.tscn"

const LARGEUR: float = 22.0
const HAUTEUR_MUR: float = 8.0
const LONGUEUR_ENTREE: float = 12.0
const LONGUEUR_SALLE: float = 22.0
const LONGUEUR_SALLE_BOSS: float = 30.0
## Derrière le point de départ, un mur ferme le couloir.
const RECUL_DEPART: float = 4.0
const PAS_DECOR: float = 4.0
const DELAI_SORTIE_SANS_BOSS: float = 5.0

## Les créatures de chaque salle. Cahier des charges : 5 + 2 × (salle − 1)
## créatures dans le donjon 1 ; Rôdeurs et Ombres dès la salle 1, Mages à
## partir de la salle 2, Colosses à partir de la salle 3.
const SALLES: Array[Dictionary] = [
	{RODEUR: 3, OMBRE_RAPIDE: 2},
	{RODEUR: 3, OMBRE_RAPIDE: 2, MAGE_NEANT: 2},
	{RODEUR: 3, OMBRE_RAPIDE: 3, MAGE_NEANT: 2, COLOSSE: 1},
]

var _z_fin: float = 0.0
var _z_salle_boss: float = 0.0
var _est_boss_lance: bool = false

@onready var _navigation: NavigationRegion3D = $Navigation


func _ready() -> void:
	_z_salle_boss = -(LONGUEUR_ENTREE + LONGUEUR_SALLE * SALLES.size())
	_z_fin = _z_salle_boss - LONGUEUR_SALLE_BOSS
	_poser_sol_et_murs()
	_poser_obstacles()
	_poser_lampadaires()
	_creer_salles()
	_creer_salle_du_boss()
	_navigation.bake_navigation_mesh()


func _poser_sol_et_murs() -> void:
	var z_haut: float = RECUL_DEPART
	var longueur: float = z_haut - _z_fin
	var z_milieu: float = (z_haut + _z_fin) / 2.0
	# Les collisions : une grande boîte pour le sol, une par mur.
	_ajouter_boite_solide("Sol", Vector3(LARGEUR + 4.0, 1.0, longueur),
			Vector3(0.0, -0.5, z_milieu))
	for cote: float in [-1.0, 1.0]:
		_ajouter_boite_solide("MurCote", Vector3(1.0, HAUTEUR_MUR, longueur),
				Vector3(cote * (LARGEUR / 2.0 + 0.4), HAUTEUR_MUR / 2.0, z_milieu))
	_ajouter_boite_solide("MurFond", Vector3(LARGEUR + 2.0, HAUTEUR_MUR, 1.0),
			Vector3(0.0, HAUTEUR_MUR / 2.0, _z_fin - 0.4))
	_ajouter_boite_solide("MurDepart", Vector3(LARGEUR + 2.0, HAUTEUR_MUR, 1.0),
			Vector3(0.0, HAUTEUR_MUR / 2.0, z_haut + 0.4))

	# Le dessin : des dalles au sol, des pans de mur sur les côtés.
	var decor: Node3D = Node3D.new()
	decor.name = "Decor"
	add_child(decor)
	var nb_lignes: int = ceili(longueur / PAS_DECOR)
	for ligne: int in nb_lignes:
		var z: float = z_haut - PAS_DECOR / 2.0 - ligne * PAS_DECOR
		for colonne: int in 6:
			var nom: String = "dalle_fissuree" if (ligne * 7 + colonne * 3) % 11 == 0 else "dalle_sol"
			_poser(decor, KitDecor.piece(nom), Vector3(-10.0 + colonne * PAS_DECOR, 0.0, z))
		var mur: String = "mur_fenetre" if ligne % 3 == 1 else "mur_ruine"
		# Le côté « beau » du mur regarde vers l'intérieur du couloir.
		_poser(decor, KitDecor.piece(mur), Vector3(-LARGEUR / 2.0 - 0.4, 0.0, z), 90.0)
		_poser(decor, KitDecor.piece(mur), Vector3(LARGEUR / 2.0 + 0.4, 0.0, z), -90.0)
	for colonne: int in 6:
		var x: float = -10.0 + colonne * PAS_DECOR
		_poser(decor, KitDecor.piece("mur_ruine"), Vector3(x, 0.0, _z_fin - 0.4))
		_poser(decor, KitDecor.piece("mur_ruine"), Vector3(x, 0.0, z_haut + 0.4), 180.0)


func _poser_obstacles() -> void:
	# Chaque ligne : pièce, x, z, rotation en degrés. Les obstacles restent sur
	# les côtés : le milieu du couloir reste libre pour se battre.
	var obstacles: Array = [
		["epave_voiture", -7.5, -3.0, 90.0],
		["pilier_casse", 8.5, -4.0, 0.0],
		["gravats", 7.0, -9.0, 20.0],
		["barriere_beton", -9.0, -8.0, 90.0],
		# Salle 1 : z de -12 à -34
		["pilier", -8.0, -17.0, 0.0], ["pilier", 8.0, -17.0, 0.0],
		["caisse", -9.0, -23.0, 15.0], ["caisse", -9.0, -24.4, -10.0],
		["gravats", 7.5, -27.0, 70.0],
		["pilier_casse", -7.5, -31.0, 0.0],
		# Salle 2 : z de -34 à -56
		["epave_voiture", 8.0, -38.0, 95.0],
		["pilier", -8.0, -42.0, 0.0], ["pilier", 8.0, -46.0, 0.0],
		["barriere_beton", -4.0, -45.0, 0.0],
		["gravats", -8.0, -50.0, 130.0],
		["caisse", 9.0, -52.0, 30.0],
		# Salle 3 : z de -56 à -78
		["pilier", -8.0, -60.0, 0.0], ["pilier", 8.0, -60.0, 0.0],
		["pilier_casse", 0.0, -66.0, 0.0],
		["epave_voiture", -8.0, -70.0, 85.0],
		["gravats", 8.0, -72.0, 0.0],
		["barriere_beton", 5.0, -66.0, 0.0],
		# Salle du boss : z de -78 à -108
		["pilier", -8.0, -86.0, 0.0], ["pilier", 8.0, -86.0, 0.0],
		["pilier", -8.0, -98.0, 0.0], ["pilier", 8.0, -98.0, 0.0],
		["gravats", 0.0, -92.0, 45.0],
	]
	for ligne: Array in obstacles:
		var corps: StaticBody3D = KitDecor.solide(ligne[0])
		_navigation.add_child(corps)
		corps.position = Vector3(ligne[1], 0.0, ligne[2])
		corps.rotation_degrees.y = ligne[3]


func _poser_lampadaires() -> void:
	var z: float = -6.0
	var cote: float = -1.0
	while z > _z_fin + 4.0:
		var lampadaire: Node3D = KitDecor.piece("lampadaire")
		add_child(lampadaire)
		lampadaire.position = Vector3(cote * (LARGEUR / 2.0 - 0.8), 0.0, z)
		# Le bras du lampadaire va vers +X : on le retourne du côté droit.
		lampadaire.rotation_degrees.y = 0.0 if cote < 0.0 else 180.0
		var lumiere: OmniLight3D = OmniLight3D.new()
		lumiere.light_color = Color(1.0, 0.7, 0.4)
		lumiere.light_energy = 2.0
		lumiere.omni_range = 16.0
		lumiere.position = Vector3(cote * (LARGEUR / 2.0 - 0.8) - cote * 0.95, 4.5, z)
		add_child(lumiere)
		z -= 14.0
		cote = -cote


func _creer_salles() -> void:
	for i: int in SALLES.size():
		var liste: Array[PackedScene] = []
		var composition: Dictionary = SALLES[i]
		for scene: PackedScene in composition:
			for n: int in composition[scene]:
				liste.append(scene)
		liste.shuffle()
		var salle: SalleDonjon = SalleDonjon.new()
		salle.configurer(i + 1, -(LONGUEUR_ENTREE + LONGUEUR_SALLE * i), LONGUEUR_SALLE, liste)
		add_child(salle)


func _creer_salle_du_boss() -> void:
	var emplacement: Marker3D = Marker3D.new()
	emplacement.name = "EmplacementBoss"
	emplacement.position = Vector3(0.0, 0.0, _z_fin + 6.0)
	emplacement.rotation_degrees.y = 0.0   # regarde vers -Z ; le boss se tournera vers le héros
	add_child(emplacement)

	var seuil: Area3D = Area3D.new()
	seuil.name = "SeuilBoss"
	seuil.collision_layer = 1 << 6
	seuil.collision_mask = 1 << 1
	var forme: BoxShape3D = BoxShape3D.new()
	forme.size = Vector3(LARGEUR, 4.0, 1.0)
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = forme
	collision.position = Vector3(0.0, 2.0, _z_salle_boss - 4.0)
	seuil.add_child(collision)
	seuil.body_entered.connect(_on_seuil_boss_franchi)
	add_child(seuil)


func _on_seuil_boss_franchi(_corps: Node3D) -> void:
	if _est_boss_lance:
		return
	_est_boss_lance = true
	var annonce: Label3D = Label3D.new()
	annonce.text = "Ici, le Chevalier du Néant\n(boss pas encore fabriqué)"
	annonce.pixel_size = 0.02
	annonce.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	annonce.no_depth_test = true
	annonce.position = Vector3(0.0, 6.0, _z_fin + 6.0)
	add_child(annonce)
	await get_tree().create_timer(DELAI_SORTIE_SANS_BOSS).timeout
	var sortie: PortailZone = PORTAIL_ZONE.instantiate() as PortailZone
	sortie.zone = ZONE_DE_RETOUR
	sortie.titre = "Retour au QG"
	add_child(sortie)
	sortie.position = Vector3(0.0, 0.0, _z_fin + 10.0)
	annonce.text = "Portail de sortie ouvert"


func _ajouter_boite_solide(nom: String, taille: Vector3, position_boite: Vector3) -> void:
	var corps: StaticBody3D = StaticBody3D.new()
	corps.name = nom
	corps.collision_layer = 1
	corps.collision_mask = 0
	var forme: BoxShape3D = BoxShape3D.new()
	forme.size = taille
	var collision: CollisionShape3D = CollisionShape3D.new()
	collision.shape = forme
	corps.add_child(collision)
	corps.position = position_boite
	_navigation.add_child(corps)


func _poser(parent: Node3D, noeud: Node3D, position_noeud: Vector3, rotation_y: float = 0.0) -> void:
	parent.add_child(noeud)
	noeud.position = position_noeud
	noeud.rotation_degrees.y = rotation_y

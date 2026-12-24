extends Node3D
class_name Chateau
## Chateau : le château abandonné, le donjon qu'on nettoie salle par salle.
##
## On arrive au crépuscule au pied du château, on passe le pont-levis et la
## porte, puis on nettoie quatre salles (la cour, le grand hall, la galerie à
## l'étage, la crypte) avant la salle du trône et le Chevalier du Néant.
##
## Le décor vient d'un seul fichier fabriqué par Blender
## (`assets/modeles/scripts_blender/chateau.py`). Ce script :
##   - remplace ses matières par les vraies textures (`ChateauMatieres`) ;
##   - allume les feux, les lustres et les bougies, pose les rayons de lune et
##     la lueur des cristaux, là où Blender a laissé des repères vides
##     (`Torche_01`, `Brasero_03`, `Rayon_02`...) ;
##   - fabrique les salles de combat (`SalleChateau`, tableau SALLES) ;
##   - rend solides les objets du décor (gravats, rochers, chaises...) avec les
##     boîtes de `decor_solide.tscn`, fabriquées par l'outil
##     `scenes/outils/controle_decor/` (option `--generer`). Si le décor
##     change, on relance l'outil ;
##   - calcule la carte des chemins des créatures (le navmesh), qui contourne
##     tout ce qui est solide ;
##   - lance l'entrée du boss (`EntreeDuBoss`) quand on entre dans la salle du
##     trône, et ouvre le portail du retour quand il est vaincu ;
##   - reprend là où le héros en était (`Partie.etapes_des_donjons`) : il arrive à
##     la porte de la salle à faire, celles d'avant sont vides.
##
## Les positions sont celles de Godot : l'avant est -Z. Dans Blender, c'est
## +Y : un point (x, y, z) de Blender est (x, z, -y) ici.

const RODEUR: PackedScene = preload("res://scenes/ennemis/rodeur/rodeur.tscn")
const OMBRE_RAPIDE: PackedScene = preload("res://scenes/ennemis/ombre_rapide/ombre_rapide.tscn")
const COLOSSE: PackedScene = preload("res://scenes/ennemis/colosse/colosse.tscn")
const MAGE_NEANT: PackedScene = preload("res://scenes/ennemis/mage_neant/mage_neant.tscn")
const GARDE: PackedScene = preload("res://scenes/ennemis/garde_maudite/garde_maudite.tscn")
const DECOR_SOLIDE: PackedScene = preload("res://scenes/zones/chateau/decor_solide.tscn")
const PORTAIL_ZONE: PackedScene = preload("res://scenes/zones/portail_zone/portail_zone.tscn")
const ZONE_DE_RETOUR: String = "res://scenes/zones/ville_accueil/ville_accueil.tscn"

## Les salles de combat. Pour chacune : son nom, le seuil (une bande
## invisible : quand le héros la franchit, la salle se ferme), les herses
## [centre au sol, largeur, hauteur], l'endroit de l'annonce, et les
## APPARITIONS : comment les ennemis entrent en scène, sans portail (voir
## `apparitions.gd`) :
##   - STATUE   un garde maudit figé sur son socle s'éveille (`point` : le
##              dessus du socle, `regard` : vers où il descend) ;
##   - SAUT     des créatures sautent de `depart` (balcon, rempart) à `arrivee` ;
##   - FISSURE  des créatures sortent d'une fissure de cristal (`point`, dans
##              le mur) vers `sortie` ;
##   - TOMBEAU  le couvercle d'un tombeau (`couvercle`, un objet du décor)
##              tombe et une créature en sort vers `sortie`.
## Cahier des charges : de plus en plus nombreuses, Mages dès la salle 2,
## Colosses dès la salle 3.
var SALLES: Array[Dictionary] = [
	{"nom": "La cour", "seuil": Vector3(0, 2, -5), "taille_seuil": Vector3(30, 4, 1),
		"herses": [[Vector3(0, 0, -0.3), 6.2, 7.5], [Vector3(0, 0, -29.9), 6.2, 7.5]],
		"annonce": Vector3(0, 7, -15),
		"apparitions": [
			_statue(Vector3(-14.6, 0.5, -7), Vector3.RIGHT), _statue(Vector3(-14.6, 0.5, -19), Vector3.RIGHT),
			_statue(Vector3(14.6, 0.5, -11), Vector3.LEFT), _statue(Vector3(14.6, 0.5, -23), Vector3.LEFT),
			{"sorte": Apparitions.Sorte.SAUT, "scenes": [RODEUR], "depart": Vector3(-15.2, 11.3, -14),
				"arrivee": Vector3(-10.5, 0, -14)},
			{"sorte": Apparitions.Sorte.SAUT, "scenes": [RODEUR], "depart": Vector3(15.2, 11.3, -26),
				"arrivee": Vector3(10.5, 0, -26)},
		]},
	{"nom": "Le grand hall", "seuil": Vector3(0, 2, -36), "taille_seuil": Vector3(26, 4, 1),
		"herses": [[Vector3(0, 0, -32.1), 6.2, 7.5], [Vector3(0, 6.4, -66.1), 6.2, 6.0]],
		"annonce": Vector3(0, 9, -42),
		"apparitions": [
			_statue(Vector3(-11.8, 0.5, -39), Vector3.RIGHT), _statue(Vector3(11.8, 0.5, -39), Vector3.LEFT),
			_statue(Vector3(-11.8, 0.5, -59), Vector3.RIGHT), _statue(Vector3(11.8, 0.5, -59), Vector3.LEFT),
			{"sorte": Apparitions.Sorte.SAUT, "scenes": [OMBRE_RAPIDE, MAGE_NEANT],
				"depart": Vector3(-9.6, 6.4, -45), "arrivee": Vector3(-5.5, 0, -45)},
			{"sorte": Apparitions.Sorte.SAUT, "scenes": [OMBRE_RAPIDE, MAGE_NEANT],
				"depart": Vector3(9.6, 6.4, -53), "arrivee": Vector3(5.5, 0, -53)},
		]},
	{"nom": "La galerie", "seuil": Vector3(0, 8.4, -72), "taille_seuil": Vector3(14, 4, 1),
		"herses": [[Vector3(0, 6.4, -68.1), 6.2, 6.0], [Vector3(0, 6.4, -93.5), 3.8, 4.6]],
		"annonce": Vector3(0, 13, -80),
		"apparitions": [
			{"sorte": Apparitions.Sorte.FISSURE, "scenes": [RODEUR, OMBRE_RAPIDE, MAGE_NEANT, RODEUR],
				"point": Vector3(-7.7, 6.4, -81), "sortie": Vector3(-4.2, 6.4, -81)},
			{"sorte": Apparitions.Sorte.FISSURE, "scenes": [COLOSSE, RODEUR, OMBRE_RAPIDE, MAGE_NEANT],
				"point": Vector3(7.7, 6.4, -81), "sortie": Vector3(4.2, 6.4, -81)},
		]},
	{"nom": "La crypte", "seuil": Vector3(0, -1, -110), "taille_seuil": Vector3(18, 4, 1),
		"herses": [[Vector3(0, -3, -106.1), 3.8, 4.0], [Vector3(0, -3, -127.9), 6.2, 5.0]],
		"annonce": Vector3(0, 1.8, -116),
		"apparitions": [
			{"sorte": Apparitions.Sorte.TOMBEAU, "scenes": [GARDE], "couvercle": "Couvercle_G110",
				"sortie": Vector3(-5.0, -3, -110)},
			{"sorte": Apparitions.Sorte.TOMBEAU, "scenes": [RODEUR], "couvercle": "Couvercle_D110",
				"sortie": Vector3(5.0, -3, -110)},
			{"sorte": Apparitions.Sorte.TOMBEAU, "scenes": [RODEUR], "couvercle": "Couvercle_G124",
				"sortie": Vector3(-5.0, -3, -124)},
			{"sorte": Apparitions.Sorte.TOMBEAU, "scenes": [GARDE], "couvercle": "Couvercle_D124",
				"sortie": Vector3(5.0, -3, -124)},
			{"sorte": Apparitions.Sorte.FISSURE, "scenes": [OMBRE_RAPIDE, MAGE_NEANT],
				"point": Vector3(-9.3, -3, -118), "sortie": Vector3(-6.2, -3, -118)},
			{"sorte": Apparitions.Sorte.FISSURE, "scenes": [COLOSSE, OMBRE_RAPIDE],
				"point": Vector3(8.9, -3, -125), "sortie": Vector3(5.8, -3, -125)},
		]},
]


# Une statue de garde maudit sur son socle.
static func _statue(point: Vector3, regard: Vector3) -> Dictionary:
	return {"sorte": Apparitions.Sorte.STATUE, "scene": GARDE, "point": point, "regard": regard}

## Les étapes : une par salle (1 à 4), puis le boss, puis son butin s'il n'a pas
## encore été pris. À chacune, sa porte (là où l'on reprend) et son nom.
const ETAPE_DU_BOSS: int = 5
const ETAPE_DU_BUTIN: int = 6
const PORTES: Array[Array] = [
	[Vector3(0, 0, 3.0), "la porte de la cour"],
	[Vector3(0, 0, -31.0), "la porte du grand hall"],
	[Vector3(0, 6.4, -67.1), "la porte de la galerie"],
	[Vector3(0, -3, -104.6), "la porte de la crypte"],
	[Vector3(0, 0, -140.5), "la porte de la salle du trône"],
	[Vector3(0, 0, -140.5), "la porte de la salle du trône"],
]

## La salle du trône : la bande qui lance l'entrée du boss.
const SEUIL_DU_TRONE: Vector3 = Vector3(0, 2, -147)
const TAILLE_SEUIL_DU_TRONE: Vector3 = Vector3(28, 4, 2)
## Les feux de la salle du trône sont ceux au-delà de cette profondeur.
const DEBUT_SALLE_DU_TRONE: float = -142.5
const POSITION_DU_RETOUR: Vector3 = Vector3(0, 0, -158)
## Le coffre du butin, à côté du portail de sortie (voir `Coffre`).
const POSITION_DU_COFFRE: Vector3 = Vector3(-3.4, 0, -155.5)
const DELAI_SORTIE_APRES_BOSS: float = 3.0

## Les battants de la grande porte bougent : leur boîte solide bouge avec eux.
const BATTANTS: Array[String] = ["PorteTroneG", "PorteTroneD"]

## La lumière.
const COULEUR_LUNE: Color = Color(0.58, 0.7, 1.0)
const FORCE_RAYON: float = 7.0
const COULEUR_CRISTAL: Color = Color("9b4dff")
## Les feux qui font des ombres (les autres n'en font pas : c'est coûteux).
const FEUX_AVEC_OMBRES: Array[String] = ["Brasero_01", "Brasero_02", "Brasero_03", "Brasero_04"]

## La poussière qui flotte dans chaque lieu : [centre, taille, nombre].
const POUSSIERES: Array = [
	[Vector3(0, 4, -15), Vector3(30, 8, 30), 220],
	[Vector3(0, 7, -48), Vector3(26, 14, 34), 380],
	[Vector3(0, 10, -81), Vector3(14, 8, 26), 220],
	[Vector3(0, -0.5, -116), Vector3(18, 5, 22), 180],
	[Vector3(0, 9, -164), Vector3(30, 18, 44), 480],
]

## Les feux de la salle du trône, pour la cinématique (du plus proche de la
## porte au plus proche du trône).
var torches_du_trone: Array[Flamme] = []
var braseros_du_trone: Array[Flamme] = []
var cristaux_du_trone: Array[OmniLight3D] = []

var _salles: Array[SalleChateau] = []
var _cristaux: Array[OmniLight3D] = []
var _est_boss_lance: bool = false
# L'étape où l'on en était en arrivant (0 = on commence le château).
var _etape: int = 0

@onready var _navigation: NavigationRegion3D = $Navigation
@onready var _decor: Node3D = $Navigation/Decor
@onready var _entree_du_boss: EntreeDuBoss = $EntreeDuBoss


func _ready() -> void:
	_etape = mini(Partie.etape_du_donjon(name), PORTES.size())
	if _etape > 0:
		($DepartHeros as Marker3D).position = PORTES[_etape - 1][0]
	ChateauMatieres.habiller(_decor)
	_regler_les_ombres()
	_allumer_le_decor()
	_creer_les_salles()
	_creer_le_seuil_du_trone()
	_poser_la_poussiere()
	if _etape == ETAPE_DU_BUTIN:
		_est_boss_lance = true
		_entree_du_boss.est_vide = true
		_ouvrir_la_sortie()
	_entree_du_boss.boss_vaincu.connect(_on_boss_vaincu)
	# Avant de calculer la carte : elle doit contourner ces boîtes.
	_navigation.add_child(DECOR_SOLIDE.instantiate())
	_rendre_les_battants_solides()
	_navigation.bake_navigation_mesh(true)


func _process(_delta: float) -> void:
	# Les cristaux du Néant respirent doucement.
	var t: float = Time.get_ticks_msec() / 1000.0
	for i: int in _cristaux.size():
		var cristal: OmniLight3D = _cristaux[i]
		if not cristal.has_meta(&"fige"):
			cristal.light_energy = 1.6 + 0.6 * sin(t * 1.7 + i * 1.3)


# Les petits morceaux du décor ne font pas d'ombre (gros gain de vitesse) ;
# le lointain non plus.
func _regler_les_ombres() -> void:
	for maillage: MeshInstance3D in _decor.find_children("*", "MeshInstance3D", true, false):
		if maillage.name.begins_with("Decor_Lointain"):
			maillage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _rendre_les_battants_solides() -> void:
	for nom: String in BATTANTS:
		var battant: MeshInstance3D = _decor.get_node_or_null(nom) as MeshInstance3D
		if battant == null:
			continue
		var boite: AABB = battant.get_aabb()
		var forme := BoxShape3D.new()
		forme.size = boite.size
		var collision := CollisionShape3D.new()
		collision.shape = forme
		collision.position = boite.get_center()
		var corps := StaticBody3D.new()
		corps.collision_mask = 0
		corps.add_child(collision)
		battant.add_child(corps)


# Des feux, des lumières et des rayons là où Blender a posé des repères.
func _allumer_le_decor() -> void:
	var torches: Array[Flamme] = []
	var braseros: Array[Flamme] = []
	for repere: Node in _decor.get_children():
		var nom: String = repere.name
		var point: Node3D = repere as Node3D
		if point == null:
			continue
		if nom.begins_with("Torche"):
			var feu: Flamme = _poser_feu(point, Flamme.Sorte.TORCHE)
			if point.global_position.z < DEBUT_SALLE_DU_TRONE:
				torches.append(feu)
		elif nom.begins_with("Brasero"):
			var est_au_trone: bool = point.global_position.z < DEBUT_SALLE_DU_TRONE
			var feu: Flamme = _poser_feu(point, Flamme.Sorte.BRASERO, est_au_trone or nom in FEUX_AVEC_OMBRES)
			if est_au_trone:
				braseros.append(feu)
		elif nom.begins_with("Lustre"):
			_poser_feu(point, Flamme.Sorte.LUSTRE)
		elif nom.begins_with("Bougies"):
			_poser_feu(point, Flamme.Sorte.BOUGIES)
		elif nom.begins_with("Rayon"):
			_poser_rayon(point)
		elif nom.begins_with("Cristal"):
			var lueur: OmniLight3D = _poser_lueur_de_cristal(point)
			if point.global_position.z < DEBUT_SALLE_DU_TRONE:
				cristaux_du_trone.append(lueur)
	# Du plus proche de la porte au plus proche du trône.
	torches.sort_custom(func(a: Flamme, b: Flamme) -> bool: return a.global_position.z > b.global_position.z)
	braseros.sort_custom(func(a: Flamme, b: Flamme) -> bool: return a.global_position.z > b.global_position.z)
	torches_du_trone = torches
	braseros_du_trone = braseros


func _poser_feu(point: Node3D, sorte: Flamme.Sorte, ombres: bool = false) -> Flamme:
	var feu: Flamme = Flamme.creer(sorte, ombres)
	point.add_child(feu)
	return feu


# Un rayon de lune qui entre par une fenêtre : un projecteur froid, que le
# brouillard rend visible.
func _poser_rayon(point: Node3D) -> void:
	var rayon := SpotLight3D.new()
	rayon.light_color = COULEUR_LUNE
	rayon.light_energy = FORCE_RAYON
	rayon.spot_range = 40.0
	rayon.spot_angle = 13.0
	rayon.spot_angle_attenuation = 0.6
	rayon.light_volumetric_fog_energy = 4.0
	rayon.shadow_enabled = true
	point.add_child(rayon)


func _poser_lueur_de_cristal(point: Node3D) -> OmniLight3D:
	var lueur := OmniLight3D.new()
	lueur.light_color = COULEUR_CRISTAL
	lueur.light_energy = 1.8
	lueur.omni_range = 7.0
	lueur.light_volumetric_fog_energy = 2.0
	point.add_child(lueur)
	_cristaux.append(lueur)
	return lueur


func _creer_les_salles() -> void:
	for i: int in SALLES.size():
		var fiche: Dictionary = SALLES[i]
		var liste: Array[PackedScene] = []
		var composition: Dictionary = fiche.get("creatures", {})
		for scene: PackedScene in composition:
			for n: int in composition[scene]:
				liste.append(scene)
		liste.shuffle()
		var salle := SalleChateau.new()
		salle.configurer(i + 1, fiche, liste)
		if salle.numero < _etape:
			salle.laisser_nettoyee()
		salle.salle_fermee.connect(Partie.noter_l_etape)
		salle.salle_terminee.connect(func(numero: int) -> void: Partie.noter_l_etape(numero + 1))
		add_child(salle)
		_salles.append(salle)


func _creer_le_seuil_du_trone() -> void:
	var seuil := Area3D.new()
	seuil.name = "SeuilDuTrone"
	seuil.collision_layer = 1 << 6
	seuil.collision_mask = 1 << 1
	var forme := BoxShape3D.new()
	forme.size = TAILLE_SEUIL_DU_TRONE
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position = SEUIL_DU_TRONE
	seuil.add_child(collision)
	seuil.body_entered.connect(_on_seuil_du_trone_franchi)
	add_child(seuil)


# Des grains de poussière qui flottent dans l'air et brillent dans la lumière.
func _poser_la_poussiere() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.025
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = Flamme._texture_de_tache()
	quad.material = matiere
	for fiche: Array in POUSSIERES:
		var poussiere := GPUParticles3D.new()
		poussiere.amount = fiche[2]
		poussiere.lifetime = 14.0
		poussiere.preprocess = 14.0
		poussiere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		poussiere.visibility_aabb = AABB(-fiche[1] / 2.0, fiche[1])
		var process := ParticleProcessMaterial.new()
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		process.emission_box_extents = fiche[1] / 2.0
		process.direction = Vector3(0.3, 0.1, 0.2)
		process.spread = 180.0
		process.initial_velocity_min = 0.02
		process.initial_velocity_max = 0.12
		process.gravity = Vector3(0.0, -0.005, 0.0)
		process.turbulence_enabled = true
		process.turbulence_noise_strength = 0.3
		process.turbulence_noise_speed_random = 0.2
		process.scale_min = 0.5
		process.scale_max = 1.6
		var rampe := GradientTexture1D.new()
		rampe.gradient = Gradient.new()
		rampe.gradient.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
		rampe.gradient.colors = PackedColorArray([Color(0.9, 0.85, 0.75, 0.0), Color(0.9, 0.85, 0.75, 0.35),
				Color(0.9, 0.85, 0.75, 0.35), Color(0.9, 0.85, 0.75, 0.0)])
		process.color_ramp = rampe
		poussiere.process_material = process
		poussiere.draw_pass_1 = quad
		poussiere.position = fiche[0]
		add_child(poussiere)


func _on_seuil_du_trone_franchi(corps: Node3D) -> void:
	if _est_boss_lance or not corps is Heros:
		return
	_est_boss_lance = true
	Partie.noter_l_etape(ETAPE_DU_BOSS)
	# On recommence le combat : la version courte.
	_entree_du_boss.lancer(corps as Heros, self, _etape == ETAPE_DU_BOSS)


## On rentre sans avoir fini : répond la ville où aller (une clé de `Sauvegarde.VILLES`).
func preparer_le_retour() -> String:
	return "VilleAccueil"


## Là où l'on reprend si l'on tombe maintenant (pour l'écran de défaite).
func lieu_de_reprise() -> String:
	return PORTES[clampi(Partie.etape_du_donjon(name), 1, PORTES.size()) - 1][1]


func _on_boss_vaincu() -> void:
	# Noté tout de suite : si l'on quitte le jeu avant d'ouvrir le coffre, il
	# attendra, avec son fruit.
	Partie.noter_l_etape(ETAPE_DU_BUTIN)
	await get_tree().create_timer(DELAI_SORTIE_APRES_BOSS).timeout
	_entree_du_boss.ouvrir_les_portes()
	_ouvrir_la_sortie()


# Le portail du retour et le coffre du butin.
func _ouvrir_la_sortie() -> void:
	var sortie: PortailZone = PORTAIL_ZONE.instantiate() as PortailZone
	sortie.zone = ZONE_DE_RETOUR
	sortie.titre = "Retour à la ville"
	add_child(sortie)
	sortie.position = POSITION_DU_RETOUR
	var coffre := Coffre.new()
	coffre.donne_un_fruit = true
	add_child(coffre)
	coffre.position = POSITION_DU_COFFRE
	coffre.rotation.y = deg_to_rad(20.0)

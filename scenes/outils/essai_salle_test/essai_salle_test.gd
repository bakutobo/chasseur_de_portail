extends "res://scenes/principal/principal.gd"
## EssaiSalleTest : lance le vrai jeu (héros, interface) directement dans la
## salle de test, où tous les fruits de pouvoir sont posés, avec des mannequins
## et trois rôdeurs pour essayer les attaques : les mannequins sont trop lourds
## pour geler ou être soulevés. Un rôdeur vaincu est remplacé. La sauvegarde
## n'est ni lue ni changée.
##
## LANCER :
##   - dans l'éditeur : ouvrir cette scène, F6 ;
##   - sans l'éditeur, depuis le dossier du jeu :
##         godot --path . res://scenes/outils/essai_salle_test/essai_salle_test.tscn
##
## Toucher un fruit suffit pour le manger. Le héros n'en porte qu'un : il
## suffit d'en toucher un autre pour changer.

const SALLE_DE_TEST: String = "res://scenes/zones/salle_test/salle_test.tscn"
const RODEUR: PackedScene = preload("res://scenes/ennemis/rodeur/rodeur.tscn")
const PLACES_DES_RODEURS: Array[Vector3] = [Vector3(-3, 0.1, -13), Vector3(0, 0.1, -14.5), Vector3(3, 0.1, -13)]
const RETOUR_D_UN_RODEUR: float = 4.0


func _ready() -> void:
	Evenements.zone_changee.connect(_on_zone_changee)
	# `Partie.demarrer` chargerait d'abord la ville d'accueil : on lui donne
	# seulement le nœud où accrocher les zones.
	Partie.set("_conteneur_zone", _zone_actuelle)
	Partie.changer_zone(SALLE_DE_TEST)


func _on_zone_changee(zone: Node3D) -> void:
	super(zone)
	if zone.scene_file_path != SALLE_DE_TEST:
		return   # On est parti par un des portails.
	for place: Vector3 in PLACES_DES_RODEURS:
		_poser_un_rodeur(zone, place)


func _poser_un_rodeur(zone: Node3D, place: Vector3) -> void:
	var rodeur: Ennemi = RODEUR.instantiate()
	rodeur.position = place
	zone.add_child(rodeur)
	rodeur.mort.connect(func() -> void:
		await get_tree().create_timer(RETOUR_D_UN_RODEUR).timeout
		if is_instance_valid(zone) and zone.is_inside_tree():
			_poser_un_rodeur(zone, place))

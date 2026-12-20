extends Node
## FilmCinematique : joue le vrai jeu jusqu'à la cinématique du boss, pour la
## filmer ou la vérifier. On démarre dans la ville comme un joueur, on passe
## au château, on pose le héros devant la porte de la salle du trône, et on
## franchit le seuil : la cinématique se lance, puis le combat commence.
##
## Pour filmer, depuis le dossier du jeu :
##     godot --path . --write-movie captures/cinematique.avi --fixed-fps 30 res://scenes/outils/film_cinematique/film_cinematique.tscn
## La scène s'arrête toute seule quelques secondes après le début du combat.

const CHATEAU: String = "res://scenes/zones/chateau/chateau.tscn"
## Devant la porte de la salle du trône (voir `entree_du_boss.gd`).
const DEVANT_LA_PORTE: Vector3 = Vector3(0.0, 0.2, -146.0)
## Combien de temps on regarde le combat après la cinématique.
const DUREE_DU_COMBAT: float = 4.0


func _ready() -> void:
	var jeu: Node = (load("res://scenes/principal/principal.tscn") as PackedScene).instantiate()
	add_child(jeu)
	await get_tree().create_timer(1.0).timeout
	print("[film] ville chargée : ", get_tree().get_first_node_in_group(&"heros") != null)
	Partie.changer_zone(CHATEAU)
	await get_tree().create_timer(2.0).timeout
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	var chateau: Chateau = null
	for noeud: Node in get_tree().root.find_children("*", "Node3D", true, false):
		if noeud is Chateau:
			chateau = noeud
			break
	print("[film] château chargé : ", chateau != null)
	heros.global_position = DEVANT_LA_PORTE
	await get_tree().create_timer(0.5).timeout
	# Le héros franchit le seuil de la salle du trône.
	chateau._on_seuil_du_trone_franchi(heros)
	var entree: EntreeDuBoss = chateau.get_node("EntreeDuBoss")
	while entree.est_en_cours:
		await get_tree().process_frame
	print("[film] cinématique finie, le combat commence")
	await get_tree().create_timer(DUREE_DU_COMBAT).timeout
	var boss: Boss = get_tree().get_first_node_in_group(&"ennemis") as Boss
	print("[film] boss en combat : ", boss != null and boss.moment != Boss.Moment.ENTREE, ", PV du héros : ", heros.points_de_vie)
	get_tree().quit()

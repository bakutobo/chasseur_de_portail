extends Node
## ImagesEnnemis : les images du Piocheur et du Porte-lanterne, dans la vraie
## lumière de la mine. Même principe que `images_mine.gd` (pas de héros).
##
##     godot --audio-driver Dummy --path . res://scenes/outils/images_mine/images_ennemis.tscn
##
## Les images vont dans `captures/brumefer_mine/` (`ennemi_...png`).

const ESSAI: PackedScene = preload("res://scenes/outils/essai_brumefer/essai_brumefer.tscn")
const MINE: String = "res://scenes/zones/mine/mine.tscn"
const DOSSIER: String = "res://captures/brumefer_mine/"
const TAILLE: Vector2i = Vector2i(1920, 1080)
const PIOCHEUR: PackedScene = preload("res://scenes/ennemis/piocheur/piocheur.tscn")
const PORTEUR: PackedScene = preload("res://scenes/ennemis/porte_lanterne/porte_lanterne.tscn")
const RODEUR: PackedScene = preload("res://scenes/ennemis/rodeur/rodeur.tscn")
const OMBRE: PackedScene = preload("res://scenes/ennemis/ombre_rapide/ombre_rapide.tscn")

var _camera: Camera3D


func _ready() -> void:
	var jeu: Node = ESSAI.instantiate()
	var vrai_heros: Node = jeu.get_node("Heros")
	jeu.remove_child(vrai_heros)
	vrai_heros.free()
	add_child(jeu)
	(jeu.get_node("Interface") as CanvasLayer).visible = false
	if Partie.zone_actuelle == null or Partie.zone_actuelle.name != &"Mine":
		Partie.changer_zone(MINE)
	_camera = Camera3D.new()
	_camera.fov = 55.0
	add_child(_camera)
	_camera.make_current()
	get_window().content_scale_size = TAILLE
	get_window().size = TAILLE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	await _attendre(6.0)

	# Le Piocheur de près, puis son coup en trois temps.
	var ici := Vector3(0.0, 0.0, -9.0)
	var p: Piocheur = await _poser(PIOCHEUR, ici, PI * 0.85)
	await _photo("ennemi_piocheur", ici + Vector3(0.6, 1.7, 3.6), ici + Vector3(0, 1.15, 0))
	var de_cote: Vector3 = ici + Vector3(4.0, 1.5, 2.2)
	var regard: Vector3 = ici + Vector3(0.0, 1.25, 0.7)
	p.rotation.y = PI
	p._changer_etat(Creature.Etat.PREPARATION)
	await _attendre(0.75)
	await _photo("ennemi_piocheur_coup_1_il_leve", de_cote, regard, 0.0)
	p._changer_etat(Creature.Etat.ATTAQUE)
	var anim: AnimationPlayer = p.get_node("Modele/Glb/AnimationPlayer")
	anim.play(&"attaque", 0.0)
	anim.seek(0.055, true)
	anim.speed_scale = 0.0
	await _photo("ennemi_piocheur_coup_2_il_abat", de_cote, regard, 0.05)
	p._planter_la_pioche()
	await _photo("ennemi_piocheur_coup_3_plantee", de_cote, regard, 0.22)
	await _photo("ennemi_piocheur_plantee_de_pres", ici + Vector3(1.6, 1.0, 3.1), ici + Vector3(0, 0.35, 1.0), 0.5)
	p.queue_free()

	# Le Porte-lanterne de près, puis son cercle dans la galerie.
	var a: PorteLanterne = await _poser(PORTEUR, ici, PI * 0.88)
	await _photo("ennemi_porte_lanterne", ici + Vector3(0.6, 1.8, 4.6), ici + Vector3(0, 1.6, 0))
	await _photo("ennemi_porte_lanterne_dos", ici + Vector3(-2.2, 2.0, -3.6), ici + Vector3(0, 1.5, 0))
	a.queue_free()
	var veine := Vector3(24.0, -20.0, -120.0)
	a = await _poser(PORTEUR, veine, PI)
	var autres: Array[Creature] = [
		await _poser(PIOCHEUR, veine + Vector3(-2.2, 0, 2.6), PI),
		await _poser(RODEUR, veine + Vector3(2.4, 0, 2.2), PI),
		await _poser(OMBRE, veine + Vector3(0.6, 0, 4.2), PI),
		await _poser(PIOCHEUR, veine + Vector3(7.5, 0, 1.5), PI),
	]
	await _attendre(0.3)
	a._proteger_ceux_du_cercle()
	await _photo("ennemi_cercle", veine + Vector3(1.0, 3.6, 8.8), veine + Vector3(1.0, 0.8, 0.5))
	await _photo("ennemi_cercle_joueur", veine + Vector3(3.5, 2.2, 8.6), veine + Vector3(0.5, 1.0, 0))
	await _photo("ennemi_protege_de_pres", veine + Vector3(-1.4, 1.7, 6.2), veine + Vector3(-2.2, 1.1, 2.6))
	a._briser_la_lanterne()
	await _photo("ennemi_lanterne_brisee", veine + Vector3(1.0, 3.6, 8.8), veine + Vector3(1.0, 0.8, 0.5), 0.12)
	get_tree().quit()


func _poser(scene: PackedScene, place: Vector3, angle: float) -> Creature:
	var creature: Creature = scene.instantiate()
	Partie.zone_actuelle.add_child(creature)
	creature.global_position = place
	creature.rotation.y = angle
	await _attendre(1.6)
	creature._changer_etat(Creature.Etat.POURSUITE)
	creature.set_physics_process(false)
	creature.global_position = place
	creature.rotation.y = angle
	creature._jouer(&"repos")
	return creature


func _photo(nom: String, oeil: Vector3, regard: Vector3, attente: float = 0.8) -> void:
	_camera.look_at_from_position(oeil, regard)
	if attente > 0.0:
		await _attendre(attente)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(DOSSIER + nom + ".png")
	print("[images] ", nom)


func _attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes).timeout

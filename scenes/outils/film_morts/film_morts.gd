extends Node
## FilmMorts : filme la mort des créatures de l'arène, une par une, de près.
## Sert à voir le corps tomber (`scripts/animation/corps_inerte.gd`).
##
## Lancer en fenêtre, avec ou sans enregistrement :
##     godot --path . --write-movie morts.avi --fixed-fps 30 res://scenes/outils/film_morts/film_morts.tscn
## Options (après `--`) :
## Chaque créature prend d'abord deux petits coups (un de chaque côté), puis
## le coup mortel.
##   `--sans` : les morts et les coups d'avant (l'animation seule) ;
##   `--morts=N` : combien de créatures tuer (5 par défaut).

const ARENE: String = "res://scenes/zones/arene_test/arene_test.tscn"
const DISTANCE: float = 5.0
const HAUTEUR: float = 2.6

var _camera: Camera3D
var _cible: Node3D
var _vue: Vector3


func _ready() -> void:
	Heros.renait_tout_seul = true   # sans l'écran de défaite
	var nombre: int = 5
	for argument: String in OS.get_cmdline_user_args():
		if argument == "--sans":
			CorpsInerte.permis = false
			EncaisserCoup.permis = false
		if argument.begins_with("--morts="):
			nombre = int(argument.get_slice("=", 1))
	var jeu: Node = (load("res://scenes/principal/principal.tscn") as PackedScene).instantiate()
	add_child(jeu)
	await _attendre(2.0)
	Partie.changer_zone(ARENE)
	await _attendre(5.0)
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.current = true
	for _mort: int in nombre:
		_cible = null
		for ennemi: Node in get_tree().get_nodes_in_group(&"ennemis"):
			if ennemi is Ennemi and not ennemi.est_mort and ennemi is Creature:
				_cible = ennemi
				break
		if _cible == null:
			break
		var angle: float = randf_range(-0.6, 0.6)
		_vue = Vector3(sin(angle), 0.0, cos(angle)) * DISTANCE
		await _attendre(0.5)
		var droite: Vector3 = Vector3.UP.cross(_vue).normalized()
		for cote: float in [1.0, -1.0]:
			if not is_instance_valid(_cible):
				break
			var petit: Coup = Coup.new()
			petit.degats = 1
			petit.direction = (-_vue.normalized() + droite * cote).normalized()
			petit.force_recul = 4.0
			_cible.recevoir_coup(petit)
			await _attendre(0.7)
		if not is_instance_valid(_cible):
			continue
		var coup: Coup = Coup.new()
		coup.degats = 9999
		coup.direction = -_vue.normalized()
		coup.force_recul = 6.0
		_cible.recevoir_coup(coup)
		await _attendre(2.4)
	get_tree().quit()


func _process(_delta: float) -> void:
	if _camera == null or not is_instance_valid(_cible):
		return
	var regard: Vector3 = _cible.global_position + Vector3.UP * 0.7
	_camera.global_position = _cible.global_position + _vue + Vector3.UP * HAUTEUR
	_camera.look_at(regard)
	_camera.current = true


func _attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes).timeout

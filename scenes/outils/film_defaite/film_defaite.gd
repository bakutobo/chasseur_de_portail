extends Node
## FilmDefaite : filme une chute, son ralenti, l'écran de défaite et le retour à
## la porte. Le héros est piloté avec les vraies commandes.
##
##     godot --audio-driver Dummy --resolution 1280x720 --fixed-fps 30 --write-movie chute.avi --path . res://scenes/outils/film_defaite/film_defaite.tscn -- --etape=4
##
## `--donjon=` : Mine ou Chateau. `--etape=` : la salle (1 à 4) ou le boss (5). Tant
## que le combat n'a pas commencé, l'image est noire ; le film utile commence à
## l'image annoncée par « début ».

const PRINCIPAL: PackedScene = preload("res://scenes/principal/principal.tscn")
const DONJONS: Dictionary = {
	"Mine": "res://scenes/zones/mine/mine.tscn",
	"Chateau": "res://scenes/zones/chateau/chateau.tscn",
}
const IMAGE: float = 1.0 / 30.0
const VIE_AVANT_LA_CHUTE: int = 9
## Il se bat ce temps-là avant que l'on commence à filmer.
const TEMPS_AVANT_LE_FILM: float = 3.5
## La part de vie du boss quand le héros tombe.
const VIE_DU_BOSS: float = 0.62

var _heros: Heros
var _ecran: EcranDefaite
var _ralenti: float = 0.0


func _ready() -> void:
	var etape: int = 4
	var donjon: String = "Mine"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--etape="):
			etape = int(argument.get_slice("=", 1))
		elif argument.begins_with("--donjon="):
			donjon = argument.get_slice("=", 1)
	seed(11)
	get_viewport().disable_3d = true
	add_child(PRINCIPAL.instantiate())
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	_ecran = find_children("*", "EcranDefaite", true, false)[0]
	await _attendre(1.0)
	Partie.possede_l_arc = true
	Partie.potions = 2
	Partie.fleches = 12
	Partie.etapes_des_donjons[donjon] = etape
	Partie.cinematique_du_boss_vue = true
	Partie.changer_zone(DONJONS[donjon])
	while Partie.zone_actuelle == null or Partie.zone_actuelle.name != donjon:
		await get_tree().process_frame
	await _attendre(3.0)
	await _attendre(0.7)
	await _se_battre(etape)
	print("[film] il tombe : image ", Engine.get_process_frames())
	while not _ecran.attend_un_choix():
		await get_tree().process_frame
	await _attendre(5.0)
	_appuyer(&"ui_accept", true)
	await _attendre(0.1)
	_appuyer(&"ui_accept", false)
	await _attendre(1.6)
	await _avancer(5.0 if etape == 5 else 2.2)
	get_tree().quit()


# Le ralenti dure de vraies secondes, mais une image du film en prend bien plus
# à dessiner : on compte ici le temps du film.
func _process(_delta: float) -> void:
	_ralenti = maxf(_ralenti, Rythme.get("_temps_ralenti")) - IMAGE
	Rythme.set("_temps_ralenti", maxf(0.0, _ralenti))


# Il entre, se bat un moment, puis il ne lui reste presque plus de vie.
func _se_battre(etape: int) -> void:
	await _avancer(2.4 if etape == 5 else 2.0)
	var temps: float = 0.0
	var prochain: float = 0.0
	while not _heros.est_mort and temps < 40.0:
		await get_tree().process_frame
		temps += IMAGE
		if get_viewport().disable_3d and temps > TEMPS_AVANT_LE_FILM:
			get_viewport().disable_3d = false
			print("[film] début : image ", Engine.get_process_frames())
		var ennemi: Ennemi = _le_plus_proche()
		if ennemi == null:
			continue
		var vers: Vector3 = ennemi.global_position - _heros.global_position
		vers.y = 0.0
		_marcher(vers.normalized() if vers.length() > 2.4 and temps < 6.0 else Vector3.ZERO)
		if temps > 6.0:
			_heros.points_de_vie = mini(_heros.points_de_vie, VIE_AVANT_LA_CHUTE)
			if ennemi is Boss:
				ennemi.points_de_vie = mini(ennemi.points_de_vie, roundi(ennemi.points_de_vie_max * VIE_DU_BOSS))
		elif vers.length() < 3.0 and temps > prochain:
			prochain = temps + 0.45
			_appuyer(&"attaquer", true)
			_appuyer(&"attaquer", false)
	_marcher(Vector3.ZERO)


func _avancer(duree: float) -> void:
	_marcher(Vector3.FORWARD)
	await _attendre(duree)
	_marcher(Vector3.ZERO)


func _le_plus_proche() -> Ennemi:
	var trouve: Ennemi = null
	for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var ennemi := noeud as Ennemi
		if ennemi != null and not ennemi.est_mort and (trouve == null
				or ennemi.global_position.distance_to(_heros.global_position) < trouve.global_position.distance_to(_heros.global_position)):
			trouve = ennemi
	return trouve


# Pousse le joystick vers cette direction du monde.
func _marcher(direction: Vector3) -> void:
	var pousse: Vector3 = Basis(Vector3.UP, _heros.get("_angle_horizontal")).inverse() * direction
	for axe: Array in [[&"bouger_droite", pousse.x], [&"bouger_gauche", -pousse.x],
			[&"bouger_arriere", pousse.z], [&"bouger_avant", -pousse.z]]:
		if axe[1] > 0.01:
			Input.action_press(axe[0], axe[1])
		else:
			Input.action_release(axe[0])


func _appuyer(touche: StringName, est_enfoncee: bool) -> void:
	var appui := InputEventAction.new()
	appui.action = touche
	appui.pressed = est_enfoncee
	Input.parse_input_event(appui)


func _attendre(duree: float) -> void:
	for _i: int in int(duree / IMAGE):
		await get_tree().process_frame

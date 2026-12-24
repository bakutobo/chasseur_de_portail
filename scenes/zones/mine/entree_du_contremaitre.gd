extends Node3D
class_name EntreeDuContremaitre
## EntreeDuContremaitre : le combat de la fonderie, de l'entrée au butin.
##
## Le Contremaître est déjà là quand on arrive : il travaille devant son haut
## fourneau. Quand le héros passe le seuil (`SeuilDuBoss`) :
##
##   1. LA BARRIÈRE   des madriers tombent derrière lui, il ne peut plus sortir ;
##   2. LA MASSE      le Contremaître l'abat sur le sol, toute la salle tremble ;
##   3. LE NOM        il se redresse et vient vers le héros, son nom s'affiche.
##
## Puis le combat commence (voir `Contremaitre`). À sa mort la barrière se lève,
## un portail ramène à Brumefer et le coffre donne l'or de la mine.
##
## On peut passer la scène (Espace, ou Échap) dès la deuxième fois.
## `lancer(heros, true)` est la version courte : la barrière tombe et il attaque,
## sans caméra de cinéma. Elle sert à recommencer le combat après une défaite.

## Annoncé quand il est mort et que la sortie est ouverte.
signal sortie_ouverte

const BOSS: PackedScene = preload("res://scenes/ennemis/contremaitre/contremaitre.tscn")
const PORTAIL_ZONE: PackedScene = preload("res://scenes/zones/portail_zone/portail_zone.tscn")
const ZONE_DE_RETOUR: String = "res://scenes/zones/brumefer/brumefer.tscn"

## La porte de la fonderie, vue de son milieu.
const PORTE: Vector3 = Vector3(0, 0, 15)
const LARGEUR_DE_LA_PORTE: float = 6.0
const HAUTEUR_DE_LA_PORTE: float = 5.0
const TAILLE_DU_SEUIL: Vector3 = Vector3(12, 5, 1)
const DUREE_CHUTE: float = 0.35
const DUREE_REMONTEE: float = 1.6

## La scène : la durée de chaque plan. Il se redresse, puis il marche.
const DUREE_BARRIERE: float = 1.3
const DUREE_MASSE: float = 2.7
const DUREE_MARCHE: float = 2.6
const VITESSE_DE_MARCHE: float = 1.23
const FOND_DU_CHAMP: float = 200.0
## Les plans, vus du milieu de la fonderie : [départ de la caméra, arrivée,
## regard au départ, regard à l'arrivée].
const PLAN_BARRIERE: Array[Vector3] = [Vector3(3.0, 1.5, 7.6), Vector3(2.4, 1.6, 8.2), Vector3(0, 2.0, 14), Vector3(0, 1.8, 14)]
const PLAN_MASSE: Array[Vector3] = [Vector3(3.4, 0.7, -0.6), Vector3(2.9, 0.9, -1.2), Vector3(0, 2.8, -8), Vector3(0, 1.5, -6)]
const PLAN_NOM: Array[Vector3] = [Vector3(-2.3, 0.6, -2.4), Vector3(-1.4, 0.6, -0.7), Vector3(0.1, 1.6, -8), Vector3(0.1, 1.55, -4.8)]
## Le feu est derrière lui : une lampe suit la caméra, pour qu'on voie son visage.
const COULEUR_DE_LA_LAMPE: Color = Color(1.0, 0.78, 0.58)
const FORCE_DE_LA_LAMPE: float = 7.0
const PORTEE_DE_LA_LAMPE: float = 13.0
const PLACE_DE_LA_LAMPE: Vector3 = Vector3(-1.8, 1.6, 0.5)

## La sortie et le coffre, vus du milieu de la salle : le premier endroit libre.
const SORTIES: Array[Vector3] = [Vector3(0, 0, 10.5), Vector3(0, 0, 0), Vector3(0, 0, -9)]
const PLACE_LIBRE: float = 4.5
const COFFRE_A_COTE: Vector3 = Vector3(-2.8, 0, -0.8)
## Le fruit que son coffre garde : la mine est dans la montagne froide.
const FRUIT_DE_LA_MINE: String = "givre"
const DELAI_DE_LA_SORTIE: float = 4.5

## La scène a déjà été vue depuis le lancement du jeu : on peut la passer.
static var est_deja_vue: bool = false

var _mine: Mine = null
var _heros: Heros = null
var _boss: Contremaitre = null
var _barriere: StaticBody3D = null
var _camera: Camera3D = null
var _cinematique: Cinematique = null
var _recette: Tween = null
var _plan: Tween = null
var _est_lancee: bool = false


func _ready() -> void:
	_mine = get_parent() as Mine
	global_position = Mine.FONDERIE
	_fabriquer_la_barriere()
	_fabriquer_le_seuil()
	_poser_le_boss.call_deferred()


func boss() -> Contremaitre:
	return _boss


## Ferme la salle et lance le combat. `est_courte` : sans la scène.
func lancer(heros: Heros, est_courte: bool = false) -> void:
	if _est_lancee:
		return
	_est_lancee = true
	Partie.noter_l_etape(Mine.ETAPE_DU_BOSS)
	_heros = heros
	if est_courte:
		_baisser_la_barriere()
		_boss.commencer_le_combat()
		return
	_heros.commencer_cinematique()
	_montrer_l_interface(false)
	Sons.jouer_musique("")
	_camera = Camera3D.new()
	_camera.fov = 55.0
	_camera.far = FOND_DU_CHAMP
	add_child(_camera)
	_camera.make_current()
	var lampe := OmniLight3D.new()
	lampe.light_color = COULEUR_DE_LA_LAMPE
	lampe.light_energy = FORCE_DE_LA_LAMPE
	lampe.omni_range = PORTEE_DE_LA_LAMPE
	lampe.position = PLACE_DE_LA_LAMPE
	_camera.add_child(lampe)
	_cinematique = Cinematique.new()
	add_child(_cinematique)
	_cinematique.montrer_les_bandes()
	_cinematique.montrer_le_rappel(_peut_passer())
	_jouer_la_recette()


func _process(_delta: float) -> void:
	if _camera != null and _peut_passer() \
			and (Input.is_action_just_pressed(&"sauter") or Input.is_action_just_pressed(&"ui_cancel")):
		_recette.kill()
		_barriere.position = _barriere.get_meta(&"bas")
		_commencer_le_combat()


func _peut_passer() -> bool:
	return est_deja_vue or Partie.donjons_liberes.has(String(_mine.name))


# --- La scène ------------------------------------------------------------------

func _jouer_la_recette() -> void:
	var redresse: float = Contremaitre.MASSE_DUREE - DUREE_MASSE
	_recette = create_tween()
	# 1. La barrière tombe derrière le héros.
	_recette.tween_callback(_filmer.bind(PLAN_BARRIERE, DUREE_BARRIERE))
	_recette.tween_interval(0.3)
	_recette.tween_callback(_baisser_la_barriere)
	_recette.tween_interval(DUREE_BARRIERE - 0.3)
	# 2. Il abat sa masse.
	_recette.tween_callback(_filmer.bind(PLAN_MASSE, DUREE_MASSE))
	_recette.tween_callback(_boss.jouer_un_geste.bind(&"coup_de_masse"))
	_recette.tween_interval(Contremaitre.MASSE_TOUCHE)
	_recette.tween_callback(_boss.faire_trembler_le_sol)
	_recette.tween_interval(DUREE_MASSE - Contremaitre.MASSE_TOUCHE)
	# 3. Il se redresse, et vient.
	_recette.tween_callback(_filmer.bind(PLAN_NOM, redresse + DUREE_MARCHE))
	_recette.tween_interval(redresse)
	_recette.tween_callback(_boss.jouer_un_geste.bind(&"deplacement/allure_0"))
	_recette.tween_callback(_cinematique.carton.bind("Le " + _boss.nom_affiche, _boss.titre, DUREE_MARCHE - 0.5))
	_recette.tween_property(_boss, "position", Vector3(0, 0, VITESSE_DE_MARCHE * DUREE_MARCHE), DUREE_MARCHE).as_relative()
	_recette.tween_callback(_commencer_le_combat)


func _filmer(plan: Array[Vector3], duree: float) -> void:
	if _plan != null:
		_plan.kill()
	_plan = create_tween()
	_plan.tween_method(func(part: float) -> void:
		_camera.look_at_from_position(global_position + plan[0].lerp(plan[1], part),
				global_position + plan[2].lerp(plan[3], part)), 0.0, 1.0, duree).set_trans(Tween.TRANS_SINE)
	_camera.reset_physics_interpolation()


func _commencer_le_combat() -> void:
	est_deja_vue = true
	_plan.kill()
	_cinematique.cacher_les_bandes()
	_montrer_l_interface(true)
	_camera.queue_free()
	_camera = null
	(_heros.find_children("*", "Camera3D", true, false)[0] as Camera3D).make_current()
	_heros.finir_cinematique()
	_boss.commencer_le_combat()


func _montrer_l_interface(est_visible: bool) -> void:
	var interface: Node = get_tree().current_scene.get_node_or_null("Interface")
	if interface != null:
		interface.set("visible", est_visible)


# --- La salle ------------------------------------------------------------------

func _poser_le_boss() -> void:
	_boss = BOSS.instantiate() as Contremaitre
	add_child(_boss)
	_boss.global_transform = (_mine.get_node("BossApparition") as Marker3D).global_transform
	_boss.prendre_la_salle(_mine.piliers(), _mine.coulees())
	_boss.attendre_en_coulisse()
	_boss.mort.connect(_on_boss_mort)


func _fabriquer_le_seuil() -> void:
	var forme := BoxShape3D.new()
	forme.size = TAILLE_DU_SEUIL
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position = Vector3.UP * TAILLE_DU_SEUIL.y / 2.0
	var seuil := Area3D.new()
	seuil.collision_layer = 1 << 6    # couche 7 : interactions
	seuil.collision_mask = 1 << 1     # couche 2 : le héros
	seuil.add_child(collision)
	add_child(seuil)
	seuil.global_position = (_mine.get_node("SeuilDuBoss") as Marker3D).global_position
	seuil.body_entered.connect(func(corps: Node3D) -> void:
		if corps is Heros:
			lancer(corps as Heros, _mine.est_une_revanche()))


# Les mêmes madriers que dans le reste de la mine. Levés, on ne les voit pas.
func _fabriquer_la_barriere() -> void:
	var forme := BoxShape3D.new()
	forme.size = Vector3(LARGEUR_DE_LA_PORTE, HAUTEUR_DE_LA_PORTE, 0.4)
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position = Vector3.UP * HAUTEUR_DE_LA_PORTE / 2.0
	collision.disabled = true
	_barriere = StaticBody3D.new()
	_barriere.collision_mask = 0
	_barriere.add_child(collision)
	_barriere.add_child(SalleMine._dessiner_barriere(LARGEUR_DE_LA_PORTE, HAUTEUR_DE_LA_PORTE))
	_barriere.set_meta(&"bas", PORTE)
	_barriere.set_meta(&"haut", PORTE + Vector3.UP * (HAUTEUR_DE_LA_PORTE - 0.4))
	_barriere.position = _barriere.get_meta(&"haut")
	_barriere.visible = false
	add_child(_barriere)


func _baisser_la_barriere() -> void:
	_barriere.visible = true
	(_barriere.get_child(0) as CollisionShape3D).set_deferred(&"disabled", false)
	var chute: Tween = create_tween()
	chute.tween_property(_barriere, "position", _barriere.get_meta(&"bas"), DUREE_CHUTE) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	chute.tween_callback(func() -> void:
		Sons.jouer("herse", _barriere.global_position)
		Rythme.secouer(0.35))


func _lever_la_barriere() -> void:
	Sons.jouer("herse", _barriere.global_position, -4.0)
	var montee: Tween = create_tween()
	montee.tween_property(_barriere, "position", _barriere.get_meta(&"haut"), DUREE_REMONTEE) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	montee.tween_callback(func() -> void:
		(_barriere.get_child(0) as CollisionShape3D).set_deferred(&"disabled", true)
		_barriere.visible = false)


# --- La victoire ---------------------------------------------------------------

func _on_boss_mort() -> void:
	Partie.oublier_l_etape()   # la mine est finie : elle repartira du début
	await get_tree().create_timer(DELAI_DE_LA_SORTIE, false).timeout
	_lever_la_barriere()
	var place: Vector3 = _place_libre()
	var sortie := PORTAIL_ZONE.instantiate() as PortailZone
	sortie.zone = ZONE_DE_RETOUR
	sortie.titre = "Retour à Brumefer"
	add_child(sortie)
	sortie.position = place
	sortie.get_node("Detection").body_entered.connect(_mine._on_portail_du_retour_body_entered)
	var coffre := Coffre.new()
	coffre.fruit_du_donjon = FRUIT_DE_LA_MINE
	add_child(coffre)
	coffre.position = place + COFFRE_A_COTE
	coffre.rotation.y = deg_to_rad(20.0)
	sortie_ouverte.emit()


# Ni sur son corps, ni sur le héros : le portail l'emporterait aussitôt.
func _place_libre() -> Vector3:
	for place: Vector3 in SORTIES:
		if [_boss, _heros].all(func(corps: Node3D) -> bool:
				return corps == null or corps.global_position.distance_to(global_position + place) > PLACE_LIBRE):
			return place
	return SORTIES[0]

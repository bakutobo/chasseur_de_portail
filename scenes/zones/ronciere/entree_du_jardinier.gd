extends Node3D
class_name EntreeDuJardinier
## EntreeDuJardinier : le combat du jardin, de l'entrée au butin.
##
## Le Jardinier est déjà là quand on arrive en haut : il est agenouillé au milieu,
## son bras de racines dans la terre, et il boit. Quand le héros avance :
##
##   1. LES RONCES   elles referment la corniche derrière lui ;
##   2. IL BOIT      on le voit de près, puis il s'arrête : il l'a entendu ;
##   3. LE NOM       il se lève, se retourne, vient, et son nom s'affiche.
##
## Puis le combat commence (voir `Jardinier`). À sa mort, tout ce qu'il a semé sèche,
## le portail du retour monte jusqu'ici et le coffre donne le Fruit de Ronce.
##
## On peut passer la scène (Espace, ou Échap) dès la deuxième fois. Si l'on
## recommence après une défaite, elle est sautée : les ronces, et il attaque.

## Annoncé quand il est mort et que la sortie est ouverte.
signal sortie_ouverte

const BOSS: PackedScene = preload("res://scenes/ennemis/jardinier/jardinier.tscn")
const ETAPE_DU_BOSS: int = 5

## Les ronces ferment la corniche ici, et le héros est « entré » s'il a fait ce
## chemin après elles, ou s'il s'est approché du milieu.
const ANGLE_DES_RONCES: float = 298.5
const HAUTEUR_DES_RONCES: float = 4.2
const PAS_APRES_LES_RONCES: float = 3.2
const RAYON_DU_COMBAT: float = 15.5
const DUREE_POUSSE: float = 0.4
## Où il boit : les racines sortent à cette distance du milieu.
const ANGLES_DES_RACINES: Array[float] = [45.0, 135.0, 225.0, 315.0]
const DISTANCE_DES_RACINES: float = 12.0

## La scène, en secondes.
const DUREE_RONCES: float = 1.5
const DUREE_BOIT: float = 2.6
const DUREE_SE_LEVE: float = 1.7
const DUREE_MARCHE: float = 2.6
const VITESSE_DE_MARCHE: float = 1.25
const FOND_DU_CHAMP: float = 300.0
## Les plans, vus du milieu du jardin, la porte vers +Z : [départ de la caméra,
## arrivée, regard au départ, regard à l'arrivée].
const PLAN_RONCES: Array[Vector3] = [Vector3(3.6, 1.5, 12.2), Vector3(3.0, 1.7, 12.9), Vector3(-0.8, 1.6, 20), Vector3(-0.8, 1.7, 20)]
const PLAN_BOIT: Array[Vector3] = [Vector3(3.3, 0.7, -4.4), Vector3(2.5, 1.0, -3.6), Vector3(0.0, 1.2, 0), Vector3(0.0, 1.7, 0)]
const PLAN_NOM: Array[Vector3] = [Vector3(-2.2, 0.8, 6.6), Vector3(-1.5, 0.7, 8.6), Vector3(0, 2.0, 0), Vector3(0, 2.7, 3.0)]
const COULEUR_DE_LA_LAMPE: Color = Color(1.0, 0.82, 0.6)
const FORCE_DE_LA_LAMPE: float = 2.4
const PORTEE_DE_LA_LAMPE: float = 12.0
const PLACE_DE_LA_LAMPE: Vector3 = Vector3(-1.8, 1.2, 0.5)

## Le portail et le coffre, vus du milieu du jardin : le premier endroit libre.
const SORTIES: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0, 0, 9), Vector3(0, 0, -9)]
const PLACE_LIBRE: float = 5.5
const COFFRE_A_COTE: Vector3 = Vector3(-3.2, 0, 0.6)
const FRUIT_DE_LA_RONCIERE: String = "ronce"
const DELAI_DE_LA_SORTIE: float = 4.5

## La scène a déjà été vue depuis le lancement du jeu : on peut la passer.
static var est_deja_vue: bool = false

var _ronciere: Ronciere = null
var _heros: Heros = null
var _boss: Jardinier = null
var _barriere: RonceACasser = null
var _racines: Array[RacineNourriciere] = []
var _camera: Camera3D = null
var _cinematique: Cinematique = null
var _recette: Tween = null
var _plan: Tween = null
var _est_lancee: bool = false


func _ready() -> void:
	_ronciere = get_parent() as Ronciere
	var milieu: Vector3 = _ronciere.milieu_du_jardin()
	global_transform = Ronciere._tourne_vers(milieu, milieu - _porte())
	for angle: float in ANGLES_DES_RACINES:
		var racine := RacineNourriciere.new()
		_ronciere.add_child.call_deferred(racine)
		racine.position = Ronciere._point(angle, DISTANCE_DES_RACINES, Ronciere.HAUT_JARDIN)
		racine.rotation.y = deg_to_rad(-angle)
		_racines.append(racine)
	_poser_le_boss.call_deferred()


func boss() -> Jardinier:
	return _boss


func racines() -> Array[RacineNourriciere]:
	return _racines


## Vrai pendant la petite scène de l'entrée.
func est_en_scene() -> bool:
	return _camera != null


## Ferme le jardin et lance le combat. `est_courte` : sans la scène.
func lancer(heros: Heros, est_courte: bool = false) -> void:
	if _est_lancee:
		return
	_est_lancee = true
	Partie.noter_l_etape(ETAPE_DU_BOSS)
	_heros = heros
	if est_courte:
		_fermer_la_corniche()
		_regarder_la_porte()
		_boss.commencer_le_combat()
		return
	_heros.commencer_cinematique()
	_montrer_l_interface(false)
	Sons.jouer_musique("")
	_camera = Camera3D.new()
	_camera.fov = 55.0
	_camera.far = FOND_DU_CHAMP
	add_child(_camera)
	_placer_la_camera(0.0, PLAN_RONCES)   # Sinon une image est prise du milieu du jardin, dans le boss.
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


func _physics_process(_delta: float) -> void:
	if _est_lancee or _boss == null:
		return
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if heros != null and heros.is_on_floor() and _est_entre(heros.global_position):
		lancer(heros, _ronciere.est_une_revanche())


func _process(_delta: float) -> void:
	if _camera != null and _peut_passer() \
			and (Input.is_action_just_pressed(&"sauter") or Input.is_action_just_pressed(&"ui_cancel")):
		_recette.kill()
		if _barriere == null:
			_fermer_la_corniche()
		_commencer_le_combat()


func _peut_passer() -> bool:
	return est_deja_vue or Partie.donjons_liberes.has(String(_ronciere.name))


# Il est passé derrière les ronces qui vont pousser, sur le sol du jardin.
func _est_entre(p: Vector3) -> bool:
	if p.y < Ronciere.HAUT_JARDIN - 0.5:
		return false
	var au_milieu: bool = Vector2(p.x - global_position.x, p.z - global_position.z).length() < RAYON_DU_COMBAT
	return au_milieu or (p - _pied_des_ronces()).dot(Ronciere._sens(ANGLE_DES_RONCES)) > PAS_APRES_LES_RONCES


func _porte() -> Vector3:
	return Ronciere._point(Ronciere.CORNICHE_3[1] + 4.0, Ronciere.CORNICHE_MILIEU, Ronciere.HAUT_JARDIN)


func _pied_des_ronces() -> Vector3:
	return Ronciere._point(ANGLE_DES_RONCES, Ronciere.CORNICHE_MILIEU, Ronciere.HAUT_JARDIN - 0.1)


# --- La scène ------------------------------------------------------------------

func _jouer_la_recette() -> void:
	_recette = create_tween()
	# 1. Les ronces referment la corniche derrière le héros.
	_recette.tween_callback(_filmer.bind(PLAN_RONCES, DUREE_RONCES))
	_recette.tween_interval(0.35)
	_recette.tween_callback(_fermer_la_corniche)
	_recette.tween_interval(DUREE_RONCES - 0.35)
	# 2. Il boit.
	_recette.tween_callback(_filmer.bind(PLAN_BOIT, DUREE_BOIT))
	_recette.tween_callback(Sons.jouer.bind("jardinier_boit", global_position, 2.0))
	_recette.tween_interval(DUREE_BOIT)
	# 3. Il se lève, se retourne, et vient.
	_recette.tween_callback(_filmer.bind(PLAN_NOM, DUREE_SE_LEVE + DUREE_MARCHE))
	_recette.tween_callback(_boss.jouer_un_geste.bind(&"genoux_lever", DUREE_SE_LEVE))
	_recette.tween_property(_boss, "rotation:y", PI, DUREE_SE_LEVE).as_relative().set_trans(Tween.TRANS_SINE)
	_recette.tween_callback(_boss.jouer_un_geste.bind(&"deplacement/allure_0"))
	_recette.tween_callback(Sons.jouer.bind("jardinier_rugit", global_position + Vector3.UP * 3.0, 2.0))
	_recette.tween_callback(_cinematique.carton.bind("Le " + _boss.nom_affiche, _boss.titre, DUREE_MARCHE - 0.5))
	_recette.tween_property(_boss, "position", global_basis.z * VITESSE_DE_MARCHE * DUREE_MARCHE, DUREE_MARCHE).as_relative()
	_recette.tween_callback(_commencer_le_combat)


func _filmer(plan: Array[Vector3], duree: float) -> void:
	if _plan != null:
		_plan.kill()
	_plan = create_tween()
	_plan.tween_method(_placer_la_camera.bind(plan), 0.0, 1.0, duree).set_trans(Tween.TRANS_SINE)
	_placer_la_camera(0.0, plan)
	_camera.reset_physics_interpolation()


func _placer_la_camera(part: float, plan: Array[Vector3]) -> void:
	_camera.look_at_from_position(global_transform * plan[0].lerp(plan[1], part),
			global_transform * plan[2].lerp(plan[3], part))


func _commencer_le_combat() -> void:
	est_deja_vue = true
	_plan.kill()
	_cinematique.cacher_les_bandes()
	_montrer_l_interface(true)
	_camera.queue_free()
	_camera = null
	(_heros.find_children("*", "Camera3D", true, false)[0] as Camera3D).make_current()
	_heros.finir_cinematique()
	_regarder_la_porte()
	_boss.commencer_le_combat()


func _regarder_la_porte() -> void:
	_boss.global_basis = global_basis.rotated(Vector3.UP, PI)


func _montrer_l_interface(est_visible: bool) -> void:
	var interface: Node = get_tree().current_scene.get_node_or_null("Interface")
	if interface != null:
		interface.set("visible", est_visible)


# --- Le jardin -----------------------------------------------------------------

# Agenouillé, le dos à la porte : le repère regarde déjà loin d'elle.
func _poser_le_boss() -> void:
	_boss = BOSS.instantiate() as Jardinier
	_ronciere.add_child(_boss)   # Pas ici : ce repère est tourné, et un ennemi règle son angle tout seul.
	_boss.global_transform = global_transform
	_boss.prendre_le_jardin(_racines)
	_boss.attendre_en_coulisse()
	_boss.jouer_un_geste(&"genoux")
	_boss.mort.connect(_on_boss_mort)


func _fermer_la_corniche() -> void:
	_barriere = RonceACasser.poser(_ronciere, _pied_des_ronces(), Ronciere._sens(ANGLE_DES_RONCES),
			Ronciere.CORNICHE_DEHORS - Ronciere.CORNICHE_DEDANS + 1.0, HAUTEUR_DES_RONCES)
	_barriere.remove_from_group(RonceACasser.GROUPE)   # Celle-ci, personne ne l'arrache.
	var ronces: Node3D = _barriere.get_node("Ronces")
	ronces.scale.y = 0.02
	create_tween().tween_property(ronces, "scale:y", 1.0, DUREE_POUSSE).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	EclatsDeTerre.lancer(_ronciere, _barriere.global_position, 2.2)
	Sons.jouer("ronces_jaillissent", _barriere.global_position, 4.0)
	Rythme.secouer(0.35)


# --- La victoire ---------------------------------------------------------------

func _on_boss_mort() -> void:
	Partie.oublier_l_etape()   # Le donjon est fini : il repartira du début.
	(_ronciere.get_node("Ambiance") as AmbianceRonciere).delivrer()
	await get_tree().create_timer(DELAI_DE_LA_SORTIE, false).timeout
	if _barriere != null:
		_barriere.casser()
	var place: Vector3 = _place_libre()
	_ronciere.deplacer_le_portail(global_transform.translated_local(place))
	var coffre := Coffre.new()
	coffre.fruit_du_donjon = FRUIT_DE_LA_RONCIERE
	add_child(coffre)
	coffre.position = place + COFFRE_A_COTE
	coffre.rotation.y = deg_to_rad(20.0)
	sortie_ouverte.emit()


# Ni sur son corps, ni sur le héros : le portail l'emporterait aussitôt.
func _place_libre() -> Vector3:
	for place: Vector3 in SORTIES:
		if [_boss, _heros].all(func(corps: Node3D) -> bool:
				return corps == null or corps.global_position.distance_to(global_transform * place) > PLACE_LIBRE):
			return place
	return SORTIES[1]

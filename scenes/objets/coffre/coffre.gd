extends Node3D
class_name Coffre
## Coffre : le butin du donjon, posé près du portail de sortie après le boss.
##
## Pendant le donjon, l'or des créatures n'est pas donné à chaque mort (plus
## de « +5 or » en gros) : il est mis de côté (`Partie.or_du_donjon`). Ce
## coffre le donne d'un coup. Le héros s'approche, « [G] Ouvrir le coffre »,
## le couvercle bascule, un peu de lumière dorée en sort, le son des pièces,
## et un bilan court s'affiche : l'or gagné et les créatures vaincues.
##
## Si `donne_un_fruit` est vrai (le coffre du château), un fruit de pouvoir en
## sort aussi et flotte au-dessus : « [G] Manger ». C'est `Partie` qui choisit
## lequel, et qui le retient. Quand on les a tous, il n'y a plus que l'or.
## Un donjon qui a son propre fruit le nomme dans `fruit_du_donjon` (le Givre
## pour la mine) : il n'en sort que la première fois.
##
## Il est fabriqué par le calcul (des planches de bois et des ferrures, avec
## les textures photographiées de la ville) : pas besoin de modèle.
##
##     var coffre := Coffre.new()
##     zone.add_child(coffre)
##     coffre.position = ...

const DOSSIER_TEXTURES: String = "res://assets/textures/ville/"
## La taille de la caisse (largeur, hauteur, profondeur), en mètres.
const TAILLE: Vector3 = Vector3(1.1, 0.55, 0.66)
const EPAISSEUR_FERRURE: float = 0.025
const RAYON: float = 2.6
const HAUTEUR_RAPPEL: float = 1.5
const COULEUR_RAPPEL: Color = Color(0.93, 0.88, 0.75)
const COULEUR_OR: Color = Color(1.0, 0.82, 0.35)
## Le couvercle s'ouvre de tant de degrés, en tant de secondes.
const OUVERTURE: float = 105.0
const DUREE_OUVERTURE: float = 0.7
const DUREE_DU_BILAN: float = 4.5
## Avec un fruit au-dessus du coffre, le bilan s'affiche plus haut.
const HAUTEUR_DU_BILAN_AVEC_FRUIT: float = 1.35
## Le fruit flotte un peu plus haut que sur un autel, pour dépasser le couvercle.
const HAUTEUR_DU_FRUIT_EN_PLUS: float = 0.35
const SCENE_FRUIT: PackedScene = preload("res://scenes/objets/fruit/fruit.tscn")
## Le fruit sort quand le couvercle est presque levé.
const DELAI_DU_FRUIT: float = 0.55

## Un fruit de pouvoir sort du coffre avec l'or. À régler avant de l'ouvrir.
var donne_un_fruit: bool = false
## Le fruit propre à ce donjon (une clé de `PouvoirsHeros.FRUITS`), ou "".
var fruit_du_donjon: String = ""

var _heros_proche: bool = false
var _est_ouvert: bool = false
var _charniere: Node3D = null
var _rappel: Label3D = null
var _lueur: OmniLight3D = null


func _ready() -> void:
	_fabriquer_la_caisse()
	var zone := Area3D.new()
	zone.collision_layer = 1 << 6     # couche 7 : interactions
	zone.collision_mask = 1 << 1      # couche 2 : le héros
	zone.monitorable = false
	var forme := SphereShape3D.new()
	forme.radius = RAYON
	var collision := CollisionShape3D.new()
	collision.shape = forme
	zone.add_child(collision)
	add_child(zone)
	zone.body_entered.connect(func(_corps: Node3D) -> void: _montrer_rappel(true))
	zone.body_exited.connect(func(_corps: Node3D) -> void: _montrer_rappel(false))
	_rappel = _etiquette(34, COULEUR_RAPPEL)
	_rappel.text = "[G] Ouvrir le coffre"
	_rappel.position = Vector3.UP * HAUTEUR_RAPPEL
	_rappel.visible = false


func _unhandled_input(evenement: InputEvent) -> void:
	if _est_ouvert or not _heros_proche or not evenement.is_action_pressed(&"interagir"):
		return
	get_viewport().set_input_as_handled()
	ouvrir()


## Ouvre le coffre et donne l'or du donjon.
func ouvrir() -> void:
	if _est_ouvert:
		return
	_est_ouvert = true
	_rappel.visible = false
	var creatures: int = Partie.creatures_du_donjon
	var total: int = Partie.donner_l_or_du_donjon()
	var bascule: Tween = create_tween()
	bascule.tween_property(_charniere, "rotation_degrees:x", -OUVERTURE, DUREE_OUVERTURE) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# Une lueur dorée monte de l'intérieur, puis s'adoucit.
	var lueur: Tween = create_tween()
	lueur.tween_property(_lueur, "light_energy", 2.2, 0.35)
	lueur.tween_property(_lueur, "light_energy", 0.6, 1.6)
	Sons.jouer("achat", global_position)
	var fruit: String = ""
	if fruit_du_donjon != "":
		fruit = Partie.trouver_ce_fruit(fruit_du_donjon)
	elif donne_un_fruit:
		fruit = Partie.trouver_un_fruit()
	_montrer_le_bilan(total, creatures, 0.0 if fruit == "" else HAUTEUR_DU_BILAN_AVEC_FRUIT)
	if fruit != "":
		get_tree().create_timer(DELAI_DU_FRUIT, false).timeout.connect(_sortir_le_fruit.bind(fruit))
	Evenements.coffre_ouvert.emit()


# Le fruit monte du fond du coffre et reste au-dessus, jusqu'à ce qu'on le mange.
func _sortir_le_fruit(nom: String) -> void:
	if not is_inside_tree():
		return   # On a déjà quitté la zone.
	var fruit: Fruit = SCENE_FRUIT.instantiate()
	fruit.pouvoir = nom
	fruit.repousse = false
	fruit.sur_autel = false
	fruit.avec_touche = true
	fruit.position.y = HAUTEUR_DU_FRUIT_EN_PLUS
	add_child(fruit)
	fruit.surgir(TAILLE.y * 0.6 - HAUTEUR_DU_FRUIT_EN_PLUS)
	Sons.jouer("fruit_apparait", global_position)


func _montrer_rappel(proche: bool) -> void:
	_heros_proche = proche
	_rappel.visible = proche and not _est_ouvert


func _montrer_le_bilan(total: int, creatures: int, plus_haut: float = 0.0) -> void:
	var bilan: Label3D = _etiquette(40, COULEUR_OR)
	var lignes: PackedStringArray = PackedStringArray(["Butin du donjon : %d or" % total])
	if creatures > 0:
		lignes.append("%d créatures vaincues" % creatures)
	bilan.text = "\n".join(lignes)
	bilan.position = Vector3.UP * (HAUTEUR_RAPPEL - 0.2 + plus_haut)
	bilan.modulate.a = 0.0
	var anime: Tween = create_tween()
	anime.tween_interval(DUREE_OUVERTURE * 0.6)
	anime.tween_property(bilan, "modulate:a", 1.0, 0.3)
	anime.parallel().tween_property(bilan, "position:y", HAUTEUR_RAPPEL + 0.25 + plus_haut, 0.6) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	anime.tween_interval(DUREE_DU_BILAN)
	anime.tween_property(bilan, "modulate:a", 0.0, 0.6)
	anime.tween_callback(bilan.queue_free)


# --- La caisse -------------------------------------------------------------

func _fabriquer_la_caisse() -> void:
	var bois: StandardMaterial3D = _matiere("bois", 0.6, Color(0.62, 0.48, 0.36))
	var fer: StandardMaterial3D = _matiere("fer", 0.4, Color(0.42, 0.42, 0.44), 0.7)
	var l: float = TAILLE.x
	var h: float = TAILLE.y
	var p: float = TAILLE.z
	# Le corps : le fond et quatre parois (on voit l'intérieur une fois ouvert).
	var e: float = 0.05
	_boite(Vector3(0, e / 2, 0), Vector3(l, e, p), bois)
	_boite(Vector3(0, h / 2, p / 2 - e / 2), Vector3(l, h, e), bois)
	_boite(Vector3(0, h / 2, -p / 2 + e / 2), Vector3(l, h, e), bois)
	_boite(Vector3(l / 2 - e / 2, h / 2, 0), Vector3(e, h, p - 2 * e), bois)
	_boite(Vector3(-l / 2 + e / 2, h / 2, 0), Vector3(e, h, p - 2 * e), bois)
	# Les ferrures : deux bandes autour de la caisse, et les coins.
	for x: float in [-l * 0.3, l * 0.3]:
		_boite(Vector3(x, h / 2, p / 2 + EPAISSEUR_FERRURE / 2), Vector3(0.07, h, EPAISSEUR_FERRURE), fer)
		_boite(Vector3(x, h / 2, -p / 2 - EPAISSEUR_FERRURE / 2), Vector3(0.07, h, EPAISSEUR_FERRURE), fer)
	# Des pièces d'or au fond, qu'on voit une fois le couvercle levé.
	var pieces := StandardMaterial3D.new()
	pieces.albedo_color = COULEUR_OR
	pieces.metallic = 0.9
	pieces.roughness = 0.35
	_boite(Vector3(0, h * 0.55, 0), Vector3(l - 2 * e, 0.06, p - 2 * e), pieces)
	# Le couvercle, autour d'une charnière à l'arrière (côté -Z).
	_charniere = Node3D.new()
	_charniere.position = Vector3(0, h, -p / 2)
	add_child(_charniere)
	var couvercle := MeshInstance3D.new()
	var demi_rond := CylinderMesh.new()
	demi_rond.top_radius = p / 2
	demi_rond.bottom_radius = p / 2
	demi_rond.height = l
	demi_rond.radial_segments = 16
	couvercle.mesh = demi_rond
	couvercle.material_override = bois
	couvercle.rotation_degrees = Vector3(0, 0, 90)
	couvercle.scale = Vector3(0.55, 1, 1)   # un dos bombé, pas un rondin
	couvercle.position = Vector3(0, 0, p / 2)
	_charniere.add_child(couvercle)
	var serrure := MeshInstance3D.new()
	var plaque := BoxMesh.new()
	plaque.size = Vector3(0.12, 0.14, 0.03)
	serrure.mesh = plaque
	serrure.material_override = fer
	serrure.position = Vector3(0, -0.02, p + 0.01)
	_charniere.add_child(serrure)
	# La lueur de l'or, éteinte tant que le coffre est fermé.
	_lueur = OmniLight3D.new()
	_lueur.light_color = COULEUR_OR
	_lueur.light_energy = 0.0
	_lueur.omni_range = 2.5
	_lueur.position = Vector3(0, h + 0.2, 0)
	add_child(_lueur)
	# On ne passe pas à travers.
	var corps := StaticBody3D.new()
	corps.collision_layer = 1
	corps.collision_mask = 0
	var forme := BoxShape3D.new()
	forme.size = Vector3(l, h + 0.2, p)
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position = Vector3(0, (h + 0.2) / 2, 0)
	corps.add_child(collision)
	add_child(corps)


func _boite(centre: Vector3, taille: Vector3, matiere: Material) -> void:
	var maillage := MeshInstance3D.new()
	var boite := BoxMesh.new()
	boite.size = taille
	maillage.mesh = boite
	maillage.material_override = matiere
	maillage.position = centre
	add_child(maillage)


# Une matière photographiée, posée sans UV (comme le décor de la ville).
func _matiere(nom: String, taille: float, teinte: Color, metal: float = 0.0) -> StandardMaterial3D:
	var extension: String = ".png" if nom == "fer" else ".jpg"
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = teinte
	matiere.albedo_texture = load(DOSSIER_TEXTURES + nom + "_albedo" + extension)
	matiere.normal_enabled = true
	matiere.normal_texture = load(DOSSIER_TEXTURES + nom + "_normal" + extension)
	matiere.roughness_texture = load(DOSSIER_TEXTURES + nom + "_rugosite" + extension)
	matiere.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	matiere.metallic = metal
	matiere.uv1_triplanar = true
	matiere.uv1_world_triplanar = true
	matiere.uv1_scale = Vector3.ONE / taille
	return matiere


func _etiquette(taille: int, couleur: Color) -> Label3D:
	var etiquette := Label3D.new()
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiquette.pixel_size = 0.004
	etiquette.font_size = taille
	etiquette.outline_size = 8
	etiquette.modulate = couleur
	etiquette.no_depth_test = true
	add_child(etiquette)
	return etiquette

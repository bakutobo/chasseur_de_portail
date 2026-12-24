extends Area3D
class_name Marchand
## Marchand : un habitant à qui l'on peut parler.
##
## On le pose comme enfant d'un habitant de la ville (il le suit). Quand le
## héros s'approche, un rappel apparaît au-dessus de sa tête :
## « [G] Parler à l'armurier ». La touche `interagir` (G, ou le haut de la
## croix à la manette) ouvre alors :
##   - ARMURIER : la boutique (`Boutique`, ui/boutique/) ;
##   - PALEFRENIER : une bulle avec sa réplique (la monture viendra plus tard).
##
## Pour ajouter un marchand : un nœud `Marchand` sous l'habitant, sa `sorte`,
## son `nom_affiche` et, s'il n'a pas de boutique, sa `replique`.

enum Sorte { ARMURIER, PALEFRENIER }

const BOUTIQUE: Script = preload("res://ui/boutique/boutique.gd")
## On peut lui parler à moins de tant de mètres.
const RAYON: float = 4.2
const HAUTEUR_RAPPEL: float = 2.45
const DUREE_BULLE: float = 3.5
const COULEUR_RAPPEL: Color = Color(0.93, 0.88, 0.75)
const COULEUR_BULLE: Color = Color(1.0, 0.97, 0.9)
## Le geste de l'habitant quand il parle.
const GESTE_PARLER: StringName = &"Idle_Talking"

@export var sorte: Sorte = Sorte.ARMURIER
@export var nom_affiche: String = "l'armurier"
@export_multiline var replique: String = ""

var _heros_proche: bool = false
var _rappel: Label3D = null
var _bulle: Label3D = null
var _boutique: Boutique = null


func _ready() -> void:
	collision_layer = 1 << 6     # couche 7 : interactions
	collision_mask = 1 << 1      # couche 2 : le héros
	monitorable = false
	var forme := SphereShape3D.new()
	forme.radius = RAYON
	var collision := CollisionShape3D.new()
	collision.shape = forme
	add_child(collision)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	_rappel = _etiquette(34, COULEUR_RAPPEL)
	# « à le forgeron » se dit « au forgeron ».
	_rappel.text = ("[G] Parler à %s" % nom_affiche).replace(" à le ", " au ").replace(" à les ", " aux ")
	_rappel.position = Vector3.UP * HAUTEUR_RAPPEL
	_rappel.visible = false
	_bulle = _etiquette(34, COULEUR_BULLE)
	_bulle.position = Vector3.UP * (HAUTEUR_RAPPEL + 0.35)
	_bulle.visible = false


func _unhandled_input(evenement: InputEvent) -> void:
	if not _heros_proche or not evenement.is_action_pressed(&"interagir"):
		return
	if _boutique != null and is_instance_valid(_boutique):
		return
	get_viewport().set_input_as_handled()
	match sorte:
		Sorte.ARMURIER:
			_ouvrir_la_boutique()
		Sorte.PALEFRENIER:
			_dire(replique)


func _ouvrir_la_boutique() -> void:
	_rappel.visible = false
	_boutique = BOUTIQUE.new() as Boutique
	_boutique.titre = "L'armurier"
	get_tree().root.add_child(_boutique)
	_boutique.fermee.connect(func() -> void: _rappel.visible = _heros_proche)
	_faire_parler(2.0)
	Sons.jouer("bonjour_marchand", global_position)


func _dire(texte: String) -> void:
	_bulle.text = texte
	_bulle.visible = true
	_bulle.modulate.a = 1.0
	_rappel.visible = false
	_faire_parler(DUREE_BULLE)
	Sons.jouer("bonjour_marchand", global_position)
	var effacement: Tween = create_tween()
	effacement.tween_interval(DUREE_BULLE)
	effacement.tween_property(_bulle, "modulate:a", 0.0, 0.4)
	effacement.tween_callback(func() -> void:
		_bulle.visible = false
		_rappel.visible = _heros_proche)


# L'habitant joue son geste « parler » un moment, puis reprend le sien.
func _faire_parler(duree: float) -> void:
	var habitant: Node = get_parent()
	if not habitant.has_method(&"_jouer"):
		return
	var geste_habituel: StringName = habitant.get(&"geste_sur_place")
	habitant.call(&"_jouer", GESTE_PARLER)
	get_tree().create_timer(duree).timeout.connect(func() -> void:
		if is_instance_valid(habitant):
			habitant.call(&"_jouer", geste_habituel))


func _etiquette(taille: int, couleur: Color) -> Label3D:
	var etiquette := Label3D.new()
	etiquette.font_size = taille
	etiquette.pixel_size = 0.006
	etiquette.outline_size = 10
	etiquette.modulate = couleur
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiquette.no_depth_test = true
	etiquette.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	etiquette.width = 520.0
	add_child(etiquette)
	return etiquette


func _on_body_entered(corps: Node3D) -> void:
	if corps is Heros:
		_heros_proche = true
		_rappel.visible = not _bulle.visible


func _on_body_exited(corps: Node3D) -> void:
	if corps is Heros:
		_heros_proche = false
		_rappel.visible = false

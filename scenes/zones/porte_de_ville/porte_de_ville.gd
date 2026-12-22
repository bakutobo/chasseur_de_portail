extends Area3D
class_name PorteDeVille
## PorteDeVille : la grande porte d'une ville, par où l'on part en voyage.
##
## On la pose dans l'ouverture de la porte. Un nom flotte toujours au-dessus ;
## quand le héros s'approche, « [G] Choisir où aller » s'affiche, et la touche
## `interagir` ouvre la liste des villes (`ChoixDeVille`, ui/choix_de_ville/).
##
## Le héros arrive à côté, sur `DepartHeros` : la zone d'approche s'arrête avant
## ce point, pour que la phrase ne soit pas là dès l'arrivée.

const COULEUR_DU_NOM: Color = Color(0.93, 0.88, 0.75)
const HAUTEUR_DU_NOM: float = 3.1
const HAUTEUR_DU_RAPPEL: float = 2.5
## Le nom s'efface au loin : il ne doit pas gêner la vue depuis la ville.
const DISTANCE_DU_NOM: float = 24.0

@export var nom_affiche: String = "Porte de la ville"
@export var rappel: String = "[G] Choisir où aller"
## La largeur, la hauteur et la profondeur de la zone d'approche.
@export var taille: Vector3 = Vector3(7.0, 3.0, 5.0)

var _heros: Heros = null
var _rappel: Label3D = null
var _fenetre: ChoixDeVille = null


func _ready() -> void:
	collision_layer = 1 << 6     # couche 7 : interactions
	collision_mask = 1 << 1      # couche 2 : le héros
	monitorable = false
	var forme := BoxShape3D.new()
	forme.size = taille
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position.y = taille.y / 2.0
	add_child(collision)
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)
	var nom: Label3D = _etiquette(nom_affiche, 44, HAUTEUR_DU_NOM)
	nom.visibility_range_end = DISTANCE_DU_NOM
	_rappel = _etiquette(rappel, 34, HAUTEUR_DU_RAPPEL)
	_rappel.visible = false


func _unhandled_input(evenement: InputEvent) -> void:
	if _heros == null or _heros.est_en_cinematique or _heros.est_mort or is_instance_valid(_fenetre) \
			or not evenement.is_action_pressed(&"interagir"):
		return
	get_viewport().set_input_as_handled()
	_rappel.visible = false
	_fenetre = ChoixDeVille.new()
	_fenetre.fermee.connect(func() -> void: _rappel.visible = _heros != null)
	get_tree().root.add_child(_fenetre)


func _etiquette(texte: String, taille_du_texte: int, hauteur: float) -> Label3D:
	var etiquette := Label3D.new()
	etiquette.text = texte
	etiquette.font_size = taille_du_texte
	etiquette.pixel_size = 0.006
	etiquette.outline_size = 20   # large : le nom se lit aussi sur le ciel clair
	etiquette.outline_modulate = Color(0.05, 0.04, 0.03, 0.95)
	etiquette.modulate = COULEUR_DU_NOM
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiquette.position.y = hauteur
	add_child(etiquette)
	return etiquette


func _on_body_entered(corps: Node3D) -> void:
	if corps is Heros:
		_heros = corps as Heros
		_rappel.visible = true


func _on_body_exited(corps: Node3D) -> void:
	if corps == _heros:
		_heros = null
		_rappel.visible = false

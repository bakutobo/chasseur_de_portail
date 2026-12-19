extends Control
class_name BarreVie
## BarreVie : la barre de points de vie du héros, en haut à gauche.
##
## Elle ne connaît pas le héros. Elle écoute `Evenements.heros_vie_changee`
## et se redessine. La barre glisse doucement vers la nouvelle valeur, et
## devient rouge quand il reste moins de 30 % de vie.

const DUREE_GLISSEMENT: float = 0.25
const SEUIL_DANGER: float = 0.3
const COULEUR_NORMALE: Color = Color("44cc66")
const COULEUR_DANGER: Color = Color("ee3333")

var _animation: Tween = null

@onready var _barre: ProgressBar = $Barre
@onready var _texte: Label = $Texte
@onready var _remplissage: StyleBoxFlat = _barre.get_theme_stylebox("fill")


func _ready() -> void:
	Evenements.heros_vie_changee.connect(_on_heros_vie_changee)


func _on_heros_vie_changee(points: int, maximum: int) -> void:
	_barre.max_value = maximum
	_texte.text = "PV  %d / %d" % [points, maximum]

	var en_danger: bool = float(points) / maximum < SEUIL_DANGER
	_remplissage.bg_color = COULEUR_DANGER if en_danger else COULEUR_NORMALE

	if _animation != null:
		_animation.kill()
	_animation = create_tween()
	_animation.tween_property(_barre, "value", float(points), DUREE_GLISSEMENT)

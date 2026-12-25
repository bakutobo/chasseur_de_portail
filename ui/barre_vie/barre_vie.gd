extends Control
class_name BarreVie
## BarreVie : la barre de points de vie du héros, en haut à gauche.
##
## Elle ne connaît pas le héros. Elle écoute `Evenements.heros_vie_changee`
## et se redessine. Deux barres sont posées l'une sur l'autre :
##   - `Barre` (rouge) tombe tout de suite à la nouvelle valeur ;
##   - `Trace` (claire, derrière) la rejoint avec un petit retard : on voit
##     ainsi d'un coup d'œil combien de vie on vient de perdre.
## Sous 30 % de vie, le rouge devient vif.
## La fine ligne juste en dessous est celle du bouclier (voir `LigneBouclier`).

const DUREE_GLISSEMENT: float = 0.12
const RETARD_DE_LA_TRACE: float = 0.45
const DUREE_DE_LA_TRACE: float = 0.4
const SEUIL_DANGER: float = 0.3

var _animation: Tween = null

@onready var _barre: ProgressBar = $Barre
@onready var _trace: ProgressBar = $Trace
@onready var _texte: Label = $Texte
@onready var _remplissage: StyleBoxFlat = StyleJeu.habiller_barre(_barre, StyleJeu.SANG)


func _ready() -> void:
	StyleJeu.habiller_barre(_trace, StyleJeu.TRACE)
	# La barre rouge est posée sur la trace : son fond doit laisser voir à travers.
	_barre.add_theme_stylebox_override("background", StyleJeu.boite(Color.TRANSPARENT, 2))
	StyleJeu.habiller_texte(_texte, 22, StyleJeu.TEXTE_DISCRET)
	Evenements.heros_vie_changee.connect(_on_heros_vie_changee)


func _on_heros_vie_changee(points: int, maximum: int) -> void:
	_barre.max_value = maximum
	_trace.max_value = maximum
	_texte.text = "%d / %d" % [points, maximum]

	var en_danger: bool = float(points) / maximum < SEUIL_DANGER
	_remplissage.bg_color = StyleJeu.SANG_VIF if en_danger else StyleJeu.SANG

	if _animation != null:
		_animation.kill()
	_animation = create_tween()
	_animation.tween_property(_barre, "value", float(points), DUREE_GLISSEMENT)
	if points > _trace.value:
		_trace.value = points   # Un soin : la trace suit tout de suite.
	else:
		_animation.tween_interval(RETARD_DE_LA_TRACE)
		_animation.tween_property(_trace, "value", float(points), DUREE_DE_LA_TRACE)

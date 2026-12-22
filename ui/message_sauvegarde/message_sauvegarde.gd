extends CanvasLayer
class_name MessageSauvegarde
## MessageSauvegarde : « Partie sauvegardée », en petit, sous la bourse.
##
## Il apparaît doucement, reste un instant et s'efface. Si une autre sauvegarde
## arrive pendant qu'il est là, il reste simplement plus longtemps : il ne
## clignote pas. C'est l'autoload `Sauvegarde` qui le fabrique et le montre.

const TEXTE_REUSSI: String = "Partie sauvegardée"
const TEXTE_RATE: String = "La partie n'a pas pu être sauvegardée"
const TAILLE_TEXTE: int = 20
const DUREE_APPARITION: float = 0.3
const DUREE_VISIBLE: float = 1.8
const DUREE_EFFACEMENT: float = 0.7
## Au-dessus de la boutique (40) : on y voit que l'achat est sauvé.
const CALQUE: int = 45

var _texte: Label = null
var _animation: Tween = null


func _ready() -> void:
	layer = CALQUE
	_texte = Label.new()
	_texte.text = TEXTE_REUSSI
	_texte.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_texte.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_texte.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_texte.offset_left = -560.0
	_texte.offset_right = -40.0
	_texte.offset_top = 92.0
	_texte.modulate.a = 0.0
	add_child(_texte)


func montrer(est_reussie: bool = true) -> void:
	_texte.text = TEXTE_REUSSI if est_reussie else TEXTE_RATE
	StyleJeu.habiller_texte(_texte, TAILLE_TEXTE, StyleJeu.TEXTE_DISCRET if est_reussie else StyleJeu.SANG_VIF)
	if _animation != null:
		_animation.kill()
	# On repart de la transparence du moment : pas d'éclair s'il est déjà là.
	_animation = create_tween()
	_animation.tween_property(_texte, "modulate:a", 1.0, DUREE_APPARITION * (1.0 - _texte.modulate.a))
	_animation.tween_interval(DUREE_VISIBLE)
	_animation.tween_property(_texte, "modulate:a", 0.0, DUREE_EFFACEMENT)

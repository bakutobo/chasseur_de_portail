extends Control
class_name Bourse
## Bourse : l'or et les potions du héros, en haut à droite de l'écran.
##
## Une pièce dessinée et le total d'or, puis une fiole et le nombre de
## potions avec sa touche. Elle écoute `Evenements.or_change` et
## `potions_changees`. Quand l'or bouge, le chiffre grossit un instant et le
## gain s'affiche à côté (« +12 », ou « −200 » en rouge quand on dépense).

const COULEUR_OR: Color = Color(1.0, 0.82, 0.32)
const COULEUR_POTION: Color = Color(0.85, 0.16, 0.2)
const TAILLE_TEXTE: int = 28
const TAILLE_GAIN: int = 22
const DUREE_GAIN: float = 1.4
const TOUCHE_POTION: String = "C"

var _or: Label = null
var _gain: Label = null
var _potions: Label = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -360.0
	offset_top = 34.0
	offset_right = -36.0
	offset_bottom = 120.0
	var fond := PanelContainer.new()
	fond.add_theme_stylebox_override("panel", StyleJeu.boite(StyleJeu.FOND, 2, StyleJeu.LAITON, 3))
	fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fond.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	fond.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(fond)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 10)
	fond.add_child(ligne)
	ligne.add_child(_marge(4))
	ligne.add_child(Icone.new(Icone.Sorte.PIECE))
	_or = _texte(TAILLE_TEXTE, COULEUR_OR)
	ligne.add_child(_or)
	_gain = _texte(TAILLE_GAIN, COULEUR_OR)
	_gain.modulate.a = 0.0
	ligne.add_child(_gain)
	ligne.add_child(_marge(10))
	ligne.add_child(Icone.new(Icone.Sorte.POTION))
	_potions = _texte(TAILLE_TEXTE, StyleJeu.TEXTE)
	ligne.add_child(_potions)
	ligne.add_child(_marge(4))
	Evenements.or_change.connect(_on_or_change)
	Evenements.potions_changees.connect(_on_potions_changees)


func _on_or_change(total: int, gain: int) -> void:
	_or.text = str(total)
	if gain == 0:
		return
	_gain.text = ("+%d" % gain) if gain > 0 else ("−%d" % -gain)
	_gain.add_theme_color_override("font_color", COULEUR_OR if gain > 0 else StyleJeu.SANG_VIF)
	_gain.modulate.a = 1.0
	var anime: Tween = create_tween()
	anime.tween_property(_gain, "modulate:a", 0.0, DUREE_GAIN).set_delay(0.6)
	_or.pivot_offset = _or.size / 2.0
	_or.scale = Vector2.ONE * 1.25
	create_tween().tween_property(_or, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)


func _on_potions_changees(nombre: int, maximum: int) -> void:
	_potions.text = "%d / %d  [%s]" % [nombre, maximum, TOUCHE_POTION]


func _texte(taille: int, couleur: Color) -> Label:
	var texte := Label.new()
	StyleJeu.habiller_texte(texte, taille, couleur)
	texte.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return texte


func _marge(largeur: int) -> Control:
	var vide := Control.new()
	vide.custom_minimum_size = Vector2(largeur, 0)
	return vide

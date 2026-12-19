extends Control
class_name BarreCompetences
## BarreCompetences : les 6 cases de compétences, en bas au milieu.
##
## Cases 1 à 3 : les compétences de l'arme (touches A, R, T).
## Cases 4 à 6 : les compétences de Monarque (touches Y, U, H).
## Une case verrouillée est grisée : on la débloquera avec les points de
## compétence (menu C, étape suivante). Quand une compétence est utilisée,
## le jeu annonce `Evenements.competence_utilisee(case, recharge)` et la case
## se vide de bas en haut pendant la recharge.
##
## Pour débloquer une case par script : `barre.debloquer(0)`.

const TOUCHES: Array[String] = ["A", "R", "T", "Y", "U", "H"]
const NOMS: Array[String] = ["Comp. 1", "Comp. 2", "Comp. 3", "Échange", "Domaine", "Furtivité"]
const TAILLE_CASE: Vector2 = Vector2(96, 96)
const ESPACE: float = 12.0

var _cases: Array[Panel] = []
var _recharges: Array[ColorRect] = []
var _textes_recharge: Array[Label] = []
var _fin_recharge: Array[float] = []   # moment (en secondes) où la case est prête
var _duree_recharge: Array[float] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rangee: HBoxContainer = HBoxContainer.new()
	rangee.add_theme_constant_override("separation", int(ESPACE))
	rangee.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	rangee.grow_horizontal = Control.GROW_DIRECTION_BOTH
	rangee.grow_vertical = Control.GROW_DIRECTION_BEGIN
	rangee.offset_top = -200.0
	rangee.offset_bottom = -100.0
	rangee.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rangee)
	for i: int in TOUCHES.size():
		var case: Panel = _fabriquer_case(i)
		rangee.add_child(case)
		_cases.append(case)
		_fin_recharge.append(0.0)
		_duree_recharge.append(1.0)
		debloquer(i, false)
	Evenements.competence_utilisee.connect(_on_competence_utilisee)


func _process(_delta: float) -> void:
	var maintenant: float = Time.get_ticks_msec() / 1000.0
	for i: int in _cases.size():
		var reste: float = _fin_recharge[i] - maintenant
		var voile: ColorRect = _recharges[i]
		voile.visible = reste > 0.0
		if reste > 0.0:
			var part: float = clampf(reste / _duree_recharge[i], 0.0, 1.0)
			voile.anchor_top = 1.0 - part
			_textes_recharge[i].text = "%.1f" % reste
		else:
			_textes_recharge[i].text = ""


## Débloque une case (ou la reverrouille avec `etat = false`).
func debloquer(emplacement: int, etat: bool = true) -> void:
	_cases[emplacement].modulate = Color.WHITE if etat else Color(1, 1, 1, 0.35)


func _fabriquer_case(i: int) -> Panel:
	var case: Panel = Panel.new()
	case.custom_minimum_size = TAILLE_CASE
	case.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fond: StyleBoxFlat = StyleBoxFlat.new()
	fond.bg_color = Color(0, 0, 0, 0.65)
	fond.set_border_width_all(3)
	fond.border_color = Color(1, 1, 1, 0.85) if i < 3 else Color(0.7, 0.45, 1, 0.9)
	fond.set_corner_radius_all(8)
	case.add_theme_stylebox_override("panel", fond)

	var voile: ColorRect = ColorRect.new()
	voile.color = Color(0, 0, 0, 0.7)
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	voile.visible = false
	case.add_child(voile)
	_recharges.append(voile)

	var touche: Label = Label.new()
	touche.text = TOUCHES[i]
	touche.add_theme_font_size_override("font_size", 40)
	touche.set_anchors_preset(Control.PRESET_CENTER)
	touche.grow_horizontal = Control.GROW_DIRECTION_BOTH
	touche.grow_vertical = Control.GROW_DIRECTION_BOTH
	case.add_child(touche)

	var nom: Label = Label.new()
	nom.text = NOMS[i]
	nom.add_theme_font_size_override("font_size", 16)
	nom.position = Vector2(6, 4)
	case.add_child(nom)

	var temps: Label = Label.new()
	temps.add_theme_font_size_override("font_size", 24)
	temps.add_theme_color_override("font_color", Color(1, 0.9, 0.4))
	temps.position = Vector2(6, 66)
	case.add_child(temps)
	_textes_recharge.append(temps)
	return case


func _on_competence_utilisee(emplacement: int, recharge: float) -> void:
	if emplacement < 0 or emplacement >= _cases.size():
		return
	_duree_recharge[emplacement] = maxf(recharge, 0.01)
	_fin_recharge[emplacement] = Time.get_ticks_msec() / 1000.0 + recharge

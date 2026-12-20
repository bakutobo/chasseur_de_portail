extends Control
class_name BarreCompetences
## BarreCompetences : la case du pouvoir, en bas à droite.
##
## Pour l'instant il n'y a qu'UNE case : le pouvoir du fruit que le héros a
## mangé (touche R). Elle reste cachée tant qu'il n'a rien mangé.
## Elle écoute deux annonces d'`Evenements` :
##   - `pouvoir_change(fruit)` : elle prend la couleur et le nom du pouvoir ;
##   - `competence_utilisee(0, recharge)` : un voile sombre la recouvre et
##     descend pendant la recharge, avec les secondes qui restent.
##
## Le jour où le héros aura d'autres compétences, on ajoutera des cases ici.

const TOUCHE: String = "R"
const TAILLE_CASE: float = 96.0
const MARGE: float = 48.0
const HAUTEUR_AU_DESSUS_DU_BAS: float = 70.0

var _fin_recharge: float = 0.0     # moment (en secondes) où le pouvoir est prêt
var _duree_recharge: float = 1.0

var _case: Panel
var _pastille: Panel
var _voile: ColorRect
var _temps: Label
var _nom: Label
var _style_case: StyleBoxFlat
var _style_pastille: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fabriquer()
	visible = false
	Evenements.pouvoir_change.connect(_on_pouvoir_change)
	Evenements.competence_utilisee.connect(_on_competence_utilisee)


func _process(_delta: float) -> void:
	var reste: float = _fin_recharge - Time.get_ticks_msec() / 1000.0
	_voile.visible = reste > 0.0
	_temps.text = ("%.0f" % ceilf(reste)) if reste > 0.0 else ""
	if reste > 0.0:
		# Le voile couvre la case, puis se retire par le haut.
		_voile.anchor_top = 1.0 - clampf(reste / _duree_recharge, 0.0, 1.0)


func _on_pouvoir_change(fruit: String) -> void:
	var fiche: Dictionary = PouvoirsHeros.FRUITS[fruit]
	var couleur: Color = fiche["couleur"]
	_style_case.border_color = couleur.darkened(0.25)
	_style_pastille.bg_color = couleur
	_nom.text = fiche["pouvoir"]
	_fin_recharge = 0.0
	visible = true
	# La case arrive en grossissant un peu : on remarque le nouveau pouvoir.
	_case.pivot_offset = _case.size * 0.5
	_case.scale = Vector2.ONE * 1.4
	create_tween().tween_property(_case, "scale", Vector2.ONE, 0.35) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_competence_utilisee(emplacement: int, recharge: float) -> void:
	if emplacement != 0:
		return
	_duree_recharge = maxf(recharge, 0.01)
	_fin_recharge = Time.get_ticks_msec() / 1000.0 + recharge


# Construit la case : un cadre, une pastille de la couleur du pouvoir, la
# touche, le voile de recharge, et le nom du pouvoir au-dessus.
func _fabriquer() -> void:
	_case = Panel.new()
	_case.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_case.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_case.offset_left = -MARGE - TAILLE_CASE
	_case.offset_right = -MARGE
	_case.offset_top = -HAUTEUR_AU_DESSUS_DU_BAS - TAILLE_CASE
	_case.offset_bottom = -HAUTEUR_AU_DESSUS_DU_BAS
	_style_case = StyleJeu.boite(StyleJeu.FOND, 3, StyleJeu.LAITON, 6)
	_case.add_theme_stylebox_override("panel", _style_case)
	add_child(_case)

	_pastille = Panel.new()
	_pastille.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pastille.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pastille.offset_left = 26.0
	_pastille.offset_top = 26.0
	_pastille.offset_right = -26.0
	_pastille.offset_bottom = -26.0
	_style_pastille = StyleJeu.boite(Color.WHITE, 0, StyleJeu.LAITON, 30)
	_pastille.add_theme_stylebox_override("panel", _style_pastille)
	_case.add_child(_pastille)

	_voile = ColorRect.new()
	_voile.color = Color(0.0, 0.0, 0.0, 0.75)
	_voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_voile.offset_left = 3.0
	_voile.offset_top = 3.0
	_voile.offset_right = -3.0
	_voile.offset_bottom = -3.0
	_voile.visible = false
	_case.add_child(_voile)

	_temps = Label.new()
	_temps.set_anchors_preset(Control.PRESET_FULL_RECT)
	_temps.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_temps.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	StyleJeu.habiller_texte(_temps, 38)
	_case.add_child(_temps)

	var touche := Label.new()
	touche.text = TOUCHE
	touche.position = Vector2(8.0, 2.0)
	StyleJeu.habiller_texte(touche, 22, StyleJeu.LAITON_CLAIR)
	_case.add_child(touche)

	_nom = Label.new()
	_nom.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_nom.offset_left = -MARGE - 500.0
	_nom.offset_right = -MARGE
	_nom.offset_top = -HAUTEUR_AU_DESSUS_DU_BAS - TAILLE_CASE - 36.0
	_nom.offset_bottom = -HAUTEUR_AU_DESSUS_DU_BAS - TAILLE_CASE - 6.0
	_nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	StyleJeu.habiller_texte(_nom, 22)
	add_child(_nom)

extends Control
class_name ViseurArc
## ViseurArc : la courbe que le joueur voit quand il vise à l'arc.
##
##   - C'est le chemin de la flèche si on lâche maintenant. Plus l'arc est
##     bandé, plus elle va loin.
##   - Elle est rouge. Elle devient verte quand la flèche arrive sur un ennemi.
##   - Au bout, un rond montre où la flèche se plante.
##   - Quand l'arc arrive à fond, tout s'éclaire un court instant et le rond
##     grossit : c'est le moment de lâcher (tir parfait).
##   - Le bras fatigue : la courbe tremble.
##
## Il écoute `Evenements.visee_a_l_arc`. Rien ne change d'un coup : la couleur,
## la lumière et l'apparition se font en douceur.

const ROUGE: Color = Color(0.93, 0.20, 0.15)
const VERT: Color = Color(0.32, 0.88, 0.36)
const OMBRE: Color = Color(0, 0, 0, 0.5)
const EPAISSEUR: float = 5.0
const EPAISSEUR_DE_L_OMBRE: float = 9.0
const RAYON_DE_L_ARRIVEE: float = 12.0
const RAYON_PARFAIT: float = 17.0
const RAYON_DU_POINT: float = 4.0
## Près de l'arc, la courbe est transparente : elle ne cache pas le héros.
const PART_TRANSPARENTE: float = 0.3
## Deux points de la courbe plus près que ça (en pixels) n'en font qu'un.
const ESPACE_MINIMAL: float = 3.0
## Au moment parfait, la couleur va vers le blanc, de cette part.
const PART_DE_BLANC: float = 0.55
## Les changements, en parts par seconde (10 = un dixième de seconde).
const VITESSE_D_APPARITION: float = 9.0
const VITESSE_DE_LA_COULEUR: float = 9.0
const VITESSE_DE_L_ECLAT: float = 14.0

var _courbe: PackedVector2Array = PackedVector2Array()
var _arrivee: Vector2 = Vector2.INF
var _vise: bool = false
var _sur_un_ennemi: bool = false
var _parfait: bool = false

var _visible: float = 0.0
var _vert: float = 0.0
var _eclat: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Evenements.visee_a_l_arc.connect(_on_visee_a_l_arc)


func _on_visee_a_l_arc(courbe: PackedVector2Array, arrivee: Vector2, sur_un_ennemi: bool,
		parfait: bool) -> void:
	_vise = not courbe.is_empty()
	_parfait = parfait
	if _vise:
		# Une nouvelle courbe prend tout de suite la bonne couleur.
		if _visible == 0.0:
			_vert = 1.0 if sur_un_ennemi else 0.0
		_sur_un_ennemi = sur_un_ennemi
		_arrivee = arrivee
		_courbe = _sans_les_points_serres(courbe)
	queue_redraw()


func _process(delta: float) -> void:
	if not _vise and _visible == 0.0:
		return
	_visible = move_toward(_visible, 1.0 if _vise else 0.0, VITESSE_D_APPARITION * delta)
	_vert = move_toward(_vert, 1.0 if _sur_un_ennemi else 0.0, VITESSE_DE_LA_COULEUR * delta)
	_eclat = move_toward(_eclat, 1.0 if _parfait else 0.0, VITESSE_DE_L_ECLAT * delta)
	queue_redraw()


func _sans_les_points_serres(courbe: PackedVector2Array) -> PackedVector2Array:
	var gardes := PackedVector2Array()
	for point: Vector2 in courbe:
		if gardes.is_empty() or gardes[-1].distance_to(point) >= ESPACE_MINIMAL:
			gardes.append(point)
	return gardes


func _draw() -> void:
	if _visible <= 0.0:
		return
	var couleur: Color = ROUGE.lerp(VERT, _vert).lerp(Color.WHITE, _eclat * PART_DE_BLANC)
	if _courbe.size() >= 2:
		draw_polyline_colors(_courbe, _degrade(OMBRE), EPAISSEUR_DE_L_OMBRE, true)
		draw_polyline_colors(_courbe, _degrade(couleur), EPAISSEUR, true)
	if not _arrivee.is_finite():
		return
	couleur.a = _visible
	var ombre: Color = Color(OMBRE, OMBRE.a * _visible)
	var rayon: float = lerpf(RAYON_DE_L_ARRIVEE, RAYON_PARFAIT, _eclat)
	draw_arc(_arrivee, rayon, 0.0, TAU, 40, ombre, 7.0, true)
	draw_arc(_arrivee, rayon, 0.0, TAU, 40, couleur, 3.5, true)
	draw_circle(_arrivee, RAYON_DU_POINT, couleur, true, -1.0, true)


# La couleur de chaque point : transparente près de l'arc, pleine au bout.
func _degrade(couleur: Color) -> PackedColorArray:
	var couleurs := PackedColorArray()
	for i: int in _courbe.size():
		var part: float = float(i) / (_courbe.size() - 1.0)
		couleurs.append(Color(couleur, couleur.a * _visible * smoothstep(0.0, PART_TRANSPARENTE, part)))
	return couleurs

extends Control
class_name ViseurArc
## ViseurArc : le petit point qui montre où part la flèche, à l'arc.
## Il est au milieu de l'écran, ou sur l'ennemi ciblé.
##
## Autour du point, quatre petits traits se resserrent pendant qu'il bande
## l'arc. Quand ils sont tout près du point (et deviennent dorés), l'arc est
## bandé à fond. Il écoute `Evenements.visee_a_l_arc`.

const RAYON_DU_POINT: float = 2.5
const ECART_AU_DEPART: float = 26.0
const ECART_BANDE: float = 9.0
const LONGUEUR_DES_TRAITS: float = 8.0
const EPAISSEUR: float = 2.0
const OMBRE: Color = Color(0, 0, 0, 0.55)

var _part: float = 0.0
var _tension: float = 0.0
var _place: Vector2 = Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Evenements.visee_a_l_arc.connect(_on_visee_a_l_arc)


func _on_visee_a_l_arc(part: float, tension: float, place: Vector2) -> void:
	_part = part
	_place = place
	_tension = tension
	queue_redraw()


func _draw() -> void:
	if _part <= 0.0:
		return
	var milieu: Vector2 = _place
	var couleur: Color = StyleJeu.LAITON_CLAIR if _tension >= 1.0 else StyleJeu.TEXTE
	couleur.a = _part
	var ombre: Color = OMBRE
	ombre.a *= _part
	draw_circle(milieu, RAYON_DU_POINT + 1.5, ombre)
	draw_circle(milieu, RAYON_DU_POINT, couleur)
	var ecart: float = lerpf(ECART_AU_DEPART, ECART_BANDE, _tension)
	for cote: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var debut: Vector2 = milieu + cote * ecart
		var fin: Vector2 = debut + cote * LONGUEUR_DES_TRAITS
		draw_line(debut, fin, ombre, EPAISSEUR + 2.0)
		draw_line(debut, fin, couleur, EPAISSEUR)

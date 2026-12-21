extends Control
class_name ViseurArc
## ViseurArc : ce que le joueur voit à l'écran quand il vise à l'arc.
##
##   - Le petit point : la flèche part vers lui, puis elle retombe.
##   - Les quatre traits autour se resserrent pendant qu'il bande l'arc.
##     Quand l'arc arrive à fond, tout devient doré un court instant, avec un
##     anneau : c'est le moment de lâcher (tir parfait).
##   - La courbe en pointillé : le chemin de la flèche si on lâche maintenant.
##     Plus l'arc est bandé, plus elle va loin. Au bout, un petit rond montre
##     où elle se plante ; il devient rouge sur un ennemi.
##   - Le bras fatigue : tout tremble, la courbe aussi.
##
## Il écoute `Evenements.visee_a_l_arc`.

const RAYON_DU_POINT: float = 3.5
const ECART_AU_DEPART: float = 34.0
const ECART_BANDE: float = 12.0
const LONGUEUR_DES_TRAITS: float = 11.0
const EPAISSEUR: float = 3.0
const OMBRE: Color = Color(0, 0, 0, 0.55)
const RAYON_DE_L_ANNEAU: float = 30.0
## Les points de la courbe : du plus près au plus loin.
const RAYON_PRES: float = 5.5
const RAYON_LOIN: float = 3.0
const FORCE_PRES: float = 0.8
const FORCE_LOIN: float = 1.0
## Sur l'écran, deux points ne sont jamais plus près que ça (en pixels).
const ESPACE_A_L_ECRAN: float = 15.0
const RAYON_DE_L_ARRIVEE: float = 11.0

var _part: float = 0.0
var _tension: float = 0.0
var _place: Vector2 = Vector2.ZERO
var _courbe: PackedVector2Array = PackedVector2Array()
var _arrivee: Vector2 = Vector2.INF
var _sur_un_ennemi: bool = false
var _parfait: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Evenements.visee_a_l_arc.connect(_on_visee_a_l_arc)


func _on_visee_a_l_arc(part: float, tension: float, place: Vector2, courbe: PackedVector2Array,
		arrivee: Vector2, sur_un_ennemi: bool, parfait: bool) -> void:
	_part = part
	_tension = tension
	_place = place
	_courbe = courbe
	_arrivee = arrivee
	_sur_un_ennemi = sur_un_ennemi
	_parfait = parfait
	queue_redraw()


func _draw() -> void:
	if _part <= 0.0:
		return
	var couleur: Color = StyleJeu.LAITON_CLAIR if _parfait else StyleJeu.TEXTE
	couleur.a = _part
	var ombre: Color = OMBRE
	ombre.a *= _part
	_dessiner_la_courbe(couleur, ombre)
	draw_circle(_place, RAYON_DU_POINT + 1.5, ombre)
	draw_circle(_place, RAYON_DU_POINT, couleur)
	var ecart: float = lerpf(ECART_AU_DEPART, ECART_BANDE, _tension)
	for cote: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT]:
		_trait(_place + cote * ecart, _place + cote * (ecart + LONGUEUR_DES_TRAITS), couleur, ombre)
	if _parfait:
		draw_arc(_place, RAYON_DE_L_ANNEAU, 0.0, TAU, 40, couleur, EPAISSEUR, true)


# Le chemin de la flèche, puis l'endroit où elle se plante.
func _dessiner_la_courbe(couleur: Color, ombre: Color) -> void:
	var dernier: Vector2 = Vector2.INF
	for i: int in _courbe.size():
		if dernier.is_finite() and _courbe[i].distance_to(dernier) < ESPACE_A_L_ECRAN:
			continue
		dernier = _courbe[i]
		var loin: float = float(i) / maxf(1.0, _courbe.size() - 1.0)
		var rayon: float = lerpf(RAYON_PRES, RAYON_LOIN, loin)
		var force: float = lerpf(FORCE_PRES, FORCE_LOIN, loin)
		draw_circle(_courbe[i], rayon + 1.0, Color(ombre, ombre.a * force))
		draw_circle(_courbe[i], rayon, Color(couleur, couleur.a * force))
	if not _arrivee.is_finite():
		return
	var arrivee: Color = Color(StyleJeu.SANG_VIF, _part) if _sur_un_ennemi else couleur
	draw_arc(_arrivee, RAYON_DE_L_ARRIVEE, 0.0, TAU, 32, ombre, EPAISSEUR + 3.0, true)
	draw_arc(_arrivee, RAYON_DE_L_ARRIVEE, 0.0, TAU, 32, arrivee, EPAISSEUR, true)
	draw_circle(_arrivee, RAYON_LOIN + 1.0, arrivee)


func _trait(debut: Vector2, fin: Vector2, couleur: Color, ombre: Color) -> void:
	draw_line(debut, fin, ombre, EPAISSEUR + 2.0)
	draw_line(debut, fin, couleur, EPAISSEUR)

extends Control
class_name ViseurArc
## ViseurArc : ce que le joueur voit à l'écran quand il vise à l'arc.
##
##   - Le petit point : la flèche part vers lui, puis elle retombe.
##   - Les quatre traits autour se resserrent pendant qu'il bande l'arc.
##     Quand l'arc arrive à fond, tout devient doré un court instant, avec un
##     anneau : c'est le moment de lâcher (tir parfait).
##   - Les repères dessous (10, 20, 30) : où la flèche retombe à cette
##     distance, en mètres. Plus l'arc est bandé, plus ils remontent.
##   - Le bras fatigue : tout le viseur tremble.
##
## Il écoute `Evenements.visee_a_l_arc`.

const RAYON_DU_POINT: float = 3.5
const ECART_AU_DEPART: float = 34.0
const ECART_BANDE: float = 12.0
const LONGUEUR_DES_TRAITS: float = 11.0
const EPAISSEUR: float = 3.0
const OMBRE: Color = Color(0, 0, 0, 0.55)
const RAYON_DE_L_ANNEAU: float = 30.0
const NOMS_DES_REPERES: Array[String] = ["10", "20", "30"]
## La moitié de la largeur d'un repère : plus c'est loin, plus il est petit.
const LARGEURS_DES_REPERES: Array[float] = [18.0, 13.0, 9.0]
const TAILLE_DES_NOMS: int = 22
const FORCE_DES_REPERES: float = 0.95

var _part: float = 0.0
var _tension: float = 0.0
var _place: Vector2 = Vector2.ZERO
var _reperes: PackedVector2Array = PackedVector2Array()
var _parfait: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Evenements.visee_a_l_arc.connect(_on_visee_a_l_arc)


func _on_visee_a_l_arc(part: float, tension: float, place: Vector2, reperes: PackedVector2Array,
		parfait: bool) -> void:
	_part = part
	_tension = tension
	_place = place
	_reperes = reperes
	_parfait = parfait
	queue_redraw()


func _draw() -> void:
	if _part <= 0.0:
		return
	var couleur: Color = StyleJeu.LAITON_CLAIR if _parfait else StyleJeu.TEXTE
	couleur.a = _part
	var ombre: Color = OMBRE
	ombre.a *= _part
	draw_circle(_place, RAYON_DU_POINT + 1.5, ombre)
	draw_circle(_place, RAYON_DU_POINT, couleur)
	var ecart: float = lerpf(ECART_AU_DEPART, ECART_BANDE, _tension)
	for cote: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT]:
		_trait(_place + cote * ecart, _place + cote * (ecart + LONGUEUR_DES_TRAITS), couleur, ombre)
	if _parfait:
		draw_arc(_place, RAYON_DE_L_ANNEAU, 0.0, TAU, 40, couleur, EPAISSEUR, true)
	_dessiner_les_reperes(ombre)


# Une petite échelle sous le point, avec la distance à côté.
func _dessiner_les_reperes(ombre: Color) -> void:
	var couleur: Color = StyleJeu.TEXTE
	couleur.a = _part * FORCE_DES_REPERES
	var police: Font = get_theme_default_font()
	for i: int in _reperes.size():
		var ou: Vector2 = _reperes[i]
		var cote := Vector2(LARGEURS_DES_REPERES[i], 0.0)
		_trait(ou - cote, ou + cote, couleur, ombre)
		var texte_ici: Vector2 = ou + Vector2(LARGEURS_DES_REPERES[0] + 8.0, TAILLE_DES_NOMS * 0.35)
		draw_string_outline(police, texte_ici, NOMS_DES_REPERES[i], HORIZONTAL_ALIGNMENT_LEFT, -1,
				TAILLE_DES_NOMS, 6, ombre)
		draw_string(police, texte_ici, NOMS_DES_REPERES[i], HORIZONTAL_ALIGNMENT_LEFT, -1,
				TAILLE_DES_NOMS, couleur)


func _trait(debut: Vector2, fin: Vector2, couleur: Color, ombre: Color) -> void:
	draw_line(debut, fin, ombre, EPAISSEUR + 2.0)
	draw_line(debut, fin, couleur, EPAISSEUR)

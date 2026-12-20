extends Control
class_name Icone
## Icone : une petite image dessinée par le calcul (pas de fichier) pour
## l'interface : une pièce d'or, une fiole de potion, une épée.

enum Sorte { PIECE, POTION, EPEE }

const TAILLE: float = 30.0

var sorte: Sorte = Sorte.PIECE


func _init(sorte_voulue: Sorte = Sorte.PIECE, taille: float = TAILLE) -> void:
	sorte = sorte_voulue
	custom_minimum_size = Vector2(taille, taille)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c: Vector2 = size / 2.0
	var r: float = minf(size.x, size.y) * 0.42
	match sorte:
		Sorte.PIECE:
			draw_circle(c + Vector2(1.5, 1.5), r, Color(0, 0, 0, 0.5))
			draw_circle(c, r, Color(0.72, 0.5, 0.12))
			draw_circle(c, r * 0.8, Color(1.0, 0.8, 0.3))
			draw_arc(c, r * 0.8, 0.0, TAU, 24, Color(0.75, 0.55, 0.15), 1.5)
			draw_rect(Rect2(c - Vector2(r * 0.12, r * 0.45), Vector2(r * 0.24, r * 0.9)), Color(0.8, 0.58, 0.18))
			draw_circle(c - Vector2(r * 0.3, r * 0.3), r * 0.15, Color(1, 1, 0.85, 0.8))
		Sorte.POTION:
			var bas: Vector2 = c + Vector2(0, r * 0.35)
			draw_circle(bas + Vector2(1.5, 1.5), r * 0.72, Color(0, 0, 0, 0.5))
			draw_circle(bas, r * 0.72, Color(0.25, 0.1, 0.1))
			draw_circle(bas, r * 0.62, Color(0.85, 0.16, 0.2))
			draw_rect(Rect2(c + Vector2(-r * 0.22, -r * 0.95), Vector2(r * 0.44, r * 0.75)), Color(0.75, 0.8, 0.85, 0.85))
			draw_rect(Rect2(c + Vector2(-r * 0.3, -r * 1.12), Vector2(r * 0.6, r * 0.22)), Color(0.45, 0.3, 0.18))
			draw_circle(bas - Vector2(r * 0.25, r * 0.2), r * 0.14, Color(1, 0.8, 0.8, 0.8))
		Sorte.EPEE:
			var debut: Vector2 = c + Vector2(-r, r)
			var fin: Vector2 = c + Vector2(r * 0.9, -r * 0.9)
			draw_line(debut, fin, Color(0.85, 0.87, 0.9), 4.0)
			draw_line(c + Vector2(-r * 0.75, r * 0.15), c + Vector2(-r * 0.15, r * 0.75), StyleJeu.LAITON, 4.0)
			draw_line(debut, c + Vector2(-r * 0.6, r * 0.6), Color(0.35, 0.22, 0.12), 5.0)

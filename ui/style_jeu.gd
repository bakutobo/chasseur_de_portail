extends RefCounted
class_name StyleJeu
## StyleJeu : les couleurs et les formes communes à toute l'interface.
##
## Tout ce qui est affiché à l'écran (barres, cases, textes) prend ses couleurs
## ici : pour changer l'allure de l'interface, on change ce fichier, et tout suit.
## La police d'écriture, elle, est `ui/police_jeu.tres` (réglée dans les
## paramètres du projet : Interface > Thème > Police personnalisée).
##
## Les couleurs suivent celles du jeu : fer sombre, laiton, rouge foncé.
## Le bleu est gardé pour les portails et les pouvoirs.

const FOND: Color = Color(0.05, 0.045, 0.04, 0.78)
const LAITON: Color = Color(0.66, 0.53, 0.29)
const LAITON_CLAIR: Color = Color(0.90, 0.80, 0.58)
const SANG: Color = Color(0.60, 0.07, 0.08)
const SANG_VIF: Color = Color(0.90, 0.15, 0.12)
const TRACE: Color = Color(0.92, 0.80, 0.62, 0.75)   # la vie qui vient d'être perdue
const TEXTE: Color = Color(0.93, 0.90, 0.84)
const TEXTE_DISCRET: Color = Color(0.86, 0.83, 0.77)
const TEXTE_GRISE: Color = Color(0.55, 0.53, 0.5)   # ce qu'on ne peut pas choisir
const CONTOUR: Color = Color(0.02, 0.02, 0.02, 0.9)


## Une boîte pleine, avec un bord (ou sans, si `bord` vaut 0).
static func boite(couleur: Color, bord: int = 0, couleur_bord: Color = LAITON,
		arrondi: int = 2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = couleur
	style.set_border_width_all(bord)
	style.border_color = couleur_bord
	style.set_corner_radius_all(arrondi)
	return style


## Habille une barre : un fond sombre bordé de laiton, et un remplissage.
## Rend le style du remplissage, pour pouvoir changer sa couleur plus tard.
static func habiller_barre(barre: ProgressBar, remplissage: Color, bord: int = 2) -> StyleBoxFlat:
	var plein: StyleBoxFlat = boite(remplissage, 0, LAITON, 1)
	barre.add_theme_stylebox_override("background", boite(FOND, bord))
	barre.add_theme_stylebox_override("fill", plein)
	if bord > 0:
		# Le remplissage reste à l'intérieur du bord.
		plein.set_expand_margin_all(-float(bord))
	return plein


## Habille un texte : couleur, taille, et un fin contour sombre pour rester lisible.
static func habiller_texte(texte: Label, taille: int, couleur: Color = TEXTE) -> void:
	texte.add_theme_font_size_override("font_size", taille)
	texte.add_theme_color_override("font_color", couleur)
	texte.add_theme_color_override("font_outline_color", CONTOUR)
	texte.add_theme_constant_override("outline_size", maxi(3, taille / 7))


## Habille un bouton : fond brun, bord de laiton, plus clair quand il est choisi.
static func habiller_bouton(bouton: Button, taille: int) -> void:
	bouton.add_theme_font_size_override("font_size", taille)
	var allures: Dictionary = {
		"normal": boite(Color(0.16, 0.13, 0.1), 2, LAITON, 2),
		"hover": boite(Color(0.26, 0.2, 0.12), 2, LAITON_CLAIR, 2),
		"focus": boite(Color(0.26, 0.2, 0.12), 3, LAITON_CLAIR, 2),
		"pressed": boite(Color(0.36, 0.27, 0.14), 2, LAITON_CLAIR, 2),
		"disabled": boite(Color(0.1, 0.09, 0.08), 1, Color(0.3, 0.27, 0.22), 2),
	}
	for nom: String in allures:
		var allure: StyleBoxFlat = allures[nom]
		allure.content_margin_left = 16   # le texte ne touche pas le bord
		allure.content_margin_right = 16
		allure.content_margin_top = 7
		allure.content_margin_bottom = 7
		bouton.add_theme_stylebox_override(nom, allure)
	bouton.add_theme_color_override("font_color", TEXTE)
	bouton.add_theme_color_override("font_disabled_color", TEXTE_GRISE)


## Le grand cadre d'une fenêtre (la boutique, le choix de la ville).
static func cadre_de_fenetre() -> StyleBoxFlat:
	var style: StyleBoxFlat = boite(Color(0.05, 0.045, 0.04, 0.96), 3, LAITON, 4)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	return style

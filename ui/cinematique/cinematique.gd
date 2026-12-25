extends CanvasLayer
class_name Cinematique
## Cinematique : ce qui s'affiche par-dessus le jeu pendant une cinématique.
##
##   - deux BANDES NOIRES (en haut et en bas), comme au cinéma ;
##   - un SOUS-TITRE dans la bande du bas (ce que dit un personnage) ;
##   - le CARTON : un grand nom au milieu de l'écran, avec un titre dessous
##     et deux filets de laiton (dans le style de l'interface, `StyleJeu`) ;
##   - un petit rappel « [Espace] Passer » quand on peut passer la scène ;
##   - un VOILE de couleur pour les éclairs et les fondus.
##
##     var cine: Cinematique = Cinematique.new()
##     add_child(cine)
##     cine.montrer_les_bandes()
##     cine.sous_titre("Bienvenue chez moi.", 2.5)
##     cine.carton("Le Chevalier du Néant", "Seigneur du château", 2.0)
##     cine.cacher_les_bandes()     # puis elle se supprime toute seule
##
## Les bandes et l'éclair durent de vraies secondes, même quand le jeu est au ralenti.

## La hauteur des bandes, en part de l'écran.
const PART_DES_BANDES: float = 0.12
const DUREE_DES_BANDES: float = 0.6
const TAILLE_SOUS_TITRE: int = 34
const TAILLE_NOM: int = 96
const TAILLE_TITRE: int = 34
const COULEUR_SOUS_TITRE: Color = Color(0.94, 0.88, 1.0)

var _haut: ColorRect = null
var _bas: ColorRect = null
var _sous_titre: Label = null
var _carton: VBoxContainer = null
var _nom: Label = null
var _titre: Label = null
var _rappel: Label = null
var _voile: ColorRect = null


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_voile = _rectangle(Color(1, 1, 1, 0))
	_voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_haut = _rectangle(Color.BLACK)
	_haut.anchor_right = 1.0
	_haut.anchor_bottom = 0.0
	_bas = _rectangle(Color.BLACK)
	_bas.anchor_top = 1.0
	_bas.anchor_right = 1.0
	_bas.anchor_bottom = 1.0
	_sous_titre = Label.new()
	_sous_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sous_titre.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_sous_titre.anchor_top = 1.0 - PART_DES_BANDES
	_sous_titre.anchor_right = 1.0
	_sous_titre.anchor_bottom = 1.0
	StyleJeu.habiller_texte(_sous_titre, TAILLE_SOUS_TITRE, COULEUR_SOUS_TITRE)
	_sous_titre.modulate.a = 0.0
	add_child(_sous_titre)
	_fabriquer_le_carton()
	_rappel = Label.new()
	_rappel.text = "[Espace] Passer"
	_rappel.anchor_left = 1.0
	_rappel.anchor_right = 1.0
	_rappel.offset_left = -260.0
	_rappel.offset_top = 18.0
	StyleJeu.habiller_texte(_rappel, 22, StyleJeu.TEXTE_DISCRET)
	_rappel.visible = false
	add_child(_rappel)


## Les bandes noires entrent.
func montrer_les_bandes(duree: float = DUREE_DES_BANDES) -> void:
	var hauteur: float = get_viewport().get_visible_rect().size.y * PART_DES_BANDES
	var anime: Tween = create_tween().set_ignore_time_scale(true).set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	anime.tween_property(_haut, "offset_bottom", hauteur, duree)
	anime.tween_property(_bas, "offset_top", -hauteur, duree)


## Les bandes noires sortent, puis la cinématique disparaît.
func cacher_les_bandes(duree: float = DUREE_DES_BANDES) -> void:
	_rappel.visible = false
	var anime: Tween = create_tween().set_ignore_time_scale(true).set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	anime.tween_property(_haut, "offset_bottom", 0.0, duree)
	anime.tween_property(_bas, "offset_top", 0.0, duree)
	anime.tween_property(_sous_titre, "modulate:a", 0.0, duree * 0.5)
	anime.tween_property(_carton, "modulate:a", 0.0, duree)
	anime.chain().tween_callback(queue_free)


## Écrit un sous-titre dans la bande du bas pendant `duree` secondes.
func sous_titre(texte: String, duree: float) -> void:
	_sous_titre.text = texte
	var anime: Tween = create_tween()
	anime.tween_property(_sous_titre, "modulate:a", 1.0, 0.25)
	anime.tween_interval(maxf(0.1, duree - 0.5))
	anime.tween_property(_sous_titre, "modulate:a", 0.0, 0.25)


## Le grand nom au milieu de l'écran : il apparaît en grandissant un peu,
## reste `duree` secondes, puis s'efface.
func carton(nom: String, titre: String, duree: float) -> void:
	_nom.text = nom.to_upper()
	_titre.text = titre
	_carton.modulate.a = 0.0
	_carton.scale = Vector2.ONE * 1.12
	_carton.pivot_offset = _carton.size / 2.0
	var anime: Tween = create_tween()
	anime.set_parallel()
	anime.tween_property(_carton, "modulate:a", 1.0, 0.35)
	anime.tween_property(_carton, "scale", Vector2.ONE, duree).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	anime.chain().tween_property(_carton, "modulate:a", 0.0, 0.5)


## Un éclair de couleur sur tout l'écran.
func eclair(couleur: Color, duree: float = 0.35) -> void:
	_voile.color = couleur
	var anime: Tween = create_tween().set_ignore_time_scale(true)
	anime.tween_property(_voile, "color:a", 0.0, duree).set_ease(Tween.EASE_OUT)


## Affiche ou cache « [Espace] Passer ».
func montrer_le_rappel(visible_ou_non: bool) -> void:
	_rappel.visible = visible_ou_non


func _rectangle(couleur: Color) -> ColorRect:
	var rectangle := ColorRect.new()
	rectangle.color = couleur
	rectangle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rectangle)
	return rectangle


func _fabriquer_le_carton() -> void:
	_carton = VBoxContainer.new()
	_carton.set_anchors_preset(Control.PRESET_CENTER)
	_carton.anchor_left = 0.0
	_carton.anchor_right = 1.0
	_carton.anchor_top = 0.38
	_carton.anchor_bottom = 0.62
	_carton.alignment = BoxContainer.ALIGNMENT_CENTER
	_carton.add_theme_constant_override("separation", 10)
	_carton.modulate.a = 0.0
	_carton.add_child(_filet())
	_nom = Label.new()
	_nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	StyleJeu.habiller_texte(_nom, TAILLE_NOM, StyleJeu.LAITON_CLAIR)
	_nom.add_theme_constant_override("outline_size", 18)
	_carton.add_child(_nom)
	_titre = Label.new()
	_titre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	StyleJeu.habiller_texte(_titre, TAILLE_TITRE, StyleJeu.TEXTE_DISCRET)
	_carton.add_child(_titre)
	_carton.add_child(_filet())
	add_child(_carton)


func _filet() -> CenterContainer:
	var centre := CenterContainer.new()
	var ligne := ColorRect.new()
	ligne.color = StyleJeu.LAITON
	ligne.custom_minimum_size = Vector2(620, 3)
	centre.add_child(ligne)
	return centre

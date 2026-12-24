extends CanvasLayer
class_name ChoixDeVille
## ChoixDeVille : la fenêtre qui s'ouvre à la porte d'une ville (`PorteDeVille`).
##
## Elle met le jeu en pause et montre une ligne par ville : son nom, ce qu'on y
## trouve et un bouton. La ville où l'on est déjà est marquée « Tu es ici ».
## Choisir une ville ferme la fenêtre et lance le voyage (`VoileDeVoyage`).
##
## AJOUTER UNE VILLE : une ligne dans `Sauvegarde.VILLES` (son fichier) et une
## ligne dans `FICHES`, ci-dessous, avec la même clé.
##
## On choisit à la souris, ou au clavier et à la manette (flèches, Entrée ou A).
## Échap, G ou B ferment la fenêtre.

## Annoncé quand la fenêtre se ferme, qu'on parte ou non.
signal fermee

const LARGEUR: float = 720.0
const TAILLE_TITRE: int = 40
const TAILLE_NOM: int = 28
const TAILLE_TEXTE: int = 19
const TAILLE_BOUTON: int = 22
## Sous l'écran de voyage (100), comme la boutique.
const CALQUE: int = 40

## Le nom et la description de chaque ville (les clés de `Sauvegarde.VILLES`).
const FICHES: Dictionary = {
	"VilleAccueil": ["Le bourg", "Le village de départ. Son portail mène au château abandonné."],
	"Brumefer": ["Brumefer", "La ville des mineurs, dans la neige. Tout en haut, l'entrée de la mine."],
	"Vertombre": ["Vertombre", "La ville des bûcherons, au pied du Grand Chêne. Tout au fond, la Roncière."],
}

var _souris_avant: Input.MouseMode = Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	layer = CALQUE
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	_souris_avant = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_fabriquer()


func _unhandled_input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed(&"ui_cancel") or evenement.is_action_pressed(&"interagir") \
			or (evenement is InputEventJoypadButton and evenement.pressed
				and (evenement as InputEventJoypadButton).button_index == JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		fermer()


## Ferme la fenêtre et rend la main au jeu.
func fermer() -> void:
	get_tree().paused = false
	Input.mouse_mode = _souris_avant
	fermee.emit()
	queue_free()


## Part pour cette ville (une clé de `FICHES`).
func partir(ville: String) -> void:
	fermer()
	var voile := VoileDeVoyage.new()
	get_tree().root.add_child(voile)
	voile.voyager(Sauvegarde.VILLES[ville], FICHES[ville][0])


# --- La fabrication de la fenêtre --------------------------------------------

func _fabriquer() -> void:
	var voile := ColorRect.new()
	voile.color = Color(0, 0, 0, 0.55)
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(voile)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var cadre := PanelContainer.new()
	cadre.custom_minimum_size = Vector2(LARGEUR, 0)
	cadre.add_theme_stylebox_override("panel", StyleJeu.cadre_de_fenetre())
	centre.add_child(cadre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 14)
	cadre.add_child(colonne)
	colonne.add_child(_texte("OÙ VEUX-TU ALLER ?", TAILLE_TITRE, StyleJeu.LAITON_CLAIR))
	var filet := ColorRect.new()
	filet.color = StyleJeu.LAITON
	filet.custom_minimum_size = Vector2(0, 2)
	colonne.add_child(filet)
	var ici: String = String(Partie.zone_actuelle.name) if Partie.zone_actuelle != null else ""
	var premier: Button = null
	for ville: String in FICHES:
		var bouton: Button = _ajouter_une_ville(colonne, ville, ville == ici)
		if premier == null and ville != ici:
			premier = bouton
	var rester := _bouton("Rester ici  [Échap]")
	rester.size_flags_horizontal = Control.SIZE_SHRINK_END
	rester.pressed.connect(fermer)
	colonne.add_child(rester)
	(premier if premier != null else rester).grab_focus.call_deferred()


func _ajouter_une_ville(colonne: VBoxContainer, ville: String, est_ici: bool) -> Button:
	var fond := PanelContainer.new()
	var style: StyleBoxFlat = StyleJeu.boite(Color(0.09, 0.08, 0.07, 0.9), 1, Color(0.35, 0.28, 0.17), 2)
	style.set_content_margin_all(12)
	fond.add_theme_stylebox_override("panel", style)
	colonne.add_child(fond)
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 14)
	fond.add_child(ligne)
	var milieu := VBoxContainer.new()
	milieu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(milieu)
	milieu.add_child(_texte(FICHES[ville][0], TAILLE_NOM, StyleJeu.TEXTE_GRISE if est_ici else StyleJeu.TEXTE))
	var description := _texte(FICHES[ville][1], TAILLE_TEXTE, StyleJeu.TEXTE_DISCRET)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	milieu.add_child(description)
	var bouton := _bouton("Tu es ici" if est_ici else "Partir")
	bouton.name = ville
	bouton.custom_minimum_size = Vector2(130, 50)
	bouton.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bouton.disabled = est_ici
	if est_ici:
		bouton.focus_mode = Control.FOCUS_NONE
	else:
		bouton.pressed.connect(partir.bind(ville))
	ligne.add_child(bouton)
	return bouton


func _bouton(texte: String) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	StyleJeu.habiller_bouton(bouton, TAILLE_BOUTON)
	return bouton


func _texte(texte: String, taille: int, couleur: Color) -> Label:
	var etiquette := Label.new()
	etiquette.text = texte
	StyleJeu.habiller_texte(etiquette, taille, couleur)
	return etiquette

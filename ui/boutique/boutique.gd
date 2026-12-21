extends CanvasLayer
class_name Boutique
## Boutique : la fenêtre de l'armurier.
##
## Elle met le jeu en pause et montre, dans le style de l'interface
## (`StyleJeu`) :
##   - l'or du héros, en haut à droite ;
##   - RENFORCER L'ÉPÉE : 5 paliers, +15 % de dégâts chacun, 200 × (palier + 1) or ;
##   - ARC LONG ET CARQUOIS : 120 or, une seule fois (touche 3) ;
##   - POTION DE SOIN : 35 or, rend 40 % des PV (touche C), 6 au plus ;
##   - les autres armes, grisées : elles reviendront avec leurs gestes.
## Les prix et les effets sont dans `Partie` (constantes en haut de partie.gd).
##
## On choisit à la souris, ou au clavier et à la manette (flèches, Entrée ou A).
## Échap, G ou B ferment la boutique.

## Annoncé quand la fenêtre se ferme.
signal fermee

const LARGEUR: float = 760.0
const TAILLE_TITRE: int = 40
const TAILLE_NOM: int = 26
const TAILLE_TEXTE: int = 19
const TAILLE_MESSAGE: int = 22
const COULEUR_GRISE: Color = Color(0.55, 0.53, 0.5)
const COULEUR_OR: Color = Color(1.0, 0.82, 0.32)
const AUTRES_ARMES: String = "Dague, lance"

var titre: String = "L'armurier"

var _or: Label = null
var _message: Label = null
var _bouton_epee: Button = null
var _texte_epee: Label = null
var _crans_epee: HBoxContainer = null
var _bouton_arc: Button = null
var _texte_arc: Label = null
var _bouton_potion: Button = null
var _texte_potion: Label = null
var _souris_avant: Input.MouseMode = Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true
	_souris_avant = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_fabriquer()
	_mettre_a_jour()
	_bouton_epee.grab_focus.call_deferred()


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


func _acheter_palier() -> void:
	var prix: int = Partie.prix_du_prochain_palier()
	if prix == 0:
		return
	if Partie.renforcer_l_epee():
		Sons.jouer("forge_epee")
		_dire("Ton épée est plus tranchante : +%d %% de dégâts." % roundi((Partie.bonus_de_l_epee() - 1.0) * 100.0),
				COULEUR_OR)
	else:
		Sons.jouer("refus")
		_dire("Il te manque %d pièces d'or." % (prix - Partie.or_), StyleJeu.SANG_VIF)
	_mettre_a_jour()


func _acheter_arc() -> void:
	if Partie.possede_l_arc:
		return
	if Partie.acheter_l_arc():
		Sons.jouer("achat")
		_dire("L'arc est à toi. Prends-le avec la touche 3.", COULEUR_OR)
		_bouton_epee.grab_focus()
	else:
		Sons.jouer("refus")
		_dire("Il te manque %d pièces d'or." % (Partie.PRIX_ARC - Partie.or_), StyleJeu.SANG_VIF)
	_mettre_a_jour()


func _acheter_potion() -> void:
	if Partie.potions >= Partie.POTIONS_MAX:
		Sons.jouer("refus")
		_dire("Ta sacoche est pleine : %d potions au plus." % Partie.POTIONS_MAX, StyleJeu.SANG_VIF)
	elif Partie.acheter_une_potion():
		Sons.jouer("achat")
		_dire("Une potion de plus. Touche C pour la boire.", COULEUR_OR)
	else:
		Sons.jouer("refus")
		_dire("Il te manque %d pièces d'or." % (Partie.PRIX_POTION - Partie.or_), StyleJeu.SANG_VIF)
	_mettre_a_jour()


func _mettre_a_jour() -> void:
	_or.text = str(Partie.or_)
	var palier: int = Partie.palier_epee
	var prix: int = Partie.prix_du_prochain_palier()
	_texte_epee.text = "Palier %d / %d  ·  +%d %% de dégâts. Le palier suivant ajoute +%d %%." % [
			palier, Partie.PALIERS_EPEE_MAX, roundi(Partie.BONUS_PAR_PALIER * 100.0 * palier),
			roundi(Partie.BONUS_PAR_PALIER * 100.0)]
	if prix == 0:
		_texte_epee.text = "Forgée au maximum : +%d %% de dégâts." % roundi(Partie.BONUS_PAR_PALIER * 100.0 * palier)
	_bouton_epee.text = "MAX" if prix == 0 else "%d or" % prix
	_bouton_epee.disabled = prix == 0
	_habiller_prix(_bouton_epee, prix > 0 and Partie.or_ >= prix)
	for i: int in _crans_epee.get_child_count():
		(_crans_epee.get_child(i) as ColorRect).color = StyleJeu.LAITON_CLAIR if i < palier else Color(0.2, 0.18, 0.16)
	_texte_arc.text = "Maintiens le clic gauche pour bander l'arc, relâche pour tirer. %d flèches, remplies gratuitement en ville." \
			% Partie.FLECHES_MAX
	if Partie.possede_l_arc:
		_texte_arc.text = "Touche 3 pour le prendre en main. Le carquois se remplit tout seul en ville."
	_bouton_arc.text = "Acheté" if Partie.possede_l_arc else "%d or" % Partie.PRIX_ARC
	_bouton_arc.disabled = Partie.possede_l_arc
	_habiller_prix(_bouton_arc, not Partie.possede_l_arc and Partie.or_ >= Partie.PRIX_ARC)
	_texte_potion.text = "Rend 40 %% de ta vie. Touche C (ou bas de la croix). Tu en portes %d / %d." % [
			Partie.potions, Partie.POTIONS_MAX]
	var pleine: bool = Partie.potions >= Partie.POTIONS_MAX
	_bouton_potion.text = "Pleine" if pleine else "%d or" % Partie.PRIX_POTION
	_habiller_prix(_bouton_potion, not pleine and Partie.or_ >= Partie.PRIX_POTION)


func _dire(texte: String, couleur: Color) -> void:
	_message.text = texte
	_message.add_theme_color_override("font_color", couleur)
	_message.modulate.a = 1.0
	var anime: Tween = create_tween()
	anime.tween_property(_message, "modulate:a", 0.0, 0.6).set_delay(2.5)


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
	cadre.add_theme_stylebox_override("panel", _style_cadre())
	centre.add_child(cadre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 14)
	cadre.add_child(colonne)

	# L'en-tête : le titre à gauche, l'or à droite.
	var tete := HBoxContainer.new()
	colonne.add_child(tete)
	var nom := _texte(titre.to_upper(), TAILLE_TITRE, StyleJeu.LAITON_CLAIR)
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tete.add_child(nom)
	tete.add_child(Icone.new(Icone.Sorte.PIECE, 34.0))
	_or = _texte("", TAILLE_TITRE - 8, COULEUR_OR)
	tete.add_child(_or)
	colonne.add_child(_filet())
	colonne.add_child(_texte("« Une bonne lame et de quoi te soigner : c'est tout ce qu'il faut là-bas. »",
			TAILLE_TEXTE, StyleJeu.TEXTE_DISCRET))

	# L'épée.
	var ligne_epee: Array = _ligne(Icone.Sorte.EPEE, "Renforcer l'épée", _acheter_palier)
	colonne.add_child(ligne_epee[0])
	_texte_epee = ligne_epee[1]
	_bouton_epee = ligne_epee[2]
	_crans_epee = HBoxContainer.new()
	_crans_epee.add_theme_constant_override("separation", 6)
	for i: int in Partie.PALIERS_EPEE_MAX:
		var cran := ColorRect.new()
		cran.custom_minimum_size = Vector2(34, 8)
		_crans_epee.add_child(cran)
	(ligne_epee[3] as VBoxContainer).add_child(_crans_epee)

	# L'arc.
	var ligne_arc: Array = _ligne(Icone.Sorte.ARC, "Arc long et carquois", _acheter_arc)
	colonne.add_child(ligne_arc[0])
	_texte_arc = ligne_arc[1]
	_bouton_arc = ligne_arc[2]

	# Les potions.
	var ligne_potion: Array = _ligne(Icone.Sorte.POTION, "Potion de soin", _acheter_potion)
	colonne.add_child(ligne_potion[0])
	_texte_potion = ligne_potion[1]
	_bouton_potion = ligne_potion[2]

	# Les autres armes, pas encore en vente.
	var bientot: Array = _ligne(Icone.Sorte.EPEE, AUTRES_ARMES, Callable())
	(bientot[0] as Control).modulate = Color(1, 1, 1, 0.45)
	(bientot[1] as Label).text = "Bientôt : l'armurier attend que tu saches t'en servir."
	(bientot[2] as Button).text = "Bientôt"
	(bientot[2] as Button).disabled = true
	(bientot[2] as Button).focus_mode = Control.FOCUS_NONE
	colonne.add_child(bientot[0])

	colonne.add_child(_filet())
	var pied := HBoxContainer.new()
	pied.add_theme_constant_override("separation", 12)
	colonne.add_child(pied)
	_message = _texte("", TAILLE_MESSAGE, COULEUR_OR)
	_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pied.add_child(_message)
	var fermer_bouton := _bouton("Fermer  [Échap]")
	fermer_bouton.pressed.connect(fermer)
	pied.add_child(fermer_bouton)


# Une ligne de la boutique : icône, nom, texte, bouton de prix.
# Rend [la ligne, son texte, son bouton, la colonne du milieu].
func _ligne(sorte: Icone.Sorte, nom: String, action: Callable) -> Array:
	var fond := PanelContainer.new()
	fond.add_theme_stylebox_override("panel", StyleJeu.boite(Color(0.09, 0.08, 0.07, 0.9), 1, Color(0.35, 0.28, 0.17), 2))
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 14)
	fond.add_child(ligne)
	var icone := Icone.new(sorte, 44.0)
	ligne.add_child(icone)
	var milieu := VBoxContainer.new()
	milieu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ligne.add_child(milieu)
	milieu.add_child(_texte(nom, TAILLE_NOM, StyleJeu.TEXTE))
	var texte := _texte("", TAILLE_TEXTE, StyleJeu.TEXTE_DISCRET)
	texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	milieu.add_child(texte)
	var bouton := _bouton("")
	bouton.custom_minimum_size = Vector2(120, 48)
	bouton.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if action.is_valid():
		bouton.pressed.connect(action)
	ligne.add_child(bouton)
	return [fond, texte, bouton, milieu]


func _bouton(texte: String) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.add_theme_font_size_override("font_size", 22)
	bouton.add_theme_stylebox_override("normal", StyleJeu.boite(Color(0.16, 0.13, 0.1), 2, StyleJeu.LAITON, 2))
	bouton.add_theme_stylebox_override("hover", StyleJeu.boite(Color(0.26, 0.2, 0.12), 2, StyleJeu.LAITON_CLAIR, 2))
	bouton.add_theme_stylebox_override("focus", StyleJeu.boite(Color(0.26, 0.2, 0.12), 3, StyleJeu.LAITON_CLAIR, 2))
	bouton.add_theme_stylebox_override("pressed", StyleJeu.boite(Color(0.36, 0.27, 0.14), 2, StyleJeu.LAITON_CLAIR, 2))
	bouton.add_theme_stylebox_override("disabled", StyleJeu.boite(Color(0.1, 0.09, 0.08), 1, Color(0.3, 0.27, 0.22), 2))
	bouton.add_theme_color_override("font_color", StyleJeu.TEXTE)
	bouton.add_theme_color_override("font_disabled_color", COULEUR_GRISE)
	return bouton


# Le prix est doré si on peut payer, grisé sinon (on peut quand même cliquer :
# l'armurier dit ce qu'il manque).
func _habiller_prix(bouton: Button, peut_payer: bool) -> void:
	bouton.add_theme_color_override("font_color", COULEUR_OR if peut_payer else COULEUR_GRISE)
	bouton.add_theme_color_override("font_hover_color", COULEUR_OR if peut_payer else COULEUR_GRISE)
	bouton.add_theme_color_override("font_focus_color", COULEUR_OR if peut_payer else COULEUR_GRISE)


func _texte(texte: String, taille: int, couleur: Color) -> Label:
	var etiquette := Label.new()
	etiquette.text = texte
	StyleJeu.habiller_texte(etiquette, taille, couleur)
	return etiquette


func _filet() -> ColorRect:
	var ligne := ColorRect.new()
	ligne.color = StyleJeu.LAITON
	ligne.custom_minimum_size = Vector2(0, 2)
	return ligne


func _style_cadre() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleJeu.boite(Color(0.05, 0.045, 0.04, 0.96), 3, StyleJeu.LAITON, 4)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	return style

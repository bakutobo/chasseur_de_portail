extends Control
class_name Titre
## Titre : l'écran qui s'ouvre au lancement du jeu.
##
##   - CONTINUER : seulement s'il y a une partie sauvegardée, avec son niveau et
##     son or en dessous ;
##   - NOUVELLE PARTIE : demande confirmation si une partie existe déjà ;
##   - QUITTER.
##
## Il prépare la partie avec l'autoload `Sauvegarde`, puis laisse la place à
## `principal.tscn`. C'est en passant par ici, et seulement ici, que la
## sauvegarde se met en marche.
##
## On choisit à la souris, au clavier ou à la manette (flèches, Entrée ou A ;
## Échap ou B pour revenir en arrière). Derrière, un portail ouvert dans le
## noir : c'est celui du jeu, sur les pavés de la ville.

const JEU: String = "res://scenes/principal/principal.tscn"
const NOM_DU_JEU: String = "CHASSEUR\nDE PORTAILS"
const MARGE_GAUCHE: float = 150.0
const LARGEUR: float = 460.0
const HAUTEUR_D_UN_BOUTON: float = 60.0
const TAILLE_TITRE: int = 84
const TAILLE_BOUTON: int = 28
const TAILLE_TEXTE: int = 21
const COULEUR_DU_PORTAIL: Color = Color("5fc8ff")
const TEXTURES_DU_SOL: String = "res://assets/textures/ville/pave_"

var _bouton_continuer: Button = null
var _bouton_nouvelle: Button = null
var _bouton_quitter: Button = null
var _confirmation: Control = null
var _bouton_annuler: Button = null
var _bouton_commencer: Button = null
var _attente: Label = null
var _sauvegarde: Dictionary = {}
var _est_parti: bool = false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_sauvegarde = Sauvegarde.lire()
	_poser_le_portail()
	_fabriquer_le_menu()
	_fabriquer_la_confirmation()
	_boutons_du_menu()[0].grab_focus.call_deferred()


func _unhandled_input(evenement: InputEvent) -> void:
	if _confirmation.visible and (evenement.is_action_pressed(&"ui_cancel")
			or (evenement is InputEventJoypadButton and evenement.pressed
				and (evenement as InputEventJoypadButton).button_index == JOY_BUTTON_B)):
		get_viewport().set_input_as_handled()
		_fermer_la_confirmation()


# --- Les choix -------------------------------------------------------------------

func _continuer() -> void:
	if not _est_parti and Sauvegarde.continuer():
		_ouvrir_le_jeu()


func _demander_une_nouvelle_partie() -> void:
	if _sauvegarde.is_empty():
		_commencer()
		return
	_confirmation.visible = true
	for bouton: Button in _boutons_du_menu():
		bouton.focus_mode = Control.FOCUS_NONE
	_bouton_annuler.grab_focus()


func _fermer_la_confirmation() -> void:
	_confirmation.visible = false
	for bouton: Button in _boutons_du_menu():
		bouton.focus_mode = Control.FOCUS_ALL
	_bouton_nouvelle.grab_focus()


func _commencer() -> void:
	if _est_parti:
		return
	Sauvegarde.commencer_une_nouvelle_partie()
	_ouvrir_le_jeu()


func _ouvrir_le_jeu() -> void:
	_est_parti = true
	_confirmation.visible = false
	for bouton: Button in _boutons_du_menu():
		bouton.disabled = true
	_attente.visible = true
	# Deux images, pour que « Chargement » soit à l'écran avant que le jeu charge.
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(JEU)


# Du haut vers le bas.
func _boutons_du_menu() -> Array[Button]:
	var boutons: Array[Button] = [_bouton_nouvelle, _bouton_quitter]
	if _bouton_continuer != null:
		boutons.push_front(_bouton_continuer)
	return boutons


# --- Le menu ---------------------------------------------------------------------

func _fabriquer_le_menu() -> void:
	var colonne := VBoxContainer.new()
	colonne.custom_minimum_size.x = LARGEUR
	colonne.add_theme_constant_override("separation", 16)
	colonne.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	colonne.grow_vertical = Control.GROW_DIRECTION_BOTH
	colonne.offset_left = MARGE_GAUCHE
	add_child(colonne)
	var nom: Label = _texte(NOM_DU_JEU, TAILLE_TITRE, StyleJeu.LAITON_CLAIR)
	nom.add_theme_constant_override("line_spacing", -8)
	colonne.add_child(nom)
	var filet := ColorRect.new()
	filet.color = StyleJeu.LAITON
	filet.custom_minimum_size = Vector2(0, 2)
	colonne.add_child(filet)
	colonne.add_child(_espace(26.0))
	if not _sauvegarde.is_empty():
		_bouton_continuer = _bouton("Continuer", _continuer)
		colonne.add_child(_bouton_continuer)
		colonne.add_child(_texte(_resume(), TAILLE_TEXTE, StyleJeu.TEXTE_DISCRET))
		colonne.add_child(_espace(4.0))
	_bouton_nouvelle = _bouton("Nouvelle partie", _demander_une_nouvelle_partie)
	colonne.add_child(_bouton_nouvelle)
	_bouton_quitter = _bouton("Quitter", func() -> void: get_tree().quit())
	colonne.add_child(_bouton_quitter)
	_attente = _texte("Chargement...", TAILLE_TEXTE, StyleJeu.TEXTE_DISCRET)
	_attente.visible = false
	_attente.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_attente.offset_left = MARGE_GAUCHE
	_attente.offset_top = -90.0
	add_child(_attente)


# « Niveau 4  ·  320 pièces d'or »
func _resume() -> String:
	return "Niveau %d  ·  %d pièces d'or" % [_sauvegarde["partie"]["niveau"], _sauvegarde["partie"]["or_"]]


func _fabriquer_la_confirmation() -> void:
	_confirmation = Control.new()
	_confirmation.visible = false
	add_child(_confirmation)
	_confirmation.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var voile := ColorRect.new()
	voile.color = Color(0, 0, 0, 0.65)
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirmation.add_child(voile)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirmation.add_child(centre)
	var cadre := PanelContainer.new()
	var style: StyleBoxFlat = StyleJeu.boite(Color(0.05, 0.045, 0.04, 0.96), 3, StyleJeu.LAITON, 4)
	style.set_content_margin_all(30.0)
	cadre.add_theme_stylebox_override("panel", style)
	centre.add_child(cadre)
	var colonne := VBoxContainer.new()
	colonne.add_theme_constant_override("separation", 16)
	cadre.add_child(colonne)
	colonne.add_child(_texte("Commencer une nouvelle partie ?", 32, StyleJeu.LAITON_CLAIR))
	if not _sauvegarde.is_empty():
		colonne.add_child(_texte("Ta partie actuelle sera remplacée :\n" + _resume(), TAILLE_TEXTE, StyleJeu.TEXTE))
	colonne.add_child(_espace(6.0))
	var ligne := HBoxContainer.new()
	ligne.add_theme_constant_override("separation", 16)
	colonne.add_child(ligne)
	_bouton_annuler = _bouton("Annuler", _fermer_la_confirmation)
	_bouton_commencer = _bouton("Commencer", _commencer)
	for bouton: Button in [_bouton_annuler, _bouton_commencer]:
		bouton.alignment = HORIZONTAL_ALIGNMENT_CENTER
		bouton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ligne.add_child(bouton)


func _bouton(texte: String, action: Callable) -> Button:
	var bouton := Button.new()
	bouton.text = texte
	bouton.alignment = HORIZONTAL_ALIGNMENT_LEFT
	bouton.custom_minimum_size = Vector2(0, HAUTEUR_D_UN_BOUTON)
	bouton.add_theme_font_size_override("font_size", TAILLE_BOUTON)
	var sombre := Color(0.10, 0.085, 0.07, 0.9)
	var clair := Color(0.26, 0.2, 0.12)
	var styles: Dictionary = {
		"normal": StyleJeu.boite(sombre, 1, StyleJeu.LAITON),
		"hover": StyleJeu.boite(clair, 2, StyleJeu.LAITON_CLAIR),
		"focus": StyleJeu.boite(clair, 2, StyleJeu.LAITON_CLAIR),
		"pressed": StyleJeu.boite(Color(0.36, 0.27, 0.14), 2, StyleJeu.LAITON_CLAIR),
		"disabled": StyleJeu.boite(sombre, 1, Color(0.3, 0.27, 0.22)),
	}
	for nom: String in styles:
		var style: StyleBoxFlat = styles[nom]
		style.content_margin_left = 22.0
		style.content_margin_right = 22.0
		bouton.add_theme_stylebox_override(nom, style)
	bouton.add_theme_color_override("font_color", StyleJeu.TEXTE)
	bouton.pressed.connect(action)
	# La souris et le clavier montrent le même choix : un seul bouton allumé.
	bouton.mouse_entered.connect(func() -> void:
		if bouton.focus_mode != Control.FOCUS_NONE and not bouton.disabled:
			bouton.grab_focus())
	return bouton


func _texte(texte: String, taille: int, couleur: Color) -> Label:
	var etiquette := Label.new()
	etiquette.text = texte
	StyleJeu.habiller_texte(etiquette, taille, couleur)
	return etiquette


func _espace(hauteur: float) -> Control:
	var vide := Control.new()
	vide.custom_minimum_size.y = hauteur
	return vide


# --- Le décor ----------------------------------------------------------------------

# Un portail ouvert dans le noir, qui éclaire les pavés.
func _poser_le_portail() -> void:
	var decor := Node3D.new()
	add_child(decor)
	var ambiance := Environment.new()
	ambiance.background_mode = Environment.BG_COLOR
	ambiance.background_color = Color(0.008, 0.009, 0.012)
	ambiance.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambiance.ambient_light_color = Color(0.45, 0.55, 0.75)
	ambiance.ambient_light_energy = 0.06
	ambiance.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	ambiance.glow_enabled = true
	ambiance.glow_intensity = 0.4
	var monde := WorldEnvironment.new()
	monde.environment = ambiance
	decor.add_child(monde)
	var camera := Camera3D.new()
	camera.fov = 45.0
	decor.add_child(camera)
	camera.look_at_from_position(Vector3(-2.6, 1.5, 8.5), Vector3(-2.6, 1.9, 0.0))
	camera.make_current()
	var sol := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(60, 60)
	sol.mesh = plan
	sol.material_override = _matiere_du_sol()
	decor.add_child(sol)
	var portail: Portail = (load("res://scenes/effets/portail/portail.tscn") as PackedScene).instantiate()
	portail.couleur = COULEUR_DU_PORTAIL
	portail.force_lumiere = 2.6
	portail.portee_lumiere = 6.0
	decor.add_child(portail)


func _matiere_du_sol() -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.albedo_texture = load(TEXTURES_DU_SOL + "albedo.jpg")
	matiere.albedo_color = Color(0.55, 0.55, 0.58)
	matiere.normal_enabled = true
	matiere.normal_texture = load(TEXTURES_DU_SOL + "normal.jpg")
	matiere.roughness_texture = load(TEXTURES_DU_SOL + "rugosite.jpg")
	matiere.roughness = 0.7
	matiere.uv1_triplanar = true
	matiere.uv1_scale = Vector3.ONE / 2.5
	return matiere

extends Control
class_name AideCombat
## AideCombat : l'arme en main, le rappel des touches, et les mots du combat.
##
## Sous la barre de vie : l'arme en main.
## En bas à gauche : « F1 : les touches ». La touche F1 ouvre et ferme la liste.
## Au milieu : un mot qui apparaît un instant (« PARÉ », « ESQUIVE »).
##
## Ce script ne connaît ni le héros ni les ennemis. Il écoute seulement les
## annonces d'`Evenements` : c'est la 3e façon de se parler d'ARCHITECTURE.md
## (« deux morceaux éloignés passent par Evenements »).

const DUREE_MESSAGE: float = 0.9
const COULEUR_CONTRE: Color = StyleJeu.LAITON_CLAIR
const COULEUR_ESQUIVE: Color = StyleJeu.TEXTE
const COULEUR_CRITIQUE: Color = StyleJeu.LAITON_CLAIR
const COULEUR_MORT: Color = StyleJeu.SANG_VIF
const COULEUR_RENAISSANCE: Color = StyleJeu.TEXTE
## Le message de chute dure autant que la chute du héros.
const DUREE_MESSAGE_MORT: float = 2.4

var _animation: Tween = null
var _arc_en_main: bool = false

@onready var _arme: Label = $Arme
@onready var _message: Label = $Message
@onready var _rappel: Label = $Rappel
@onready var _touches: PanelContainer = $Touches


func _ready() -> void:
	StyleJeu.habiller_texte(_arme, 24, StyleJeu.LAITON_CLAIR)
	StyleJeu.habiller_texte(_rappel, 20, StyleJeu.TEXTE_DISCRET)
	StyleJeu.habiller_texte($Touches/Colonnes/Noms, 24, StyleJeu.LAITON_CLAIR)
	StyleJeu.habiller_texte($Touches/Colonnes/Actions, 24)
	StyleJeu.habiller_texte(_message, 54)
	var cadre: StyleBoxFlat = StyleJeu.boite(StyleJeu.FOND, 2)
	cadre.set_content_margin_all(20.0)
	_touches.add_theme_stylebox_override("panel", cadre)
	_message.modulate.a = 0.0
	Evenements.arme_changee.connect(_on_arme_changee)
	Evenements.fleches_changees.connect(_on_fleches_changees)
	Evenements.coup_porte.connect(_on_coup_porte)
	Evenements.contre_reussi.connect(_on_contre_reussi)
	Evenements.esquive_parfaite.connect(_on_esquive_parfaite)
	Evenements.tir_parfait.connect(_on_tir_parfait)
	Evenements.heros_mort.connect(_on_heros_mort)
	Evenements.heros_renait.connect(_on_heros_renait)


# F1 ouvre et ferme la liste des touches.
func _unhandled_key_input(evenement: InputEvent) -> void:
	var touche: InputEventKey = evenement as InputEventKey
	if touche != null and touche.pressed and not touche.echo and touche.keycode == KEY_F1:
		_touches.visible = not _touches.visible


func _on_arme_changee(arme: Arme) -> void:
	_arc_en_main = arme.est_a_distance
	_arme.text = arme.nom
	if _arc_en_main:
		_on_fleches_changees(Partie.fleches, Partie.FLECHES_MAX)


# L'arc en main : on montre aussi combien il reste de flèches.
func _on_fleches_changees(nombre: int, maximum: int) -> void:
	if _arc_en_main:
		_arme.text = "Arc  ·  %d / %d flèches" % [nombre, maximum]


func _on_coup_porte(coup: Coup, _cible: Node3D) -> void:
	if coup.est_critique:
		_afficher_message("COUP CRITIQUE", COULEUR_CRITIQUE)


func _on_contre_reussi(_attaquant: Node3D) -> void:
	_afficher_message("PARÉ", COULEUR_CONTRE)


func _on_esquive_parfaite() -> void:
	_afficher_message("ESQUIVE PARFAITE", COULEUR_ESQUIVE)


func _on_tir_parfait() -> void:
	_afficher_message("TIR PARFAIT", StyleJeu.LAITON_CLAIR)


func _on_heros_mort() -> void:
	_afficher_message("VOUS ÊTES TOMBÉ", COULEUR_MORT, DUREE_MESSAGE_MORT)


func _on_heros_renait() -> void:
	_afficher_message("DEBOUT", COULEUR_RENAISSANCE)


# Le mot apparaît d'un coup, puis s'efface doucement.
func _afficher_message(texte: String, couleur: Color, duree: float = DUREE_MESSAGE) -> void:
	_message.text = texte
	_message.modulate = couleur
	if _animation != null:
		_animation.kill()
	_animation = create_tween()
	_animation.tween_property(_message, "modulate:a", 0.0, duree)

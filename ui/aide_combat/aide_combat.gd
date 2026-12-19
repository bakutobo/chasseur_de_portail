extends Control
class_name AideCombat
## AideCombat : le petit affichage provisoire pour tester le combat.
##
## En bas à gauche : l'arme en main et le rappel des touches.
## Au milieu : un mot qui apparaît un instant (« CONTRE ! »).
##
## Ce script ne connaît ni le héros ni les ennemis. Il écoute seulement les
## annonces d'`Evenements` : c'est la 3e façon de se parler d'ARCHITECTURE.md
## (« deux morceaux éloignés passent par Evenements »).

const DUREE_MESSAGE: float = 0.9
const COULEUR_CONTRE: Color = Color("66ffff")
const COULEUR_ESQUIVE: Color = Color("99ddff")
const COULEUR_BLESSE: Color = Color("ff5544")
const COULEUR_CRITIQUE: Color = Color("ffdd33")
const COULEUR_MORT: Color = Color("ff3322")
const COULEUR_RENAISSANCE: Color = Color("66ff88")
## Le message de chute dure autant que la chute du héros.
const DUREE_MESSAGE_MORT: float = 2.4

var _animation: Tween = null

@onready var _arme: Label = $Arme
@onready var _message: Label = $Message


func _ready() -> void:
	_message.modulate.a = 0.0
	Evenements.arme_changee.connect(_on_arme_changee)
	Evenements.coup_porte.connect(_on_coup_porte)
	Evenements.contre_reussi.connect(_on_contre_reussi)
	Evenements.esquive_parfaite.connect(_on_esquive_parfaite)
	Evenements.heros_blesse.connect(_on_heros_blesse)
	Evenements.heros_mort.connect(_on_heros_mort)
	Evenements.heros_renait.connect(_on_heros_renait)


func _on_arme_changee(arme: Arme) -> void:
	_arme.text = "Arme : %s" % arme.nom
	_arme.add_theme_color_override("font_color", arme.couleur)


func _on_coup_porte(coup: Coup, _cible: Node3D) -> void:
	if coup.est_critique:
		_afficher_message("CRITIQUE !", COULEUR_CRITIQUE)


func _on_contre_reussi(_attaquant: Node3D) -> void:
	_afficher_message("CONTRE !", COULEUR_CONTRE)


func _on_esquive_parfaite() -> void:
	_afficher_message("ESQUIVE PARFAITE !", COULEUR_ESQUIVE)


func _on_heros_blesse(_coup: Coup) -> void:
	_afficher_message("TOUCHÉ", COULEUR_BLESSE)


func _on_heros_mort() -> void:
	_afficher_message("K.O. !", COULEUR_MORT, DUREE_MESSAGE_MORT)


func _on_heros_renait() -> void:
	_afficher_message("DE RETOUR !", COULEUR_RENAISSANCE)


# Le mot apparaît d'un coup, puis s'efface doucement.
func _afficher_message(texte: String, couleur: Color, duree: float = DUREE_MESSAGE) -> void:
	_message.text = texte
	_message.modulate = couleur
	if _animation != null:
		_animation.kill()
	_animation = create_tween()
	_animation.tween_property(_message, "modulate:a", 0.0, duree)

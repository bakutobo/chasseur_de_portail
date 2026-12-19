extends Control
class_name BarreXp
## BarreXp : la barre d'expérience, collée en bas de l'écran.
##
## À gauche : le niveau et le rang du chasseur. La barre se remplit avec l'XP
## gagnée dans le niveau. Elle écoute `Evenements.xp_changee`.

const DUREE_GLISSEMENT: float = 0.3

var _animation: Tween = null

@onready var _barre: ProgressBar = $Barre
@onready var _texte: Label = $Texte


func _ready() -> void:
	Evenements.xp_changee.connect(_on_xp_changee)
	Evenements.niveau_gagne.connect(_on_niveau_gagne)


func _on_xp_changee(niveau: int, xp: int, xp_suivant: int) -> void:
	_barre.max_value = xp_suivant
	_texte.text = "Niv. %d  ·  Rang %s  ·  XP %d / %d" % [niveau, Partie.rang_du_chasseur(), xp, xp_suivant]
	if _animation != null:
		_animation.kill()
	_animation = create_tween()
	_animation.tween_property(_barre, "value", float(xp), DUREE_GLISSEMENT)


func _on_niveau_gagne(_niveau: int) -> void:
	# Petit éclair pour fêter le niveau.
	var flash: Tween = create_tween()
	_texte.modulate = Color(1, 0.9, 0.3)
	flash.tween_property(_texte, "modulate", Color.WHITE, 1.0)

extends Control
class_name BarreBoss
## BarreBoss : la grande barre de vie du boss, en haut au milieu.
##
## Cachée tant qu'il n'y a pas de boss. Elle écoute trois annonces :
## `boss_apparu` (elle s'affiche), `boss_vie_changee` (elle se vide, avec le
## numéro de phase) et `boss_vaincu` (elle disparaît).
##
## Pour l'essayer sans boss, dans un script :
##     Evenements.boss_apparu.emit("Chevalier du Néant", "Gardien de la ville", 420)

const DUREE_GLISSEMENT: float = 0.3
## Un nom trop long s'écrit plus petit : à gauche, il y a la vie du héros.
const TAILLE_DU_NOM: int = 30
const TAILLE_MINIMUM: int = 20
const LARGEUR_DU_NOM: float = 590.0

var _animation: Tween = null

@onready var _nom: Label = $Nom
@onready var _barre: ProgressBar = $Barre
@onready var _phase: Label = $Phase


func _ready() -> void:
	visible = false
	StyleJeu.habiller_barre(_barre, StyleJeu.SANG)
	StyleJeu.habiller_texte(_nom, TAILLE_DU_NOM, StyleJeu.LAITON_CLAIR)
	StyleJeu.habiller_texte(_phase, 20, StyleJeu.TEXTE_DISCRET)
	Evenements.boss_apparu.connect(_on_boss_apparu)
	Evenements.boss_vie_changee.connect(_on_boss_vie_changee)
	Evenements.boss_vaincu.connect(_on_boss_vaincu)
	# Un changement de zone fait disparaître le boss : la barre aussi.
	Evenements.zone_changee.connect(func(_zone: Node3D) -> void: visible = false)


func _on_boss_apparu(nom: String, titre: String, points_max: int) -> void:
	_nom.text = "%s  ·  %s" % [nom, titre]
	_nom.add_theme_font_size_override("font_size", _taille_du_nom())
	_barre.max_value = points_max
	_barre.value = points_max
	_phase.text = "Phase 1"
	visible = true


# La plus grande taille d'écriture qui tient dans la place libre.
func _taille_du_nom() -> int:
	var police: Font = _nom.get_theme_font("font")
	var largeur: float = police.get_string_size(_nom.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TAILLE_DU_NOM).x
	return clampi(floori(TAILLE_DU_NOM * LARGEUR_DU_NOM / largeur), TAILLE_MINIMUM, TAILLE_DU_NOM)


func _on_boss_vie_changee(points: int, maximum: int, phase: int) -> void:
	_barre.max_value = maximum
	_phase.text = "Phase %d" % phase
	if _animation != null:
		_animation.kill()
	_animation = create_tween()
	_animation.tween_property(_barre, "value", float(points), DUREE_GLISSEMENT)


func _on_boss_vaincu() -> void:
	visible = false

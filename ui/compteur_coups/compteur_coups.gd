extends Control
class_name CompteurCoups
## CompteurCoups : le nombre de coups enchaînés, à droite de l'écran.
##
## Règles du cahier des charges :
##   - chaque coup qui touche ajoute 1 ;
##   - le compteur retombe à 0 après 2,5 secondes sans toucher,
##     ou dès que le héros est blessé ;
##   - il affiche BIEN à 5, SUPER à 15, INCROYABLE à 30, LÉGENDAIRE à 50 ;
##   - il ne donne aucun bonus : c'est seulement pour le plaisir.
##
## Comme `RetoursCombat`, il écoute `Evenements` et ne connaît personne.

const DELAI_REMISE_A_ZERO: float = 2.5
const DUREE_DISPARITION: float = 0.3
## Le chiffre « claque » à chaque coup : il grossit d'un coup, puis revient.
const GROSSISSEMENT_COUP: float = 1.35
const DUREE_RETOUR_TAILLE: float = 0.18

## Les paliers, du plus haut au plus bas : [nombre de coups, mot, couleur].
const PALIERS: Array = [
	[50, "LÉGENDAIRE", Color(1.0, 0.86, 0.5)],
	[30, "INCROYABLE", Color(0.95, 0.8, 0.5)],
	[15, "SUPER", StyleJeu.LAITON_CLAIR],
	[5, "BIEN", StyleJeu.TEXTE],
]
const COULEUR_SANS_PALIER: Color = StyleJeu.TEXTE

var nombre_de_coups: int = 0

var _temps_restant: float = 0.0
var _animation_taille: Tween = null
var _animation_disparition: Tween = null

@onready var _contenu: Control = $Contenu
@onready var _nombre: Label = $Contenu/Nombre
@onready var _palier: Label = $Contenu/Palier
@onready var _chrono: ProgressBar = $Contenu/Chrono


func _ready() -> void:
	_contenu.modulate.a = 0.0
	StyleJeu.habiller_texte(_nombre, 84)
	StyleJeu.habiller_texte(_palier, 30)
	StyleJeu.habiller_texte($Contenu/Legende, 20, StyleJeu.TEXTE_DISCRET)
	StyleJeu.habiller_barre(_chrono, StyleJeu.LAITON, 0)
	_chrono.max_value = DELAI_REMISE_A_ZERO
	Evenements.coup_porte.connect(_on_coup_porte)
	Evenements.heros_blesse.connect(_on_heros_blesse)


func _process(delta: float) -> void:
	if nombre_de_coups == 0:
		return
	_temps_restant -= delta
	_chrono.value = maxf(0.0, _temps_restant)
	if _temps_restant <= 0.0:
		_remettre_a_zero()


func _on_coup_porte(_coup: Coup, _cible: Node3D) -> void:
	nombre_de_coups += 1
	_temps_restant = DELAI_REMISE_A_ZERO
	_afficher()


func _on_heros_blesse(_coup: Coup) -> void:
	_remettre_a_zero()


func _afficher() -> void:
	_nombre.text = str(nombre_de_coups)
	var couleur: Color = COULEUR_SANS_PALIER
	var mot: String = ""
	for palier: Array in PALIERS:
		if nombre_de_coups >= palier[0]:
			mot = palier[1]
			couleur = palier[2]
			break
	_palier.text = mot
	_nombre.add_theme_color_override("font_color", couleur)
	_palier.add_theme_color_override("font_color", couleur)

	# Le bloc réapparaît tout de suite, et le chiffre fait « clac ».
	if _animation_disparition != null:
		_animation_disparition.kill()
	_contenu.modulate.a = 1.0
	_contenu.pivot_offset = Vector2(_contenu.size.x, 0.0)
	_contenu.scale = Vector2.ONE * GROSSISSEMENT_COUP
	if _animation_taille != null:
		_animation_taille.kill()
	_animation_taille = create_tween()
	_animation_taille.tween_property(_contenu, "scale", Vector2.ONE, DUREE_RETOUR_TAILLE) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _remettre_a_zero() -> void:
	if nombre_de_coups == 0:
		return
	nombre_de_coups = 0
	_temps_restant = 0.0
	if _animation_disparition != null:
		_animation_disparition.kill()
	_animation_disparition = create_tween()
	_animation_disparition.tween_property(_contenu, "modulate:a", 0.0, DUREE_DISPARITION)

extends CanvasLayer
class_name VoileDeVoyage
## VoileDeVoyage : le voyage d'une ville à l'autre.
##
## L'écran devient noir, le nom de la ville s'affiche pendant qu'elle se
## charge, puis le noir s'efface : le héros est à la porte de la nouvelle ville
## (son `DepartHeros`).
##
## Ce nœud est accroché à la racine du jeu, pas à la zone : il survit au
## changement de zone, puis s'efface tout seul.

const CALQUE: int = 100
const TAILLE_DU_NOM: int = 58
const DUREE_DU_NOIR: float = 0.5
## Le temps de lire le nom, une fois la ville chargée.
const DUREE_DU_NOM: float = 0.9
const DUREE_DE_L_EFFACEMENT: float = 0.8
## Assez pour que le nom soit à l'écran avant le chargement, qui fige l'image.
const IMAGES_AVANT_DE_CHARGER: int = 2

var _ecran: ColorRect = null
var _nom: Label = null


func _ready() -> void:
	layer = CALQUE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ecran = ColorRect.new()
	_ecran.color = Color.BLACK
	_ecran.modulate.a = 0.0
	_ecran.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_ecran)
	_nom = Label.new()
	_nom.set_anchors_preset(Control.PRESET_FULL_RECT)
	_nom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_nom.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	StyleJeu.habiller_texte(_nom, TAILLE_DU_NOM, StyleJeu.LAITON_CLAIR)
	_ecran.add_child(_nom)


## Emmène le héros dans la ville `zone` (un fichier .tscn), appelée `nom`.
func voyager(zone: String, nom: String) -> void:
	_nom.text = nom
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if heros != null:
		heros.commencer_cinematique()
	var noir: Tween = create_tween()
	noir.tween_property(_ecran, "modulate:a", 1.0, DUREE_DU_NOIR)
	await noir.finished
	for i: int in IMAGES_AVANT_DE_CHARGER:
		await get_tree().process_frame
	Partie.changer_zone(zone)
	await Evenements.zone_changee
	var effacement: Tween = create_tween()
	effacement.tween_interval(DUREE_DU_NOM)
	if heros != null:
		effacement.tween_callback(heros.finir_cinematique)
	effacement.tween_property(_ecran, "modulate:a", 0.0, DUREE_DE_L_EFFACEMENT)
	effacement.tween_callback(queue_free)

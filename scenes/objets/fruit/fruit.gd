extends Node3D
class_name Fruit
## Fruit : un fruit de pouvoir posé sur son autel. Le héros s'en approche, le
## mange, et gagne son pouvoir (voir `scenes/heros/pouvoirs_heros.gd`).
##
## On choisit le fruit dans l'inspecteur (`pouvoir` : "seuil", "echo" ou
## "ronce"). Le modèle, la couleur de la lueur et le texte suivent tout seuls.
## Si `repousse` est coché, un nouveau fruit pousse quelques secondes après.

const DOSSIER_DES_MODELES: String = "res://assets/modeles/objets/fruit_%s.glb"
## Le fruit flotte et tourne doucement.
const HAUTEUR: float = 1.25
const AMPLITUDE: float = 0.07
const TOURS_PAR_SECONDE: float = 0.25
const DELAI_DE_REPOUSSE: float = 4.0
const DUREE_DE_POUSSE: float = 0.5

@export_enum("seuil", "echo", "ronce") var pouvoir: String = "seuil"
@export var repousse: bool = true

var _est_mur: bool = true   # Faux entre le moment où il est mangé et celui où il a repoussé.

@onready var _support: Node3D = $Support
@onready var _lumiere: OmniLight3D = $Support/Lumiere
@onready var _etiquette: Label3D = $Etiquette


func _ready() -> void:
	var fiche: Dictionary = PouvoirsHeros.FRUITS[pouvoir]
	var modele: Node3D = (load(DOSSIER_DES_MODELES % pouvoir) as PackedScene).instantiate()
	_support.add_child(modele)
	_lumiere.light_color = fiche["couleur"]
	_etiquette.text = "%s\n%s" % [fiche["nom"], fiche["pouvoir"]]
	_etiquette.modulate = (fiche["couleur"] as Color).lightened(0.5)


func _process(_delta: float) -> void:
	var temps: float = Time.get_ticks_msec() / 1000.0
	_support.position.y = HAUTEUR + sin(temps * 2.0) * AMPLITUDE
	_support.rotation.y = temps * TAU * TOURS_PAR_SECONDE


func _on_detection_body_entered(corps: Node3D) -> void:
	var heros: Heros = corps as Heros
	if heros == null or not _est_mur:
		return
	if heros.pouvoirs().fruit == pouvoir:
		return   # Il a déjà ce pouvoir : on lui laisse le fruit.
	_est_mur = false
	heros.manger_un_fruit(pouvoir)
	_support.visible = false
	_etiquette.visible = false
	if repousse:
		get_tree().create_timer(DELAI_DE_REPOUSSE).timeout.connect(_repousser)


func _repousser() -> void:
	_est_mur = true
	_support.visible = true
	_etiquette.visible = true
	_support.scale = Vector3.ONE * 0.05
	create_tween().tween_property(_support, "scale", Vector3.ONE, DUREE_DE_POUSSE) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

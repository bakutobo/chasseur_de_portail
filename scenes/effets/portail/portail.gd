extends Node3D
class_name Portail
## Portail : l'image d'un portail. Il ne fait rien d'autre.
##
## Cinq morceaux, tous rangés sous le nœud `Forme` :
##   - `Anneau` : un fin cercle de lumière, le bord du portail ;
##   - `Tourbillon` : la matière qui tourne, dessinée par `portail.gdshader` ;
##   - `Poussieres` : des grains de lumière aspirés vers le centre ;
##   - `Etincelles` : des étincelles qui s'échappent du bord et montent ;
##   - `Lumiere` : la lueur que le portail jette sur le décor (elle tremble).
## Un portail ouvert bourdonne (`Bourdon`) : on l'entend en s'approchant.
##
## Deux scènes s'en servent et lui ajoutent un rôle :
##   - `scenes/ennemis/portail_creatures/` : des créatures en sortent ;
##   - `scenes/zones/portail_zone/` : le héros entre dedans pour changer de zone.
##
## Le portail est posé au sol : son centre est à `rayon` au-dessus de l'origine.
## Son « devant » est -Z, comme pour un personnage.

const DUREE_OUVERTURE: float = 0.5
const TAILLE_FERME: float = 0.02
const TAILLE_PULSATION: float = 1.15
const DUREE_PULSATION: float = 0.25
## La lueur du portail : sa force, et de combien elle tremble.
const FORCE_LUMIERE: float = 3.0
const TREMBLEMENT_LUMIERE: float = 0.6

## Le rayon du portail, en mètres. 1,5 laisse passer un héros, 2 un Colosse.
@export var rayon: float = 1.5:
	set(valeur):
		rayon = valeur
		_appliquer()
@export var couleur: Color = Color(0.55, 0.32, 1.0):
	set(valeur):
		couleur = valeur
		_appliquer()
## Décoché : le portail commence fermé, il faut appeler `ouvrir()`.
@export var est_ouvert: bool = true

var _animation: Tween = null

@onready var _forme: Node3D = $Forme
@onready var _anneau: MeshInstance3D = $Forme/Anneau
@onready var _tourbillon: MeshInstance3D = $Forme/Tourbillon
@onready var _poussieres: CPUParticles3D = $Forme/Poussieres
@onready var _etincelles: CPUParticles3D = $Forme/Etincelles
@onready var _lumiere: OmniLight3D = $Forme/Lumiere
@onready var _bourdon: AudioStreamPlayer3D = $Bourdon


func _ready() -> void:
	_appliquer()
	(_bourdon.stream as AudioStreamOggVorbis).loop = true
	if not est_ouvert:
		_forme.scale = Vector3.ONE * TAILLE_FERME
		_forme.visible = false
	elif Sons.est_actif:
		_bourdon.play()


# La lueur tremble un peu, comme celle d'un feu.
func _process(_delta: float) -> void:
	var temps: float = Time.get_ticks_msec() / 1000.0
	var vague: float = sin(temps * 7.0) * 0.6 + sin(temps * 13.0) * 0.4
	_lumiere.light_energy = FORCE_LUMIERE + vague * TREMBLEMENT_LUMIERE


func ouvrir() -> void:
	est_ouvert = true
	_forme.visible = true
	if Sons.est_actif:
		_bourdon.play()
	_changer_taille(1.0, Tween.TRANS_BACK)


func fermer() -> void:
	est_ouvert = false
	_bourdon.stop()
	_changer_taille(TAILLE_FERME, Tween.TRANS_QUAD).tween_callback(_forme.hide)


## Un petit sursaut (quand une créature sort, quand le héros entre).
func pulser() -> void:
	if not est_ouvert:
		return
	_forme.scale = Vector3.ONE * TAILLE_PULSATION
	_changer_taille(1.0, Tween.TRANS_QUAD, DUREE_PULSATION)


func _changer_taille(taille: float, courbe: Tween.TransitionType,
		duree: float = DUREE_OUVERTURE) -> Tween:
	if _animation != null:
		_animation.kill()
	_animation = create_tween().set_trans(courbe).set_ease(Tween.EASE_OUT)
	_animation.tween_property(_forme, "scale", Vector3.ONE * taille, duree)
	return _animation


# Applique le rayon et la couleur aux morceaux du portail.
func _appliquer() -> void:
	if not is_node_ready():
		return
	_forme.position.y = rayon + 0.1
	_anneau.scale = Vector3.ONE * rayon
	_tourbillon.scale = Vector3.ONE * rayon
	var matiere_anneau: StandardMaterial3D = _anneau.get_surface_override_material(0)
	matiere_anneau.emission = couleur
	var matiere_tourbillon: ShaderMaterial = _tourbillon.get_surface_override_material(0)
	matiere_tourbillon.set_shader_parameter(&"couleur", couleur)
	_poussieres.scale = Vector3.ONE * rayon
	_poussieres.color = couleur.lightened(0.35)
	_etincelles.scale = Vector3.ONE * rayon
	_etincelles.color = couleur.lightened(0.5)
	_lumiere.light_color = couleur
	_lumiere.omni_range = rayon * 5.0

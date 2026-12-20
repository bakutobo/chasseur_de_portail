extends Node3D
class_name Portail
## Portail : l'image d'un portail. Il ne fait rien d'autre.
##
## Un portail est une DÉCHIRURE dans l'air : une fente verticale en forme
## d'amande, aux bords dentelés comme du verre cassé, qui donne sur un tunnel
## sombre (voir `portail.gdshader`). Ses morceaux, rangés sous `Forme` :
##   - `Dechirure` : la fente elle-même, dessinée par le shader sur un carré ;
##   - `Eclats` : des éclats de lumière qui s'échappent du bord et montent ;
##   - `Lumiere` : la lueur colorée jetée sur le sol devant (elle vacille).
## `OndeAuSol` : l'anneau qui court sur le sol quand le portail surgit.
## Un portail ouvert bourdonne (`Bourdon`) : on l'entend en s'approchant.
##
## `Forme` se tourne toujours vers la caméra : une déchirure dans l'air n'a pas
## de « côté », on la voit pareil de partout.
##
## Trois façons de l'ouvrir :
##   - `ouvrir()` : la fente s'ouvre en moins d'une seconde ;
##   - `surgir()` : la grande entrée (un trait de lumière, un éclair, la fente
##     qui s'écarte avec un rebond, une onde sur le sol, la caméra qui tremble) ;
##   - `est_ouvert` coché dans l'inspecteur : il est déjà ouvert au lancement.
##
## Qui s'en sert :
##   - `scenes/ennemis/portail_creatures/` : des créatures en sortent (violet) ;
##   - `scenes/zones/portail_zone/` : le héros entre dedans pour changer de zone (bleu) ;
##   - les pouvoirs du Fruit du Seuil (petits portails bleus).
##
## Le portail est posé au sol : la pointe basse de la fente touche le sol.

## Le temps que met `ouvrir()`. Les créatures attendent ça avant de sortir.
const DUREE_OUVERTURE: float = 0.9
const DUREE_SURGIR: float = 1.6
const DUREE_FERMETURE: float = 0.45
## Dans l'ouverture : la part du temps où la fente n'est qu'un trait qui grandit.
const PART_DU_TRAIT: float = 0.35
const DUREE_ECLAIR: float = 0.3
const DUREE_SURSAUT: float = 0.3
## La hauteur de la fente (la moitié), pour un rayon de 1 : 1,5 de rayon donne
## une fente de 3,9 m de haut sur 2 m de large.
const HAUTEUR_PAR_RAYON: float = 1.3
## Le dessin du shader : la fente fait 0,31 de demi-hauteur dans ses unités.
const DEMI_HAUTEUR_DU_DESSIN: float = 0.31
const ETENDUE_DU_DESSIN: Vector2 = Vector2(0.62, 0.5)
## La lueur du portail : sa force, et de combien elle tremble.
const FORCE_LUMIERE: float = 1.8
const TREMBLEMENT_LUMIERE: float = 0.7
## L'onde au sol de `surgir()` : son rayon final et sa durée.
const RAYON_ONDE: float = 7.0
const DUREE_ONDE: float = 1.1
const SECOUSSE_SURGIR: float = 0.7
## La couleur sombre (C2) est la couleur du portail assombrie de tant.
const ASSOMBRISSEMENT: float = 0.72

## Le rayon du portail, en mètres. 1,5 laisse passer un héros, 2 un Colosse.
@export var rayon: float = 1.5:
	set(valeur):
		rayon = valeur
		_appliquer()
## Bleu (#5fc8ff) pour les portails de voyage, violet (#9b4dff) pour ceux du Néant.
@export var couleur: Color = Color("9b4dff"):
	set(valeur):
		couleur = valeur
		_appliquer()
## Décoché : le portail commence fermé, il faut appeler `ouvrir()` ou `surgir()`.
@export var est_ouvert: bool = true
## Coché : la fente est couchée sur le sol (un trou qui s'ouvre sous les pieds).
@export var est_au_sol: bool = false:
	set(valeur):
		est_au_sol = valeur
		_appliquer()

var _animation: Tween = null
var _ouverture: float = 0.0

@onready var _forme: Node3D = $Forme
@onready var _dechirure: MeshInstance3D = $Forme/Dechirure
@onready var _eclats: GPUParticles3D = $Forme/Eclats
@onready var _lumiere: OmniLight3D = $Forme/Lumiere
@onready var _onde: MeshInstance3D = $OndeAuSol
@onready var _bourdon: AudioStreamPlayer3D = $Bourdon
@onready var _matiere: ShaderMaterial = _dechirure.get_surface_override_material(0)


func _ready() -> void:
	_appliquer()
	(_bourdon.stream as AudioStreamOggVorbis).loop = true
	if est_ouvert:
		_regler_ouverture(1.0)
		if Sons.est_actif:
			_bourdon.play()
	else:
		_regler_ouverture(0.0)
		_forme.visible = false


func _process(_delta: float) -> void:
	# La lueur vacille un peu, comme celle d'un feu.
	var temps: float = Time.get_ticks_msec() / 1000.0
	var vague: float = sin(temps * 7.0) * 0.6 + sin(temps * 13.0) * 0.4 + sin(temps * 23.0) * 0.2
	_lumiere.light_energy = (FORCE_LUMIERE + vague * TREMBLEMENT_LUMIERE) * clampf(_ouverture, 0.0, 1.2)
	if not est_au_sol:
		_se_tourner_vers_la_camera()


## La fente s'ouvre vite (en `duree` secondes). Pour la grande entrée, voir `surgir()`.
func ouvrir(duree: float = DUREE_OUVERTURE) -> void:
	_jouer_l_ouverture(duree, false)


## La grande entrée : un portail surgit de nulle part.
## D'abord un trait de lumière vertical, un éclair blanc, puis la fente
## s'écarte avec un léger rebond, et une onde court sur le sol.
func surgir() -> void:
	_jouer_l_ouverture(DUREE_SURGIR, true)


func fermer() -> void:
	est_ouvert = false
	_bourdon.stop()
	_eclats.emitting = false
	_arreter_l_animation()
	_animation = create_tween()
	_animation.tween_method(_regler_ouverture, _ouverture, 0.0, DUREE_FERMETURE) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_animation.tween_callback(_forme.hide)


## Un petit sursaut du bord (quand une créature sort, quand le héros entre).
func pulser() -> void:
	if not est_ouvert:
		return
	var sursaut: Tween = create_tween()
	sursaut.tween_method(_regler.bind(&"sursaut"), 1.0, 0.0, DUREE_SURSAUT)


# --- Privé -----------------------------------------------------------------

func _jouer_l_ouverture(duree: float, est_une_entree: bool) -> void:
	est_ouvert = true
	_forme.visible = true
	if Sons.est_actif:
		_bourdon.play()
	_arreter_l_animation()
	_regler_ouverture(0.0)
	_animation = create_tween()
	# 1. Le trait de lumière grandit (la fente n'a pas encore de largeur).
	_animation.tween_method(_regler_ouverture, 0.0, PART_DU_TRAIT, duree * PART_DU_TRAIT) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# 2. L'éclair, puis la fente s'écarte avec un rebond.
	_animation.tween_callback(_au_moment_de_l_eclair.bind(est_une_entree))
	_animation.tween_method(_regler_ouverture, PART_DU_TRAIT, 1.0, duree * (1.0 - PART_DU_TRAIT)) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_animation.parallel().tween_method(_regler.bind(&"eclair"), 1.0, 0.0, DUREE_ECLAIR)


func _au_moment_de_l_eclair(est_une_entree: bool) -> void:
	_eclats.emitting = true
	if not est_une_entree:
		return
	Rythme.secouer(SECOUSSE_SURGIR)
	Sons.jouer("portail_ouverture", global_position, 2.0)
	_onde.visible = true
	_onde.scale = Vector3.ONE * RAYON_ONDE * 2.0
	var onde: Tween = create_tween()
	onde.tween_method(_regler_onde, 0.0, 1.0, DUREE_ONDE) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	onde.tween_callback(_onde.hide)


func _arreter_l_animation() -> void:
	if _animation != null:
		_animation.kill()
		_animation = null


func _regler_ouverture(valeur: float) -> void:
	_ouverture = valeur
	_regler(valeur, &"ouverture")


func _regler(valeur: float, parametre: StringName) -> void:
	_matiere.set_shader_parameter(parametre, valeur)


func _regler_onde(valeur: float) -> void:
	(_onde.get_surface_override_material(0) as ShaderMaterial).set_shader_parameter(&"progres", valeur)


# La fente regarde toujours la caméra (on ne tourne que autour de l'axe vertical).
func _se_tourner_vers_la_camera() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	var vers_camera: Vector3 = camera.global_position - _forme.global_position
	vers_camera.y = 0.0
	if vers_camera.length_squared() < 0.0001:
		return
	_forme.global_rotation = Vector3(0.0, atan2(vers_camera.x, vers_camera.z), 0.0)


# Applique le rayon et la couleur aux morceaux du portail.
func _appliquer() -> void:
	if not is_node_ready():
		return
	var demi_hauteur: float = rayon * HAUTEUR_PAR_RAYON
	var metres_par_unite: float = demi_hauteur / DEMI_HAUTEUR_DU_DESSIN
	var taille: Vector2 = ETENDUE_DU_DESSIN * 2.0 * metres_par_unite
	(_dechirure.mesh as QuadMesh).size = taille
	_matiere.set_shader_parameter(&"etendue", ETENDUE_DU_DESSIN)
	_matiere.set_shader_parameter(&"c1", couleur)
	_matiere.set_shader_parameter(&"c2", couleur.darkened(ASSOMBRISSEMENT))

	var boite: ParticleProcessMaterial = _eclats.process_material as ParticleProcessMaterial
	boite.color = couleur.lightened(0.45)
	if est_au_sol:
		# Couchée sur le sol : la fente regarde le ciel.
		_forme.rotation = Vector3.ZERO
		_dechirure.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
		_dechirure.position = Vector3(0.0, 0.04, 0.0)
		_eclats.position = Vector3(0.0, 0.1, 0.0)
		boite.emission_box_extents = Vector3(demi_hauteur * 0.15, 0.05, demi_hauteur * 0.8)
		_lumiere.position = Vector3(0.0, 0.8, 0.0)
	else:
		_dechirure.rotation = Vector3.ZERO
		_dechirure.position = Vector3(0.0, demi_hauteur + 0.05, 0.0)
		_eclats.position = _dechirure.position
		boite.emission_box_extents = Vector3(demi_hauteur * 0.15, demi_hauteur * 0.8, 0.05)
		# La lueur est posée bas, devant la fente : elle éclaire le sol.
		_lumiere.position = Vector3(0.0, 0.5, 0.7)
	_lumiere.light_color = couleur
	_lumiere.omni_range = rayon * 3.5
	var matiere_onde: ShaderMaterial = _onde.get_surface_override_material(0)
	matiere_onde.set_shader_parameter(&"couleur", couleur)

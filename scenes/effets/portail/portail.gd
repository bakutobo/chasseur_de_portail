extends Node3D
class_name Portail
## Portail : l'image d'un portail. Il ne fait rien d'autre.
##
## Un portail est une DÉCHIRURE dans l'air : une fente verticale en forme
## d'amande, aux bords dentelés comme du verre cassé, qui donne sur un tunnel
## sombre (voir `portail.gdshader`). Ses morceaux, rangés sous `Forme` :
##   - `Dechirure` : la fente elle-même, dessinée par le shader sur un carré ;
##   - `Eclats` : des éclats de lumière qui s'échappent du bord et montent ;
##   - `EclatsDeVerre` : quand il surgit, des morceaux d'air brisé qui sautent
##     du bord, puis sont ravalés par la fente ;
##   - `Aspiration` : de la poussière lumineuse qui file vers l'intérieur ;
##   - `Lumiere` : la lueur colorée jetée sur le décor devant (elle vacille).
## `OndeAuSol` : l'anneau qui court sur le sol quand le portail surgit.
## `Souffle` : la bulle d'air qui tord le décor au moment de l'éclair.
## Un portail ouvert bourdonne (`Bourdon`) : on l'entend en s'approchant.
##
## `Forme` se tourne toujours vers la caméra : une déchirure dans l'air n'a pas
## de « côté », on la voit pareil de partout.
##
## Trois façons de l'ouvrir :
##   - `ouvrir()` : la fente s'ouvre en moins d'une seconde ;
##   - `surgir()` : la grande entrée. L'air se fêle d'abord (des fissures de
##     lumière courent autour du centre), un trait apparaît, un éclair, des
##     éclats d'air brisé sautent puis sont ravalés, la fente s'écarte avec un
##     rebond, une onde court au sol, la caméra tremble, et des arcs claquent
##     encore un moment sur le bord ;
##   - `est_ouvert` coché dans l'inspecteur : il est déjà ouvert au lancement.
## `aspirer(force)` fait filer la poussière vers l'intérieur tant qu'on veut.
##
## Qui s'en sert :
##   - `scenes/ennemis/portail_creatures/` : des créatures en sortent (violet) ;
##   - `scenes/zones/portail_zone/` : le héros entre dedans pour changer de zone (bleu) ;
##   - `scenes/zones/ville_accueil/` : le portail qui surgit sur la place (bleu) ;
##   - les pouvoirs du Fruit du Seuil (petits portails bleus).
##
## Le portail est posé au sol : la pointe basse de la fente touche le sol.

## Le temps que met `ouvrir()`. Les créatures attendent ça avant de sortir.
const DUREE_OUVERTURE: float = 0.9
## `surgir()` : les fissures, puis le trait, puis la fente qui s'écarte.
const DUREE_FISSURES: float = 0.9
const DUREE_TRAIT: float = 0.45
const DUREE_ECARTEMENT: float = 1.25
const DUREE_SURGIR: float = DUREE_FISSURES + DUREE_TRAIT + DUREE_ECARTEMENT
const DUREE_FERMETURE: float = 0.45
## Dans l'ouverture : la part du temps où la fente n'est qu'un trait qui grandit.
const PART_DU_TRAIT: float = 0.35
const DUREE_ECLAIR: float = 0.3
const DUREE_SURSAUT: float = 0.3
## Après `surgir()`, des arcs continuent de claquer doucement sur le bord.
const ARCS_AU_REPOS: float = 0.25
## La hauteur de la fente (la moitié), pour un rayon de 1 : 1,5 de rayon donne
## une fente de 3,9 m de haut sur 2 m de large.
const HAUTEUR_PAR_RAYON: float = 1.3
## Le dessin du shader : la fente fait 0,31 de demi-hauteur dans ses unités.
const DEMI_HAUTEUR_DU_DESSIN: float = 0.31
const ETENDUE_DU_DESSIN: Vector2 = Vector2(0.62, 0.5)
## La lueur du portail : de combien elle tremble. Sa force est réglable
## (`force_lumiere`) : en plein jour, il en faut plus.
const FORCE_LUMIERE: float = 1.8
const TREMBLEMENT_LUMIERE: float = 0.7
## Au moment de l'éclair de `surgir()`, la lueur est multipliée par tant,
## puis retombe pendant `DUREE_ECLAT_LUMIERE`. Elle porte aussi plus loin.
const ECLAT_LUMIERE: float = 5.0
const DUREE_ECLAT_LUMIERE: float = 1.8
const PORTEE_EN_PLUS_PENDANT_L_ECLAT: float = 0.8
## Pendant les fissures, la lueur s'allume par à-coups (une ampoule qui grésille).
const LUEUR_DES_FISSURES: float = 0.6
## L'onde au sol de `surgir()` : son rayon final et sa durée.
const RAYON_ONDE: float = 11.0
const DUREE_ONDE: float = 1.3
## La bulle d'air du souffle.
const RAYON_SOUFFLE: float = 13.0
const DUREE_SOUFFLE: float = 0.75
const SECOUSSE_FISSURES: float = 0.3
const SECOUSSE_SURGIR: float = 1.0
## L'aspiration qui suit l'éclair, avant de s'arrêter toute seule.
const DUREE_ASPIRATION_APRES_SURGIR: float = 2.2
## La couleur sombre (C2) est la couleur du portail assombrie de tant.
const ASSOMBRISSEMENT: float = 0.72
## Le dessin d'un éclat d'air brisé (un triangle pointu, aux bords plus clairs).
const TAILLE_IMAGE_ECLAT: int = 32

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
## La force de la lueur jetée sur le décor (1,8 dans une salle sombre ;
## en plein jour, il faut 5 ou 6 pour qu'on la voie sur les pierres).
@export var force_lumiere: float = FORCE_LUMIERE
## La portée de la lueur, en rayons du portail.
@export var portee_lumiere: float = 3.5:
	set(valeur):
		portee_lumiere = valeur
		_appliquer()

# Le dessin de l'éclat de verre, fabriqué une seule fois pour tous les portails.
static var _image_eclat: ImageTexture = null

var _animation: Tween = null
var _ouverture: float = 0.0
var _fissures: float = 0.0
var _eclat_lumiere: float = 0.0
var _aspiration_demandee: float = 0.0

@onready var _forme: Node3D = $Forme
@onready var _dechirure: MeshInstance3D = $Forme/Dechirure
@onready var _eclats: GPUParticles3D = $Forme/Eclats
@onready var _eclats_de_verre: GPUParticles3D = $Forme/EclatsDeVerre
@onready var _poussiere_aspiree: GPUParticles3D = $Forme/Aspiration
@onready var _lumiere: OmniLight3D = $Forme/Lumiere
@onready var _onde: MeshInstance3D = $OndeAuSol
@onready var _souffle: MeshInstance3D = $Souffle
@onready var _bourdon: AudioStreamPlayer3D = $Bourdon
@onready var _matiere: ShaderMaterial = _dechirure.get_surface_override_material(0)


func _ready() -> void:
	if _image_eclat == null:
		_image_eclat = _dessiner_un_eclat()
	var matiere_verre: StandardMaterial3D = (_eclats_de_verre.draw_pass_1 as QuadMesh).material
	matiere_verre.albedo_texture = _image_eclat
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
	# La lueur vacille, comme celle d'un feu ; bien plus fort juste après l'éclair.
	var temps: float = Time.get_ticks_msec() / 1000.0
	var vague: float = sin(temps * 7.0) * 0.6 + sin(temps * 13.0) * 0.4 + sin(temps * 23.0) * 0.2
	var allumage: float = maxf(clampf(_ouverture, 0.0, 1.2), _fissures * LUEUR_DES_FISSURES
			* (0.5 + 0.5 * sin(temps * 41.0) * sin(temps * 17.0)))
	var force: float = force_lumiere * (1.0 + _eclat_lumiere)
	_lumiere.light_energy = maxf(0.0, (force + vague * TREMBLEMENT_LUMIERE * force_lumiere / FORCE_LUMIERE
			* (1.0 + _eclat_lumiere)) * allumage)
	_lumiere.omni_range = rayon * portee_lumiere * (1.0 + _eclat_lumiere / ECLAT_LUMIERE * PORTEE_EN_PLUS_PENDANT_L_ECLAT)
	if not est_au_sol:
		_se_tourner_vers_la_camera()


## La fente s'ouvre vite (en `duree` secondes). Pour la grande entrée, voir `surgir()`.
func ouvrir(duree: float = DUREE_OUVERTURE) -> void:
	_jouer_l_ouverture(duree)


## La grande entrée : un portail surgit de nulle part (voir en haut du fichier).
## Elle dure `DUREE_SURGIR` secondes.
func surgir() -> void:
	est_ouvert = true
	_forme.visible = true
	if Sons.est_actif:
		Sons.jouer("fissure", _dechirure.global_position, 0.0)
	_arreter_l_animation()
	_regler_ouverture(0.0)
	_regler(0.0, &"arcs")
	_animation = create_tween()
	# 1. L'air se fêle : des fissures de lumière gagnent autour du centre.
	_animation.tween_callback(Rythme.secouer.bind(SECOUSSE_FISSURES))
	_animation.tween_method(_regler_fissures, 0.0, 1.0, DUREE_FISSURES) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	# 2. Un trait de lumière vertical grandit au milieu.
	_animation.tween_callback(_commencer_le_bourdon)
	_animation.tween_method(_regler_ouverture, 0.0, PART_DU_TRAIT, DUREE_TRAIT) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# 3. L'éclair : l'air vole en éclats et la fente s'écarte avec un rebond.
	_animation.tween_callback(_au_moment_de_l_eclair.bind(true))
	_animation.tween_method(_regler_ouverture, PART_DU_TRAIT, 1.0, DUREE_ECARTEMENT) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_animation.parallel().tween_method(_regler.bind(&"eclair"), 1.0, 0.0, DUREE_ECLAIR)
	_animation.parallel().tween_method(_regler.bind(&"arcs"), 1.0, ARCS_AU_REPOS, DUREE_ECARTEMENT * 1.6)
	_animation.parallel().tween_method(_regler_eclat_lumiere, ECLAT_LUMIERE, 0.0, DUREE_ECLAT_LUMIERE) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func fermer() -> void:
	est_ouvert = false
	_bourdon.stop()
	_eclats.emitting = false
	aspirer(0.0)
	_arreter_l_animation()
	_animation = create_tween()
	_animation.tween_method(_regler_ouverture, _ouverture, 0.0, DUREE_FERMETURE) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_animation.parallel().tween_method(_regler_fissures, _fissures, 0.0, DUREE_FERMETURE)
	_animation.parallel().tween_method(_regler.bind(&"arcs"), ARCS_AU_REPOS, 0.0, DUREE_FERMETURE)
	_animation.tween_callback(_forme.hide)


## Un petit sursaut du bord (quand une créature sort, quand le héros entre).
func pulser() -> void:
	if not est_ouvert:
		return
	var sursaut: Tween = create_tween()
	sursaut.tween_method(_regler.bind(&"sursaut"), 1.0, 0.0, DUREE_SURSAUT)


## La fente aspire l'air autour d'elle : de la poussière lumineuse file vers
## l'intérieur, les fissures glissent vers le centre. 0 = arrêter, 1 = à fond.
func aspirer(force: float) -> void:
	_aspiration_demandee = clampf(force, 0.0, 1.0)
	_lancer_l_aspiration(_aspiration_demandee)


# --- Privé -----------------------------------------------------------------

func _jouer_l_ouverture(duree: float) -> void:
	est_ouvert = true
	_forme.visible = true
	_commencer_le_bourdon()
	_arreter_l_animation()
	_regler_ouverture(0.0)
	_animation = create_tween()
	# 1. Le trait de lumière grandit (la fente n'a pas encore de largeur).
	_animation.tween_method(_regler_ouverture, 0.0, PART_DU_TRAIT, duree * PART_DU_TRAIT) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# 2. L'éclair, puis la fente s'écarte avec un rebond.
	_animation.tween_callback(_au_moment_de_l_eclair.bind(false))
	_animation.tween_method(_regler_ouverture, PART_DU_TRAIT, 1.0, duree * (1.0 - PART_DU_TRAIT)) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_animation.parallel().tween_method(_regler.bind(&"eclair"), 1.0, 0.0, DUREE_ECLAIR)


func _commencer_le_bourdon() -> void:
	if Sons.est_actif and not _bourdon.playing:
		_bourdon.play()


func _au_moment_de_l_eclair(est_une_entree: bool) -> void:
	_eclats.emitting = true
	if not est_une_entree:
		return
	Rythme.secouer(SECOUSSE_SURGIR)
	Sons.jouer("portail_ouverture", global_position, 2.0)
	# Les éclats d'air brisé : ils sautent du bord, puis la fente les ravale.
	_eclats_de_verre.restart()
	_eclats_de_verre.emitting = true
	# La poussière file vers l'intérieur un moment (plus longtemps si on l'a demandé).
	_lancer_l_aspiration(1.0)
	get_tree().create_timer(DUREE_ASPIRATION_APRES_SURGIR).timeout.connect(
			func() -> void: _lancer_l_aspiration(_aspiration_demandee))
	# L'onde court sur le sol, la bulle d'air tord le décor.
	_onde.visible = true
	_onde.scale = Vector3.ONE * RAYON_ONDE * 2.0
	var onde: Tween = create_tween()
	onde.tween_method(_regler_onde, 0.0, 1.0, DUREE_ONDE) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	onde.tween_callback(_onde.hide)
	_souffle.visible = true
	_souffle.global_position = _dechirure.global_position
	var souffle: Tween = create_tween()
	souffle.tween_method(_regler_souffle, 0.0, 1.0, DUREE_SOUFFLE) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	souffle.tween_callback(_souffle.hide)


func _lancer_l_aspiration(force: float) -> void:
	if not is_node_ready():
		return
	_poussiere_aspiree.emitting = force > 0.0
	_poussiere_aspiree.amount_ratio = maxf(force, 0.05)
	_regler(force, &"aspiration")


func _arreter_l_animation() -> void:
	if _animation != null:
		_animation.kill()
		_animation = null


func _regler_ouverture(valeur: float) -> void:
	_ouverture = valeur
	_regler(valeur, &"ouverture")


func _regler_fissures(valeur: float) -> void:
	_fissures = valeur
	_regler(valeur, &"fissures")


func _regler_eclat_lumiere(valeur: float) -> void:
	_eclat_lumiere = valeur


func _regler(valeur: float, parametre: StringName) -> void:
	_matiere.set_shader_parameter(parametre, valeur)


func _regler_onde(valeur: float) -> void:
	(_onde.get_surface_override_material(0) as ShaderMaterial).set_shader_parameter(&"progres", valeur)


func _regler_souffle(valeur: float) -> void:
	_souffle.scale = Vector3.ONE * maxf(0.01, valeur * RAYON_SOUFFLE)
	(_souffle.get_surface_override_material(0) as ShaderMaterial).set_shader_parameter(&"progres", valeur)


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
	var verre: ParticleProcessMaterial = _eclats_de_verre.process_material as ParticleProcessMaterial
	verre.color = couleur.lightened(0.6)
	verre.emission_box_extents = Vector3(demi_hauteur * 0.45, demi_hauteur * 0.9, 0.05)
	var poussiere: ParticleProcessMaterial = _poussiere_aspiree.process_material as ParticleProcessMaterial
	poussiere.color = couleur.lightened(0.5)
	poussiere.emission_ring_radius = demi_hauteur * 1.5
	poussiere.emission_ring_inner_radius = demi_hauteur * 0.7
	if est_au_sol:
		# Couchée sur le sol : la fente regarde le ciel.
		_forme.rotation = Vector3.ZERO
		_dechirure.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
		_dechirure.position = Vector3(0.0, 0.04, 0.0)
		_eclats.position = Vector3(0.0, 0.1, 0.0)
		boite.emission_box_extents = Vector3(demi_hauteur * 0.15, 0.05, demi_hauteur * 0.8)
		_lumiere.position = Vector3(0.0, 0.8, 0.0)
		poussiere.emission_ring_axis = Vector3.UP
	else:
		_dechirure.rotation = Vector3.ZERO
		_dechirure.position = Vector3(0.0, demi_hauteur + 0.05, 0.0)
		_eclats.position = _dechirure.position
		boite.emission_box_extents = Vector3(demi_hauteur * 0.15, demi_hauteur * 0.8, 0.05)
		# La lueur est posée devant la fente, à mi-hauteur : elle éclaire le sol
		# et ce qui est autour.
		_lumiere.position = Vector3(0.0, minf(demi_hauteur * 0.6, 1.4), 0.8)
		poussiere.emission_ring_axis = Vector3.BACK
	_eclats_de_verre.position = _dechirure.position
	_poussiere_aspiree.position = _dechirure.position
	_lumiere.light_color = couleur
	_lumiere.omni_range = rayon * portee_lumiere
	var matiere_onde: ShaderMaterial = _onde.get_surface_override_material(0)
	matiere_onde.set_shader_parameter(&"couleur", couleur)
	var matiere_souffle: ShaderMaterial = _souffle.get_surface_override_material(0)
	matiere_souffle.set_shader_parameter(&"couleur", couleur)


# Un éclat d'air brisé : un triangle pointu, transparent au milieu et clair
# sur les bords, comme un morceau de vitre qui prend la lumière.
static func _dessiner_un_eclat() -> ImageTexture:
	var n: int = TAILLE_IMAGE_ECLAT
	var image: Image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	var sommets: Array[Vector2] = [Vector2(0.12, 0.95), Vector2(0.9, 0.8), Vector2(0.42, 0.04)]
	for y: int in n:
		for x: int in n:
			var p: Vector2 = Vector2((x + 0.5) / n, (y + 0.5) / n)
			var distance_au_bord: float = 1.0
			var est_dedans: bool = true
			for i: int in 3:
				var a: Vector2 = sommets[i]
				var b: Vector2 = sommets[(i + 1) % 3]
				var arete: Vector2 = b - a
				var cote: float = arete.cross(p - a) / arete.length()
				if cote > 0.0:
					est_dedans = false
				distance_au_bord = minf(distance_au_bord, absf(cote))
			if not est_dedans:
				image.set_pixel(x, y, Color(1, 1, 1, 0))
				continue
			var clarte: float = 0.25 + 0.75 * exp(-distance_au_bord * 40.0)
			image.set_pixel(x, y, Color(1, 1, 1, clarte))
	return ImageTexture.create_from_image(image)

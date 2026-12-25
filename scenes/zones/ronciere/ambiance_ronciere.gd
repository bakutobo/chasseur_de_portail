extends Node3D
class_name AmbianceRonciere
## AmbianceRonciere : la lumière de l'arbre mort.
##
## - habille le décor (`MatieresRonciere`) ;
## - allume les lanternes des bûcherons, la sève et les champignons, là où
##   Blender (`ronciere.py`) a laissé des repères ;
## - règle la lumière du ciel : faible dans le tronc, vraie dehors, sur la
##   branche et dans le jardin. Le passage se fait en douceur, comme l'œil ;
## - fait flotter des spores dans le vide, et tomber des feuilles dehors ;
## - reverdit tout, sous les yeux du héros, quand le Jardinier tombe (`delivrer`).
##
## Trois couleurs, trois sens : l'ambre de la sève (l'arbre souffre), le jour
## pâle des fentes (la sortie), l'orange des lanternes (des gens sont passés).

const COULEUR_LANTERNE: Color = Color(1.0, 0.72, 0.42)
const FORCE_SEVE: float = 5.5
const COULEUR_SEVE: Color = Color(1.0, 0.5, 0.15)
const FEUILLE_SHADER: Shader = preload("res://scenes/zones/vertombre/feuille_qui_tombe.gdshader")
## La lumière du ciel et la brume : dans le tronc, puis dehors.
const CIEL_DEDANS: float = 0.8
const CIEL_DEHORS: float = 0.75
const BRUME_DEDANS: float = 0.012
const BRUME_DEHORS: float = 0.0015
const VOILE_DEDANS: float = 0.0034
const VOILE_DEHORS: float = 0.0016
## Le soleil : ses rayons se voient dans la poussière du tronc, pas dehors.
const RAYONS_DEDANS: float = 3.0
const RAYONS_DEHORS: float = 0.5
## Le soleil, avant puis après la mort du Jardinier : la fin de l'automne, puis l'or.
const SOLEIL_COULEUR: Array[Color] = [Color(1.0, 0.9, 0.76), Color(1.0, 0.86, 0.6)]
const SOLEIL_FORCE: Array[float] = [3.2, 3.9]
const DUREE_DE_LA_DELIVRANCE: float = 7.0
const VITESSE_DE_L_OEIL: float = 1.2
const SAUT_DE_CAMERA: float = 4.0
## Les spores : [centre, taille, nombre].
const SPORES: Array = [
	[Vector3(0, 9, -45), Vector3(38, 18, 38), 420],
	[Vector3(0, 26, -45), Vector3(38, 8, 38), 220],
	[Vector3(0, 3, -10), Vector3(7, 5, 22), 50],
]
const FEUILLES: Array = [
	[Vector3(0, 40, -45), Vector3(40, 14, 40), 160],
	[Vector3(42, 23, -55), Vector3(44, 14, 40), 160],
]

@export var decor: Node3D
@export var environnement: WorldEnvironment
@export var soleil: DirectionalLight3D

var _est_delivree: bool = false
var _dehors: float = 0.0
var _dernier_oeil: Vector3 = Vector3.ZERO
# Une faible lueur suit le héros : on voit toujours le sol et l'ennemi devant soi.
var _lueur_du_heros: OmniLight3D = null
var _seves: Array[OmniLight3D] = []
var _temps: float = 0.0


func _ready() -> void:
	MatieresRonciere.habiller(decor)
	_est_delivree = Vertombre.DONJON_A_LIBERER in Partie.donjons_liberes
	_changer_de_saison(1.0 if _est_delivree else 0.0)
	for repere: Node3D in decor.find_children("*_*", "Node3D", true, false):
		if repere is VisualInstance3D or repere is CollisionObject3D:
			continue
		var nom: String = repere.name
		if nom.begins_with("LanterneA"):
			_lampe(repere.global_position, COULEUR_LANTERNE, 4.5, 13.0)
		elif nom.begins_with("LueurSeve"):
			_seves.append(_lampe(repere.global_position, COULEUR_SEVE, FORCE_SEVE, 20.0))
		elif nom.begins_with("LueurChampignon"):
			_lampe(repere.global_position, MatieresRonciere.COULEUR_CHAMPIGNON, 1.0, 5.0)
	for fiche: Array in SPORES:
		_poser_les_spores(fiche[0], fiche[1], fiche[2])
	for fiche: Array in FEUILLES:
		_faire_tomber_les_feuilles(fiche[0], fiche[1], fiche[2])
	_lueur_du_heros = _lampe(Vector3.ZERO, Color(1.0, 0.84, 0.66), 1.0, 9.0)
	_lueur_du_heros.light_specular = 0.1
	_lueur_du_heros.light_volumetric_fog_energy = 0.0
	_lueur_du_heros.distance_fade_enabled = false
	_dehors = 1.0 if _est_dehors(_oeil()) else 0.0
	_regler()


func _process(delta: float) -> void:
	_temps += delta
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	_lueur_du_heros.visible = heros != null
	if heros != null:
		_lueur_du_heros.global_position = heros.global_position + Vector3.UP * 2.6
	for i: int in _seves.size():
		_seves[i].light_energy = FORCE_SEVE * (0.86 + 0.14 * sin(_temps * 0.9 + i * 1.9))
	var but: float = 1.0 if _est_dehors(_oeil()) else 0.0
	if not is_equal_approx(_dehors, but):
		# Un saut de caméra (cinématique, réveil) : l'œil n'a pas à s'habituer.
		var saut: bool = _oeil().distance_to(_dernier_oeil) > SAUT_DE_CAMERA
		_dehors = but if saut else move_toward(_dehors, but, delta * VITESSE_DE_L_OEIL)
		_regler()
	_dernier_oeil = _oeil()


## La forêt respire à nouveau : les feuilles et la mousse passent au vert, le soleil à l'or.
func delivrer() -> void:
	if _est_delivree:
		return
	_est_delivree = true
	create_tween().tween_method(_changer_de_saison, 0.0, 1.0, DUREE_DE_LA_DELIVRANCE).set_trans(Tween.TRANS_SINE)


func _changer_de_saison(part: float) -> void:
	MatieresVertombre.reverdir(part)
	soleil.light_color = SOLEIL_COULEUR[0].lerp(SOLEIL_COULEUR[1], part)
	soleil.light_energy = lerpf(SOLEIL_FORCE[0], SOLEIL_FORCE[1], part)


func _oeil() -> Vector3:
	var camera: Camera3D = get_viewport().get_camera_3d()
	return camera.global_position if camera != null else Vector3.ZERO


# Dehors : hors du tronc, ou au-dessus du plancher du jardin.
func _est_dehors(p: Vector3) -> bool:
	if p.y > Ronciere.HAUT_JARDIN + 0.5:
		return true
	return p.z < Ronciere.AXE.z + 30.0 and Vector2(p.x - Ronciere.AXE.x, p.z - Ronciere.AXE.z).length() > Ronciere.RAYON + 1.5 and p.y > 8.0


func _regler() -> void:
	var monde: Environment = environnement.environment
	var t: float = smoothstep(0.0, 1.0, _dehors)
	monde.ambient_light_energy = lerpf(CIEL_DEDANS, CIEL_DEHORS, t)
	monde.volumetric_fog_density = lerpf(BRUME_DEDANS, BRUME_DEHORS, t)
	monde.fog_density = lerpf(VOILE_DEDANS, VOILE_DEHORS, t)
	soleil.light_volumetric_fog_energy = lerpf(RAYONS_DEDANS, RAYONS_DEHORS, t)


func _lampe(p: Vector3, couleur: Color, force: float, portee: float) -> OmniLight3D:
	var lampe := OmniLight3D.new()
	lampe.light_color = couleur
	lampe.light_energy = force
	lampe.omni_range = portee
	lampe.omni_attenuation = 1.2
	lampe.light_specular = 0.5
	lampe.light_volumetric_fog_energy = 0.8
	lampe.distance_fade_enabled = true
	lampe.distance_fade_begin = 50.0
	lampe.distance_fade_length = 14.0
	add_child(lampe)
	lampe.global_position = p
	return lampe


func _nuage(centre: Vector3, taille: Vector3, nombre: int, duree: float, process: ParticleProcessMaterial, dessin: Mesh) -> void:
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = taille / 2.0
	var nuage := GPUParticles3D.new()
	nuage.amount = nombre
	nuage.lifetime = duree
	nuage.preprocess = duree
	nuage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nuage.visibility_aabb = AABB(-taille * 0.8, taille * 1.6)
	nuage.process_material = process
	nuage.draw_pass_1 = dessin
	add_child(nuage)
	nuage.global_position = centre


func _poser_les_spores(centre: Vector3, taille: Vector3, nombre: int) -> void:
	var process := ParticleProcessMaterial.new()
	process.spread = 180.0
	process.initial_velocity_min = 0.03
	process.initial_velocity_max = 0.14
	process.gravity = Vector3(0.0, 0.008, 0.0)
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.3
	process.scale_min = 0.5
	process.scale_max = 1.6
	var rampe := GradientTexture1D.new()
	rampe.gradient = Gradient.new()
	rampe.gradient.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	rampe.gradient.colors = PackedColorArray([Color(1.0, 0.75, 0.4, 0.0), Color(1.0, 0.75, 0.4, 0.4), Color(0.85, 0.9, 0.6, 0.35), Color(0.85, 0.9, 0.6, 0.0)])
	process.color_ramp = rampe
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = Flamme._texture_de_tache()
	var point := QuadMesh.new()
	point.size = Vector2.ONE * 0.03
	point.material = matiere
	_nuage(centre, taille, nombre, 14.0, process, point)


func _faire_tomber_les_feuilles(centre: Vector3, taille: Vector3, nombre: int) -> void:
	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.5, -1.0, -0.2)
	process.spread = 16.0
	process.initial_velocity_min = 0.7
	process.initial_velocity_max = 1.4
	process.gravity = Vector3.ZERO
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.7
	process.turbulence_noise_scale = 5.0
	process.scale_min = 0.6
	process.scale_max = 1.3
	var degrade := GradientTexture1D.new()
	degrade.gradient = Gradient.new()
	degrade.gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	degrade.gradient.colors = PackedColorArray(AmbianceVertombre.SAISONS["palette_des_feuilles"][0])
	process.color_initial_ramp = degrade
	var matiere := ShaderMaterial.new()
	matiere.shader = FEUILLE_SHADER
	var feuille := QuadMesh.new()
	feuille.size = Vector2(0.075, 0.12)
	feuille.material = matiere
	_nuage(centre, taille, nombre, 9.0, process, feuille)

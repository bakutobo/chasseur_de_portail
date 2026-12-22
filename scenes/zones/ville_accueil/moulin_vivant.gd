extends Node3D
class_name MoulinVivant
## MoulinVivant : la roue du moulin qui tourne, et l'eau qui la pousse.
##
## La pierre, le bois et les surfaces d'eau viennent du décor de Blender
## (`moulin()` dans `village_monuments.py`) : `RoueDuMoulin` (fabriquée autour
## de son axe), `EauGoulotte`, `EauCanal`, et deux repères, `AxeDeLaRoue` et
## `ChuteDuMoulin`. Ce nœud pose la roue sur son axe, la fait tourner, et
## ajoute la chute d'eau, son écume et son bruit.

const SHADER_CASCADE: Shader = preload("res://scenes/zones/ville_accueil/cascade.gdshader")
const SON_EAU: AudioStream = preload("res://assets/sons/elevenlabs/eau_fontaine_boucle.ogg")
## La roue : en radians par seconde. L'eau tombe du côté nord et la pousse.
const VITESSE_DE_LA_ROUE: float = 0.55
## La chute : sa largeur en haut et en bas, son élan, le niveau de l'eau en bas.
const LARGEUR_HAUT: float = 0.86
const LARGEUR_BAS: float = 1.15
const ELAN: float = 0.5
const NIVEAU_DE_L_EAU: float = 0.0
const NOMBRE_DE_GOUTTES: int = 90
const VOLUME_EAU: float = -2.0
const DISTANCE_DU_SON: float = 30.0

## Le décor du village.
@export var decor: Node3D

var _roue: Node3D = null


func _ready() -> void:
	var axe: Node3D = decor.find_child("AxeDeLaRoue", true, false) as Node3D
	var chute: Node3D = decor.find_child("ChuteDuMoulin", true, false) as Node3D
	_roue = decor.find_child("RoueDuMoulin", true, false) as Node3D
	if axe == null or chute == null or _roue == null:
		push_warning("MoulinVivant : il manque la roue ou ses repères dans le décor.")
		set_process(false)
		return
	_roue.global_position = axe.global_position
	var pied := Vector3(chute.global_position.x, NIVEAU_DE_L_EAU, chute.global_position.z + ELAN)
	_poser_l_eau(Vector2(pied.x, pied.z), axe.global_position)
	_ajouter_la_chute(chute.global_position, pied)
	_ajouter_l_ecume(pied)
	_ajouter_le_son(pied)


func _process(delta: float) -> void:
	_roue.rotate_x(VITESSE_DE_LA_ROUE * delta)


func _poser_l_eau(pied: Vector2, axe: Vector3) -> void:
	var chutes: Array[Vector4] = [Vector4(pied.x - 0.3, pied.y, 0.0, 1.0), Vector4(pied.x + 0.3, pied.y, 0.0, 1.0),
			Vector4(axe.x, axe.z + 0.9, 0.0, 0.6)]
	var eaux: Dictionary = {"EauCanal": MatieresVille.eau(chutes, 0.7), "EauGoulotte": MatieresVille.eau([], 0.7)}
	for nom: String in eaux:
		var surface: MeshInstance3D = decor.find_child(nom, true, false) as MeshInstance3D
		if surface != null:
			surface.set_surface_override_material(0, eaux[nom])
			surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# Une nappe d'eau courbe, de la goulotte au bassin.
func _ajouter_la_chute(haut: Vector3, pied: Vector3) -> void:
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	const RANGS: int = 12
	for i: int in RANGS + 1:
		var t: float = float(i) / RANGS
		var largeur: float = lerpf(LARGEUR_HAUT, LARGEUR_BAS, t) * 0.5
		# Une parabole : l'eau avance d'abord, puis tombe de plus en plus vite.
		var p := Vector3(haut.x, lerpf(haut.y, pied.y, t * t * 0.6 + t * 0.4), lerpf(haut.z, pied.z, t))
		for s: int in 2:
			outil.set_uv(Vector2(s, t))
			outil.set_normal(Vector3(0.0, 0.25, 1.0).normalized())
			outil.add_vertex(p + Vector3((s * 2 - 1) * largeur, 0.0, 0.0))
	for i: int in RANGS:
		for k: int in [0, 1, 2, 1, 3, 2]:
			outil.add_index(i * 2 + k)
	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER_CASCADE
	matiere.set_shader_parameter(&"bruit", MatieresVille.CARTE_BRUIT)
	var nappe := MeshInstance3D.new()
	nappe.name = "Chute"
	nappe.mesh = outil.commit()
	nappe.material_override = matiere
	nappe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(nappe)
	nappe.global_transform = Transform3D.IDENTITY


# L'écume et les embruns, là où l'eau tombe.
func _ajouter_l_ecume(pied: Vector3) -> void:
	var processus := ParticleProcessMaterial.new()
	processus.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	processus.emission_box_extents = Vector3(LARGEUR_BAS * 0.5, 0.02, 0.15)
	processus.direction = Vector3(0.0, 1.0, 0.4)
	processus.spread = 40.0
	processus.initial_velocity_min = 0.6
	processus.initial_velocity_max = 1.7
	processus.gravity = Vector3(0.0, -4.5, 0.0)
	processus.scale_min = 0.5
	processus.scale_max = 1.6
	var fond := Gradient.new()
	fond.colors = PackedColorArray([Color(0.9, 0.95, 0.97, 0.4), Color(0.9, 0.95, 0.97, 0.0)])
	var rampe := GradientTexture1D.new()
	rampe.gradient = fond
	processus.color_ramp = rampe
	var rond := Gradient.new()
	rond.colors = PackedColorArray([Color.WHITE, Color(1.0, 1.0, 1.0, 0.0)])
	var tache := GradientTexture2D.new()
	tache.gradient = rond
	tache.fill = GradientTexture2D.FILL_RADIAL
	tache.fill_from = Vector2(0.5, 0.5)
	tache.fill_to = Vector2(1.0, 0.5)
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = tache
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.billboard_keep_scale = true
	var carre := QuadMesh.new()
	carre.size = Vector2(0.22, 0.22)
	carre.material = matiere
	var ecume := GPUParticles3D.new()
	ecume.name = "Ecume"
	ecume.amount = NOMBRE_DE_GOUTTES
	ecume.lifetime = 0.7
	ecume.preprocess = 0.7
	ecume.process_material = processus
	ecume.draw_pass_1 = carre
	ecume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ecume.visibility_aabb = AABB(Vector3(-2.0, -1.0, -2.0), Vector3(4.0, 3.0, 4.0))
	add_child(ecume)
	ecume.global_position = pied + Vector3.UP * 0.05


func _ajouter_le_son(pied: Vector3) -> void:
	var son := AudioStreamPlayer3D.new()
	son.name = "BruitDeLaChute"
	son.stream = SON_EAU
	son.bus = &"Ambiances"
	son.volume_db = VOLUME_EAU
	son.pitch_scale = 0.8
	son.unit_size = 4.0
	son.max_distance = DISTANCE_DU_SON
	son.autoplay = true
	add_child(son)
	son.global_position = pied + Vector3.UP

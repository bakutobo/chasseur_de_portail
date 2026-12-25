extends AmbianceBrumefer
class_name AmbianceVertombre
## AmbianceVertombre : la lumière, les feux, la fumée et les feuilles qui tombent.
##
## Elle reprend les outils de Brumefer (lampes, fumée des cheminées, repères du
## décor) et les règle pour la forêt. Au lancement, elle :
## - habille le décor de ses vraies matières (`MatieresVertombre`) ;
## - allume les lanternes, le feu du foyer et la lueur du donjon ;
## - fait tomber les feuilles autour de la caméra.
##
## `regler` choisit la saison. Tout ce qui change entre les deux visages est dans
## le tableau `SAISONS` : le soleil, le ciel, la brume et les couleurs.

const FEUILLE_SHADER: Shader = preload("res://scenes/zones/vertombre/feuille_qui_tombe.gdshader")
const COULEUR_DU_DONJON: Color = Color(0.55, 0.85, 0.3)
const FUMEE_DE_BOIS: Color = Color(0.6, 0.58, 0.55, 0.26)
const DEMI_ZONE_DES_FEUILLES: Vector3 = Vector3(20.0, 10.0, 20.0)

## Pour chaque visage : [étouffée, délivrée].
const SAISONS: Dictionary = {
	"soleil_couleur": [Color(1.0, 0.85, 0.66), Color(1.0, 0.9, 0.7)],
	"soleil_force": [2.9, 3.4],
	"environnement": [
		{"fog_light_color": Color(0.6, 0.56, 0.5), "fog_density": 0.0034, "volumetric_fog_density": 0.006,
			"volumetric_fog_albedo": Color(0.86, 0.82, 0.76), "ambient_light_color": Color(0.6, 0.64, 0.72),
			"ambient_light_energy": 0.75, "adjustment_saturation": 0.92},
		{"fog_light_color": Color(0.7, 0.77, 0.68), "fog_density": 0.002, "volumetric_fog_density": 0.0035,
			"volumetric_fog_albedo": Color(0.95, 0.96, 0.8), "ambient_light_color": Color(0.7, 0.76, 0.72),
			"ambient_light_energy": 0.85, "adjustment_saturation": 1.05}],
	"ciel": [
		{"haut": Color(0.36, 0.42, 0.52), "horizon": Color(0.86, 0.7, 0.52), "nuage_clair": Color(1.0, 0.86, 0.68),
			"nuage_sombre": Color(0.5, 0.47, 0.5), "couverture": 0.62},
		{"haut": Color(0.2, 0.4, 0.68), "horizon": Color(0.84, 0.86, 0.72), "nuage_clair": Color(1.0, 0.97, 0.88),
			"nuage_sombre": Color(0.6, 0.65, 0.72), "couverture": 0.4}],
	"feuilles": [420, 110],
	"palette_des_feuilles": [
		[Color(0.55, 0.16, 0.04), Color(0.8, 0.36, 0.06), Color(0.9, 0.62, 0.16)],
		[Color(0.42, 0.55, 0.14), Color(0.8, 0.76, 0.3), Color(0.98, 0.9, 0.62)]],
}

var _feuilles: GPUParticles3D = null
var _foyer: Flamme = null


func _ready() -> void:
	MatieresVertombre.habiller(decor)
	for lanterne: Node3D in _reperes("*LanterneA_*"):
		_lampe(lanterne, COULEUR_LANTERNE, 2.2, 9.0)
	for conduit: Node3D in _reperes("Cheminee_*"):
		_fumee(conduit, FUMEE_DE_BOIS, 1.0, false)
	_foyer = Flamme.creer(Flamme.Sorte.CHEMINEE)
	_foyer.couleur = COULEUR_BRASERO
	add_child(_foyer)
	_foyer.global_position = _reperes("FeuDuFoyer")[0].global_position
	_eclairer_le_donjon()


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null and _feuilles != null:
		_feuilles.global_position = camera.global_position - camera.global_basis.z * DEMI_ZONE_DES_FEUILLES.z * 0.7 + Vector3.UP * 3.0


## La ville étouffée, en automne (faux), ou délivrée, verte et dorée (vrai).
func regler(est_delivree: bool) -> void:
	var i: int = 1 if est_delivree else 0
	MatieresVertombre.reverdir(1.0 if est_delivree else 0.0)
	soleil.light_color = SAISONS["soleil_couleur"][i]
	soleil.light_energy = SAISONS["soleil_force"][i]
	var monde: Environment = environnement.environment
	for reglage: String in SAISONS["environnement"][i]:
		monde.set(reglage, SAISONS["environnement"][i][reglage])
	var ciel: ShaderMaterial = monde.sky.sky_material as ShaderMaterial
	for reglage: String in SAISONS["ciel"][i]:
		ciel.set_shader_parameter(reglage, SAISONS["ciel"][i][reglage])
	# Le vieux foyer de la clairière ne brûle plus : il se rallume à la victoire.
	if not est_delivree:
		_foyer.queue_free()
	_faire_tomber_les_feuilles(SAISONS["feuilles"][i], SAISONS["palette_des_feuilles"][i])


# Au fond de la bouche de la Roncière, une lueur verte et malade.
func _eclairer_le_donjon() -> void:
	var repere: Node3D = _reperes("LueurDuDonjon")[0]
	var lueur := OmniLight3D.new()
	lueur.light_color = COULEUR_DU_DONJON
	lueur.light_energy = 1.6
	lueur.omni_range = 9.0
	lueur.light_volumetric_fog_energy = 1.0
	lueur.distance_fade_enabled = true
	lueur.distance_fade_begin = 80.0
	add_child(lueur)
	lueur.global_position = repere.global_position


# Les feuilles naissent dans une grande boîte autour de la caméra, et tombent en
# tournoyant (voir `feuille_qui_tombe.gdshader`).
func _faire_tomber_les_feuilles(nombre: int, palette: Array) -> void:
	var processus := ParticleProcessMaterial.new()
	processus.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	processus.emission_box_extents = DEMI_ZONE_DES_FEUILLES
	processus.direction = Vector3(VENT.x * 1.6, -1.0, VENT.z * 1.6)
	processus.spread = 16.0
	processus.initial_velocity_min = 0.7
	processus.initial_velocity_max = 1.4
	processus.gravity = Vector3.ZERO
	processus.turbulence_enabled = true
	processus.turbulence_noise_strength = 0.7
	processus.turbulence_noise_scale = 5.0
	processus.turbulence_influence_min = 0.04
	processus.turbulence_influence_max = 0.14
	processus.scale_min = 0.6
	processus.scale_max = 1.3
	var degrade := Gradient.new()
	degrade.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	degrade.colors = PackedColorArray(palette)
	var couleurs := GradientTexture1D.new()
	couleurs.gradient = degrade
	processus.color_initial_ramp = couleurs
	var feuille := QuadMesh.new()
	feuille.size = Vector2(0.075, 0.12)
	var matiere := ShaderMaterial.new()
	matiere.shader = FEUILLE_SHADER
	feuille.material = matiere
	_feuilles = GPUParticles3D.new()
	_feuilles.name = "FeuillesQuiTombent"
	_feuilles.amount = nombre
	_feuilles.lifetime = 11.0
	_feuilles.preprocess = 11.0
	_feuilles.process_material = processus
	_feuilles.draw_pass_1 = feuille
	_feuilles.local_coords = false
	_feuilles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_feuilles.visibility_aabb = AABB(-DEMI_ZONE_DES_FEUILLES * 1.7, DEMI_ZONE_DES_FEUILLES * 3.4)
	add_child(_feuilles)

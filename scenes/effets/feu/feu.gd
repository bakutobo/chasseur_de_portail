extends RefCounted
class_name Feu
## Feu : les morceaux communs à tous les feux du Fruit de Braise (langues de
## feu, braises, fumée, lumière). Rien que des fonctions : chaque effet du
## dossier (`brulure.gd`, `feu_au_sol.gd`, `lame_ardente.gd`,
## `explosion_de_feu.gd`) s'en sert pour se fabriquer.
##
## Les torches et les cheminées, elles, sont dans `scenes/effets/flamme/`.

const SHADER_FEU: Shader = preload("res://scenes/effets/feu/feu.gdshader")
const SHADER_FUMEE: Shader = preload("res://scenes/effets/feu/fumee.gdshader")
const COULEUR_LUMIERE: Color = Color(1.0, 0.5, 0.2)
const TAILLE_DU_BRUIT: int = 128

# Le même bruit pour tous les feux.
static var _bruit: ImageTexture = null


## Le bruit qui déchire les flammes. On l'appelle une première fois quand le
## héros mange le fruit : il est prêt quand le premier feu s'allume.
static func bruit() -> ImageTexture:
	if _bruit == null:
		var source := FastNoiseLite.new()
		source.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		source.frequency = 0.03
		source.fractal_octaves = 4
		var image: Image = source.get_seamless_image(TAILLE_DU_BRUIT, TAILLE_DU_BRUIT)
		image.generate_mipmaps()
		_bruit = ImageTexture.create_from_image(image)
	return _bruit


## Des langues de feu. `rayon` : la largeur du foyer ; `montee` : la vitesse
## des flammes, en mètres par seconde.
static func langues(nombre: int, duree: float, taille: Vector2, rayon: float, montee: float,
		force: float = 2.2) -> GPUParticles3D:
	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER_FEU
	matiere.set_shader_parameter(&"bruit", bruit())
	matiere.set_shader_parameter(&"force", force)
	var feu: GPUParticles3D = _particules(nombre, duree, taille, matiere)
	var mouvement: ParticleProcessMaterial = feu.process_material
	mouvement.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mouvement.emission_sphere_radius = rayon
	mouvement.direction = Vector3.UP
	mouvement.spread = 12.0
	mouvement.initial_velocity_min = montee * 0.6
	mouvement.initial_velocity_max = montee * 1.2
	mouvement.gravity = Vector3.UP * montee
	mouvement.angle_min = -14.0
	mouvement.angle_max = 14.0
	mouvement.scale_min = 0.65
	mouvement.scale_max = 1.25
	mouvement.scale_curve = courbe([Vector2(0.0, 0.45), Vector2(0.3, 1.0), Vector2(1.0, 0.55)])
	mouvement.color_ramp = _apparition()
	return feu


## Des braises qui s'envolent en tournoyant.
static func braises(nombre: int, duree: float, rayon: float, montee: float,
		taille: float = 0.03) -> GPUParticles3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.vertex_color_use_as_albedo = true
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.albedo_texture = Flamme._texture_de_tache()
	var grains: GPUParticles3D = _particules(nombre, duree, Vector2.ONE * taille, matiere)
	var mouvement: ParticleProcessMaterial = grains.process_material
	mouvement.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mouvement.emission_sphere_radius = rayon
	mouvement.direction = Vector3.UP
	mouvement.spread = 35.0
	mouvement.initial_velocity_min = montee * 0.5
	mouvement.initial_velocity_max = montee * 1.4
	mouvement.gravity = Vector3.UP * 0.4
	mouvement.turbulence_enabled = true
	mouvement.turbulence_noise_strength = 1.2
	mouvement.turbulence_noise_scale = 1.6
	mouvement.scale_min = 0.5
	mouvement.scale_max = 1.2
	var rampe := GradientTexture1D.new()
	rampe.gradient = Gradient.new()
	rampe.gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	rampe.gradient.colors = PackedColorArray([Color(1.0, 0.78, 0.4, 1.0),
			Color(1.0, 0.36, 0.08, 0.9), Color(0.6, 0.08, 0.02, 0.0)])
	mouvement.color_ramp = rampe
	return grains


## De la fumée sombre qui monte et s'étale.
static func fumee(nombre: int, duree: float, taille: float, rayon: float, montee: float,
		opacite: float = 0.45) -> GPUParticles3D:
	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER_FUMEE
	matiere.set_shader_parameter(&"bruit", bruit())
	matiere.set_shader_parameter(&"opacite", opacite)
	matiere.render_priority = -1        # Derrière les flammes.
	var nuage: GPUParticles3D = _particules(nombre, duree, Vector2.ONE * taille, matiere)
	var mouvement: ParticleProcessMaterial = nuage.process_material
	mouvement.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mouvement.emission_sphere_radius = rayon
	mouvement.direction = Vector3.UP
	mouvement.spread = 25.0
	mouvement.initial_velocity_min = montee * 0.6
	mouvement.initial_velocity_max = montee * 1.3
	mouvement.gravity = Vector3.UP * 0.3
	mouvement.angle_min = -180.0
	mouvement.angle_max = 180.0
	mouvement.scale_min = 0.7
	mouvement.scale_max = 1.3
	mouvement.scale_curve = courbe([Vector2(0.0, 0.4), Vector2(1.0, 1.0)])
	return nuage


## Une lumière de feu, sans ombre (elle ne coûte presque rien).
static func lumiere(force: float, portee: float) -> OmniLight3D:
	var lampe := OmniLight3D.new()
	lampe.light_color = COULEUR_LUMIERE
	lampe.light_energy = force
	lampe.omni_range = portee
	lampe.omni_attenuation = 1.3
	return lampe


## Le vacillement d'un feu : un nombre autour de 1, qui change avec le temps.
static func vacillement(decalage: float) -> float:
	var t: float = Time.get_ticks_msec() / 1000.0 * 9.0 + decalage
	return 1.0 + 0.2 * (sin(t) * 0.5 + sin(t * 2.3 + 1.7) * 0.3 + sin(t * 5.1 + 0.4) * 0.2)


## Une courbe qui passe par ces points (le temps en x, la valeur en y).
static func courbe(points: Array[Vector2]) -> CurveTexture:
	var trace := Curve.new()
	for point: Vector2 in points:
		trace.add_point(point)
	var texture := CurveTexture.new()
	texture.curve = trace
	return texture


static func _particules(nombre: int, duree: float, taille: Vector2, matiere: Material) -> GPUParticles3D:
	var particules := GPUParticles3D.new()
	particules.amount = nombre
	particules.lifetime = duree
	particules.local_coords = false
	particules.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	particules.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 8, 8))
	particules.process_material = ParticleProcessMaterial.new()
	var carre := QuadMesh.new()
	carre.size = taille
	carre.material = matiere
	particules.draw_pass_1 = carre
	return particules


# Une langue de feu ne surgit pas d'un coup : elle s'allume en un instant.
static func _apparition() -> GradientTexture1D:
	var rampe := GradientTexture1D.new()
	rampe.gradient = Gradient.new()
	rampe.gradient.offsets = PackedFloat32Array([0.0, 0.12, 0.6, 1.0])
	rampe.gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.75),
			Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	return rampe

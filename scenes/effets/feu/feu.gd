extends RefCounted
class_name Feu
## Feu : les morceaux communs à tous les feux du Fruit de Braise (flammes,
## boules de feu, étincelles, braises, lumière). Rien que des fonctions :
## chaque effet du dossier (`brulure.gd`, `feu_au_sol.gd`, `lame_ardente.gd`,
## `explosion_de_feu.gd`) s'en sert pour se fabriquer.
##
## Les torches et les cheminées, elles, sont dans `scenes/effets/flamme/`.

const SHADER_PLANCHE: Shader = preload("res://scenes/effets/feu/planche_de_feu.gdshader")
## Deux petits films de 64 images : un feu qui brûle, une boule de feu.
const FILM_DES_FLAMMES: String = "res://assets/textures/feu/flammes.png"
const FILM_DE_L_EXPLOSION: String = "res://assets/textures/feu/explosion.png"
const COULEUR_LUMIERE: Color = Color(1.0, 0.5, 0.2)
const TAILLE_DU_BRUIT: int = 128

const DUREE_DU_PRECHAUFFAGE: float = 0.5

# Les films déjà lus : on ne les relit pas sur le disque au premier feu.
static var _films: Dictionary = {}
# Le même bruit pour tous les feux.
static var _bruit: ImageTexture = null


## Lit les films et calcule le bruit. On l'appelle quand le héros mange le
## fruit : tout est prêt quand le premier feu s'allume.
static func preparer() -> void:
	bruit()
	for chemin: String in [FILM_DES_FLAMMES, FILM_DE_L_EXPLOSION]:
		_film(chemin)


## Dessine une fois chaque sorte de feu, minuscule, devant la caméra. La carte
## graphique prépare ses programmes maintenant (voir `Prechauffage`), et pas au
## premier Brasier, où l'image se figerait un instant.
static func prechauffer(camera: Camera3D) -> void:
	if camera == null:
		return
	var essai := Node3D.new()
	camera.add_child(essai)
	essai.position = Vector3.FORWARD * 1.5
	var sortes: Array[GPUParticles3D] = [flammes(2, 0.2, Vector2.ONE * 0.004, 0.001),
			boules(2, 0.2, 0.004), braises(2, 0.2, 0.001, 0.01, 0.004), etincelles(2, 0.2, 0.01)]
	for particules: GPUParticles3D in sortes:
		particules.explosiveness = 1.0
		essai.add_child(particules)
	(sortes[3].draw_pass_1 as QuadMesh).size = Vector2.ONE * 0.002
	# Une fausse lame : le métal rouge est posé par-dessus une autre matière.
	var lame := MeshInstance3D.new()
	var boite := BoxMesh.new()
	boite.size = Vector3.ONE * 0.003
	lame.mesh = boite
	lame.material_override = StandardMaterial3D.new()
	var rouge := ShaderMaterial.new()
	rouge.shader = LameArdente.SHADER
	rouge.set_shader_parameter(&"bruit", bruit())
	lame.material_overlay = rouge
	essai.add_child(lame)
	var sol: SolEmbrase = SolEmbrase.poser(essai, essai.global_position, 0.002, DUREE_DU_PRECHAUFFAGE)
	sol.scale = Vector3.ONE * 0.004
	essai.get_tree().create_timer(DUREE_DU_PRECHAUFFAGE).timeout.connect(essai.queue_free)


static func _film(chemin: String) -> Texture2D:
	if not _films.has(chemin):
		_films[chemin] = load(chemin)
	return _films[chemin]


## Le bruit qui dessine les veines du sol brûlé et la chaleur de la lame.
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


## De vraies flammes, debout : chaque particule joue le film du feu. `taille` :
## largeur et hauteur d'une flamme, qui pousse à partir du sol. `fumee_du_feu` :
## la fumée noire qu'elle porte (0 = aucune). `pied_efface` : pour un feu
## qui n'est pas posé au sol, la part du bas qui s'efface en douceur.
static func flammes(nombre: int, duree: float, taille: Vector2, rayon: float,
		force: float = 1.6, fumee_du_feu: float = 0.7, pied_efface: float = 0.0) -> GPUParticles3D:
	var matiere: ShaderMaterial = _matiere_du_film(FILM_DES_FLAMMES, force)
	matiere.set_shader_parameter(&"fumee", fumee_du_feu)
	matiere.set_shader_parameter(&"pied_efface", pied_efface)
	var feu: GPUParticles3D = _particules(nombre, duree, taille, matiere)
	(feu.draw_pass_1 as QuadMesh).center_offset = Vector3.UP * taille.y * 0.44
	var mouvement: ParticleProcessMaterial = feu.process_material
	mouvement.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	mouvement.emission_sphere_radius = rayon
	mouvement.direction = Vector3.UP
	mouvement.initial_velocity_min = 0.05
	mouvement.initial_velocity_max = 0.25
	mouvement.gravity = Vector3.ZERO
	mouvement.angle_min = -7.0
	mouvement.angle_max = 7.0
	mouvement.scale_min = 0.65
	mouvement.scale_max = 1.2
	mouvement.scale_curve = courbe([Vector2(0.0, 0.35), Vector2(0.2, 1.0), Vector2(1.0, 0.8)])
	mouvement.color_ramp = _apparition_du_film()
	return feu


## Des boules de feu qui éclatent, noircissent et finissent en fumée. Avec
## `premiere_image` à 26 ou plus, il ne reste que la fumée.
static func boules(nombre: int, duree: float, taille: float, force: float = 1.6,
		premiere_image: float = 2.0) -> GPUParticles3D:
	var matiere: ShaderMaterial = _matiere_du_film(FILM_DE_L_EXPLOSION, force)
	matiere.set_shader_parameter(&"en_boucle", false)
	matiere.set_shader_parameter(&"debout", false)
	matiere.set_shader_parameter(&"premiere_image", premiere_image)
	var feu: GPUParticles3D = _particules(nombre, duree, Vector2.ONE * taille, matiere)
	var mouvement: ParticleProcessMaterial = feu.process_material
	mouvement.angle_min = -40.0
	mouvement.angle_max = 40.0
	mouvement.scale_min = 0.7
	mouvement.scale_max = 1.25
	mouvement.scale_curve = courbe([Vector2(0.0, 0.55), Vector2(0.25, 1.0), Vector2(1.0, 1.5)])
	mouvement.color_ramp = _disparition()
	return feu


## Pour les grands feux : ils s'effacent quand la caméra est tout près, pour ne
## jamais boucher l'écran du joueur.
static func effacer_pres_de_la_camera(feu: GPUParticles3D) -> void:
	var matiere: ShaderMaterial = (feu.draw_pass_1 as QuadMesh).material
	matiere.set_shader_parameter(&"camera_pres", 1.8)
	matiere.set_shader_parameter(&"camera_loin", 4.2)


## Des étincelles : de fins traits de feu, étirés dans le sens où ils volent.
static func etincelles(nombre: int, duree: float, vitesse: float) -> GPUParticles3D:
	var grains: GPUParticles3D = braises(nombre, duree, 0.3, vitesse)
	grains.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var trait_de_feu: QuadMesh = grains.draw_pass_1
	trait_de_feu.size = Vector2(0.022, 0.2)
	(trait_de_feu.material as StandardMaterial3D).billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	(trait_de_feu.material as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	var envol: ParticleProcessMaterial = grains.process_material
	envol.spread = 65.0
	envol.gravity = Vector3.DOWN * 5.0
	envol.damping_min = 0.5
	envol.damping_max = 2.0
	return grains


static func _matiere_du_film(film: String, force: float) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER_PLANCHE
	matiere.set_shader_parameter(&"planche", _film(film))
	matiere.set_shader_parameter(&"force", force)
	return matiere


# La vie d'une flamme : elle prend vite, puis se déchire (l'alpha est lu par
# `planche_de_feu.gdshader`).
static func _apparition_du_film() -> GradientTexture1D:
	return _rampe_de_vie([0.0, 0.18, 0.6, 1.0], [0.0, 1.0, 0.85, 0.0])


static func _disparition() -> GradientTexture1D:
	return _rampe_de_vie([0.0, 0.5, 1.0], [1.0, 0.9, 0.0])


static func _rampe_de_vie(moments: Array[float], vies: Array[float]) -> GradientTexture1D:
	var rampe := GradientTexture1D.new()
	rampe.gradient = Gradient.new()
	rampe.gradient.offsets = PackedFloat32Array(moments)
	var couleurs := PackedColorArray()
	for vie: float in vies:
		couleurs.append(Color(1, 1, 1, vie))
	rampe.gradient.colors = couleurs
	return rampe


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

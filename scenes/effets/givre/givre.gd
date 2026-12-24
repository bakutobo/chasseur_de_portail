extends RefCounted
class_name Givre
## Givre : les morceaux communs à tous les effets du Fruit de Givre (matières,
## brume froide, flocons, éclats, lumière). Rien que des fonctions : chaque
## effet du dossier (`cristaux.gd`, `sol_gele.gd`, `gel.gd`,
## `lance_de_glace.gd`, `mur_de_glace.gd`, `grand_froid.gd`) s'en sert.
##
## Même idée que `Feu`, pour la glace. Le dessin commun est fabriqué par
## `assets/textures/givre/sources/givre.py`.

const DESSIN: Texture2D = preload("res://assets/textures/givre/givre.png")
const SHADER_GLACE: Shader = preload("res://scenes/effets/givre/glace.gdshader")
const SHADER_ECLAT: Shader = preload("res://scenes/effets/givre/eclat_de_glace.gdshader")
const COULEUR_LUMIERE: Color = Color(0.55, 0.85, 1.0)
const COULEUR_BRUME: Color = Color(0.40, 0.50, 0.56)
## La fumée de l'explosion de feu, sans le feu : les dernières images du film.
const PREMIERE_IMAGE_DE_FUMEE: float = 30.0
const DUREE_DU_PRECHAUFFAGE: float = 0.5

static var _glace: ShaderMaterial = null
static var _forme_d_un_eclat: ArrayMesh = null


## Fabrique tout ce qui est long à fabriquer. On l'appelle quand le héros mange
## le fruit : le premier coup de froid ne ralentit pas le jeu.
static func preparer() -> void:
	Feu.preparer()
	matiere_de_glace()
	_forme_de_l_eclat()
	Cristaux.preparer()


## Dessine une fois chaque sorte de glace, minuscule, devant la caméra (voir
## `Feu.prechauffer`).
static func prechauffer(camera: Camera3D) -> void:
	if camera == null:
		return
	var essai := Node3D.new()
	camera.add_child(essai)
	essai.position = Vector3.FORWARD * 1.8
	for particules: GPUParticles3D in [brume(2, 0.2, 0.004), flocons(2, 0.2, 0.001, 0.004), eclats(2, 0.2, 0.01, 0.004)]:
		particules.explosiveness = 1.0
		essai.add_child(particules)
	var glace := MeshInstance3D.new()
	glace.mesh = Cristaux.forme(Cristaux.PIED)
	glace.material_override = matiere_de_glace()
	glace.scale = Vector3.ONE * 0.004
	essai.add_child(glace)
	var corps := MeshInstance3D.new()
	var boite := BoxMesh.new()
	boite.size = Vector3.ONE * 0.003
	corps.mesh = boite
	corps.material_override = StandardMaterial3D.new()
	corps.material_overlay = Gel.nouvelle_matiere()
	essai.add_child(corps)
	var sol: SolGele = SolGele.poser(essai, essai.global_position, 0.002, DUREE_DU_PRECHAUFFAGE)
	sol.scale = Vector3.ONE * 0.004
	essai.get_tree().create_timer(DUREE_DU_PRECHAUFFAGE).timeout.connect(essai.queue_free)


## La matière de tous les cristaux.
static func matiere_de_glace() -> ShaderMaterial:
	if _glace == null:
		_glace = ShaderMaterial.new()
		_glace.shader = SHADER_GLACE
		_glace.set_shader_parameter(&"dessin", DESSIN)
	return _glace


## La même glace, pour un petit objet qu'on regarde de près : elle reste
## entière devant la caméra.
static func matiere_de_glace_d_un_objet() -> ShaderMaterial:
	var glace: ShaderMaterial = matiere_de_glace().duplicate()
	glace.set_shader_parameter(&"camera_pres", 0.1)
	glace.set_shader_parameter(&"camera_loin", 0.2)
	return glace


## Une brume froide, qui roule au ras du sol et s'étale.
static func brume(nombre: int, duree: float, taille: float, opacite: float = 0.55) -> GPUParticles3D:
	var nuage: GPUParticles3D = Feu.boules(nombre, duree, taille, 0.0, PREMIERE_IMAGE_DE_FUMEE)
	var matiere: ShaderMaterial = (nuage.draw_pass_1 as QuadMesh).material
	matiere.set_shader_parameter(&"couleur_fumee", COULEUR_BRUME)
	matiere.set_shader_parameter(&"fumee", opacite)
	matiere.set_shader_parameter(&"rond", 1.0)
	matiere.set_shader_parameter(&"fondu", 0.7)
	matiere.set_shader_parameter(&"camera_pres", 1.2)
	matiere.set_shader_parameter(&"camera_loin", 3.2)
	var mouvement: ParticleProcessMaterial = nuage.process_material
	mouvement.gravity = Vector3.DOWN * 0.15
	mouvement.color_ramp = Feu._rampe_de_vie([0.0, 0.15, 0.5, 1.0], [0.0, 0.9, 0.7, 0.0])
	return nuage


## Des flocons qui tournoient et retombent.
static func flocons(nombre: int, duree: float, rayon: float, taille: float = 0.03) -> GPUParticles3D:
	var neige: GPUParticles3D = Feu.braises(nombre, duree, rayon, 0.6, taille)
	var mouvement: ParticleProcessMaterial = neige.process_material
	mouvement.gravity = Vector3.DOWN * 0.7
	mouvement.spread = 120.0
	mouvement.turbulence_noise_strength = 0.8
	var rampe := GradientTexture1D.new()
	rampe.gradient = Gradient.new()
	rampe.gradient.offsets = PackedFloat32Array([0.0, 0.15, 0.7, 1.0])
	rampe.gradient.colors = PackedColorArray([Color(0.8, 0.95, 1.0, 0.0), Color(0.8, 0.95, 1.0, 0.8),
			Color(0.6, 0.85, 1.0, 0.5), Color(0.5, 0.8, 1.0, 0.0)])
	mouvement.color_ramp = rampe
	return neige


## Des morceaux de glace qui sautent et retombent en tournant.
static func eclats(nombre: int, duree: float, vitesse: float, taille: float = 0.11) -> GPUParticles3D:
	var morceaux: GPUParticles3D = Feu._particules(nombre, duree, Vector2.ONE, null)
	morceaux.draw_pass_1 = _forme_de_l_eclat()
	var envol: ParticleProcessMaterial = morceaux.process_material
	envol.direction = Vector3.UP
	envol.spread = 80.0
	envol.initial_velocity_min = vitesse * 0.35
	envol.initial_velocity_max = vitesse
	envol.gravity = Vector3.DOWN * 13.0
	envol.damping_min = 0.4
	envol.damping_max = 1.6
	envol.scale_min = taille * 0.25
	envol.scale_max = taille
	envol.scale_curve = Feu.courbe([Vector2(0.0, 1.0), Vector2(0.7, 0.9), Vector2(1.0, 0.2)])
	envol.color_ramp = Feu._rampe_de_vie([0.0, 0.75, 1.0], [1.0, 1.0, 0.0])
	return morceaux


## Une lumière froide, sans ombre.
static func lumiere(force: float, portee: float) -> OmniLight3D:
	var lampe: OmniLight3D = Feu.lumiere(force, portee)
	lampe.light_color = COULEUR_LUMIERE
	return lampe


## La glace qui casse : des morceaux, de la poudre, un souffle froid.
## `etendue` : la moitié de la taille de ce qui casse. `elan` : vers où ça part.
static func casser(parent: Node, centre: Vector3, etendue: Vector3, nombre: int,
		elan: Vector3 = Vector3.ZERO, taille: float = 0.13) -> void:
	var scene := Node3D.new()
	parent.add_child(scene)
	scene.global_position = centre
	var morceaux: GPUParticles3D = eclats(nombre, 1.1, 5.0, taille)
	var poudre: GPUParticles3D = flocons(nombre, 1.2, etendue.length() * 0.6, 0.035)
	var souffle: GPUParticles3D = brume(clampi(nombre / 9, 3, 12), 1.1, etendue.length() * 1.1, 0.4)
	for particules: GPUParticles3D in [morceaux, poudre, souffle]:
		var envol: ParticleProcessMaterial = particules.process_material
		envol.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		envol.emission_box_extents = etendue
		if not elan.is_zero_approx():
			envol.direction = (elan.normalized() + Vector3.UP * 0.25).normalized()
			envol.spread = 28.0
			envol.initial_velocity_min = elan.length() * 0.35
			envol.initial_velocity_max = elan.length()
		un_seul_coup(scene, particules, 0.04)
	var eclair: OmniLight3D = lumiere(1.6, etendue.length() * 2.5 + 2.0)
	scene.add_child(eclair)
	scene.create_tween().tween_property(eclair, "light_energy", 0.0, 0.35)
	scene.get_tree().create_timer(1.8).timeout.connect(scene.queue_free)


## `etalement` : 0 = tout part à la fois, 1 = étalé sur toute la durée.
static func un_seul_coup(parent: Node3D, particules: GPUParticles3D, etalement: float) -> void:
	particules.one_shot = true
	particules.explosiveness = 1.0 - etalement
	particules.visibility_aabb = AABB(Vector3(-13, -3, -13), Vector3(26, 14, 26))
	parent.add_child(particules)
	particules.emitting = true


# Un morceau : une petite pointe de travers, à facettes.
static func _forme_de_l_eclat() -> ArrayMesh:
	if _forme_d_un_eclat != null:
		return _forme_d_un_eclat
	var points: Array[Vector3] = [Vector3(-0.32, -0.2, 0.1), Vector3(0.3, -0.26, -0.06),
			Vector3(0.05, 0.3, -0.2), Vector3(0.02, 0.05, 0.62), Vector3(-0.05, -0.08, -0.5)]
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in [[0, 1, 3], [1, 2, 3], [2, 0, 3], [1, 0, 4], [2, 1, 4], [0, 2, 4]]:
		var a: Vector3 = points[face[0]]
		var b: Vector3 = points[face[1]]
		var c: Vector3 = points[face[2]]
		outil.set_normal((c - a).cross(b - a).normalized())
		for point: Vector3 in [a, b, c]:
			outil.add_vertex(point)
	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER_ECLAT
	outil.set_material(matiere)
	_forme_d_un_eclat = outil.commit()
	return _forme_d_un_eclat

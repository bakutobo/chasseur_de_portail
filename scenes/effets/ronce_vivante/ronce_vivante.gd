extends RefCounted
class_name RonceVivante
## RonceVivante : les morceaux communs à tous les effets du Fruit de Ronce
## (matières du bois, terre qui saute, échardes, feuilles, sève). Rien que des
## fonctions : chaque effet du dossier s'en sert.
##
## Même idée que `Feu` et `Givre`. Les photos d'écorce, de terre et de feuilles
## sont celles de Vertombre, la ville de la forêt d'où vient le fruit.

const SHADER_BOIS: Shader = preload("res://scenes/effets/ronce_vivante/bois_vivant.gdshader")
const SHADER_FEUILLES: Shader = preload("res://scenes/effets/ronce_vivante/feuilles_vivantes.gdshader")
const DOSSIER: String = "res://assets/textures/vertombre/"
const BRUIT: Texture2D = preload("res://assets/textures/ville/bruit.png")
const COULEUR_SEVE: Color = Color(1.0, 0.16, 0.13)
## Plus chaude que la sève : le bois qu'elle éclaire garde sa couleur.
const COULEUR_LUMIERE: Color = Color(1.0, 0.62, 0.45)
const COULEUR_POUSSIERE: Color = Color(0.17, 0.135, 0.105)
const COULEUR_BOIS: Color = Color(0.11, 0.075, 0.06)
const COULEUR_TERRE: Color = Color(0.085, 0.06, 0.042)
const COULEUR_FEUILLE: Color = Color(0.36, 0.045, 0.05)
const PREMIERE_IMAGE_DE_FUMEE: float = 30.0
const DUREE_DU_PRECHAUFFAGE: float = 0.5

static var _matieres: Dictionary = {}
static var _morceaux: Dictionary = {}


## Fabrique tout ce qui est long à fabriquer, quand le héros mange le fruit.
static func preparer() -> void:
	Feu.preparer()
	BoisVivant.preparer()
	for sorte: String in ["motte", "echarde", "feuille"]:
		_forme_du_morceau(sorte)


## Dessine une fois chaque sorte de chose, minuscule, devant la caméra (voir
## `Feu.prechauffer`) : la première attaque ne fige pas l'image.
static func prechauffer(camera: Camera3D) -> void:
	if camera == null:
		return
	var essai := Node3D.new()
	camera.add_child(essai)
	essai.position = Vector3.FORWARD * 2.8
	for particules: GPUParticles3D in [poussiere(2, 0.2, 0.004), morceaux("motte", 2, 0.2, 0.01, 0.004),
			morceaux("feuille", 2, 0.2, 0.01, 0.004), gouttes(2, 0.2, 0.001, 0.004)]:
		particules.explosiveness = 1.0
		essai.add_child(particules)
	var bois: BoisVivant = BoisVivant.planter(essai, essai.global_position, BoisVivant.ARBRE)
	bois.scale = Vector3.ONE * 0.0015
	bois.regler(1.0, &"pousse")
	var filet: FiletDeSeve = FiletDeSeve.couler(essai, essai.global_position, null, 0.3)
	filet.scale = Vector3.ONE * 0.002
	var sol: TerreFendue = TerreFendue.poser(essai, essai.global_position, 0.002, DUREE_DU_PRECHAUFFAGE)
	sol.scale = Vector3.ONE * 0.004
	essai.get_tree().create_timer(DUREE_DU_PRECHAUFFAGE).timeout.connect(essai.queue_free)


## La matière d'une partie du modèle : « bois », « feuilles » ou « terre ».
static func matiere(sorte: String) -> ShaderMaterial:
	if _matieres.has(sorte):
		return _matieres[sorte]
	var faite := ShaderMaterial.new()
	if sorte == "feuilles":
		faite.shader = SHADER_FEUILLES
		faite.set_shader_parameter(&"dessin", load(DOSSIER + "rameaux.png"))
	else:
		var est_du_bois: bool = sorte == "bois"
		var photo: String = DOSSIER + ("ecorce_morte" if est_du_bois else "humus")
		faite.shader = SHADER_BOIS
		faite.set_shader_parameter(&"ecorce", load(photo + "_albedo.jpg"))
		faite.set_shader_parameter(&"relief", load(photo + "_normal.jpg"))
		faite.set_shader_parameter(&"bruit", BRUIT)
		if not est_du_bois:
			faite.set_shader_parameter(&"force_seve", 0.0)
			faite.set_shader_parameter(&"teinte", Vector3(0.75, 0.68, 0.62))
			faite.set_shader_parameter(&"taille", 1.6)
	_matieres[sorte] = faite
	return faite


## La terre crevée par ce qui sort : des mottes, des éclats de bois, de la
## poussière. `rayon` : la taille du trou.
static func crever_le_sol(parent: Node, ou: Vector3, rayon: float, force: float = 1.0) -> void:
	var scene: Node3D = _scene(parent, ou + Vector3.UP * 0.1, 2.6)
	var nombre: int = clampi(roundi(26.0 * rayon * force), 10, 150)
	var terre: GPUParticles3D = morceaux("motte", nombre, 1.0, 4.2 + 1.6 * force, 0.13)
	var bois: GPUParticles3D = morceaux("echarde", nombre / 2, 1.1, 4.6 + 1.8 * force, 0.17)
	var nuage: GPUParticles3D = poussiere(clampi(roundi(9.0 * rayon), 5, 40), 1.5, 0.9 + 0.5 * minf(rayon, 2.0), 0.42)
	for particules: GPUParticles3D in [terre, bois, nuage]:
		_en_disque(particules, rayon)
		un_seul_coup(scene, particules, 0.12)


## Le bois qui casse : des échardes et un peu de poussière.
static func casser_du_bois(parent: Node, centre: Vector3, nombre: int, elan: Vector3 = Vector3.ZERO) -> void:
	var scene: Node3D = _scene(parent, centre, 1.8)
	var bois: GPUParticles3D = morceaux("echarde", nombre, 0.9, 5.0, 0.17)
	if not elan.is_zero_approx():
		var envol: ParticleProcessMaterial = bois.process_material
		envol.direction = (elan.normalized() + Vector3.UP * 0.4).normalized()
		envol.spread = 34.0
		envol.initial_velocity_max = elan.length()
	un_seul_coup(scene, bois, 0.04)
	un_seul_coup(scene, gouttes(nombre, 0.7, 0.2, 0.05), 0.05)
	un_seul_coup(scene, poussiere(4, 0.9, 0.7, 0.3), 0.05)


## Du bois sec qui tombe en miettes, sur `rayon` mètres et `hauteur` mètres.
static func tomber_en_miettes(parent: Node, pied: Vector3, rayon: float, hauteur: float, nombre: int) -> void:
	var scene: Node3D = _scene(parent, pied + Vector3.UP * hauteur * 0.5, 3.4)
	var bois: GPUParticles3D = morceaux("echarde", nombre, 1.3, 0.9, 0.12)
	var cendre: GPUParticles3D = poussiere(clampi(nombre / 6, 4, 26), 1.7, 1.0 + rayon * 0.12, 0.26)
	for particules: GPUParticles3D in [bois, cendre]:
		var envol: ParticleProcessMaterial = particules.process_material
		envol.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		envol.emission_box_extents = Vector3(rayon, hauteur * 0.5, rayon) * 0.8
		un_seul_coup(scene, particules, 0.55)


## Des feuilles rouges qui tournoient en tombant.
static func feuilles_qui_tombent(parent: Node, centre: Vector3, rayon: float, hauteur: float, nombre: int) -> void:
	var scene: Node3D = _scene(parent, centre, 6.0)
	var feuilles: GPUParticles3D = morceaux("feuille", nombre, 3.6, 0.9, 0.19)
	var chute: ParticleProcessMaterial = feuilles.process_material
	chute.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	chute.emission_box_extents = Vector3(rayon, hauteur, rayon)
	chute.gravity = Vector3.DOWN * 1.5
	chute.damping_min = 0.5
	chute.damping_max = 1.2
	chute.turbulence_enabled = true
	chute.turbulence_noise_strength = 1.6
	chute.turbulence_noise_scale = 2.4
	un_seul_coup(scene, feuilles, 0.6)


## Une poussière de terre, qui s'étale.
static func poussiere(nombre: int, duree: float, taille: float, opacite: float = 0.5) -> GPUParticles3D:
	var nuage: GPUParticles3D = Feu.boules(nombre, duree, taille, 0.0, PREMIERE_IMAGE_DE_FUMEE)
	var matiere_du_nuage: ShaderMaterial = (nuage.draw_pass_1 as QuadMesh).material
	matiere_du_nuage.set_shader_parameter(&"couleur_fumee", COULEUR_POUSSIERE)
	matiere_du_nuage.set_shader_parameter(&"fumee", opacite)
	matiere_du_nuage.set_shader_parameter(&"rond", 1.0)
	matiere_du_nuage.set_shader_parameter(&"fondu", 0.7)
	matiere_du_nuage.set_shader_parameter(&"camera_pres", 1.4)
	matiere_du_nuage.set_shader_parameter(&"camera_loin", 3.6)
	var mouvement: ParticleProcessMaterial = nuage.process_material
	mouvement.direction = Vector3.UP
	mouvement.spread = 75.0
	mouvement.initial_velocity_min = 0.4
	mouvement.initial_velocity_max = 1.7
	mouvement.damping_min = 1.0
	mouvement.damping_max = 1.8
	mouvement.gravity = Vector3.DOWN * 0.1
	mouvement.color_ramp = Feu._rampe_de_vie([0.0, 0.12, 0.45, 1.0], [0.0, 0.9, 0.6, 0.0])
	return nuage


## Des morceaux qui sautent et retombent en tournant : « motte » (terre),
## « echarde » (bois) ou « feuille ».
static func morceaux(sorte: String, nombre: int, duree: float, vitesse: float, taille: float) -> GPUParticles3D:
	var grains: GPUParticles3D = Feu._particules(maxi(1, nombre), duree, Vector2.ONE, null)
	grains.draw_pass_1 = _forme_du_morceau(sorte)
	var envol: ParticleProcessMaterial = grains.process_material
	envol.direction = Vector3.UP
	envol.spread = 48.0
	envol.initial_velocity_min = vitesse * 0.3
	envol.initial_velocity_max = vitesse
	envol.gravity = Vector3.DOWN * 13.0
	envol.particle_flag_rotate_y = true
	envol.angle_min = 0.0
	envol.angle_max = 360.0
	envol.angular_velocity_min = -420.0
	envol.angular_velocity_max = 420.0
	envol.scale_min = taille * 0.3
	envol.scale_max = taille
	envol.scale_curve = Feu.courbe([Vector2(0.0, 1.0), Vector2(0.8, 0.95), Vector2(1.0, 0.0)])
	return grains


## Des gouttes de sève qui brillent.
static func gouttes(nombre: int, duree: float, rayon: float, taille: float) -> GPUParticles3D:
	var seve: GPUParticles3D = Feu.braises(maxi(1, nombre), duree, rayon, 1.6, taille)
	var mouvement: ParticleProcessMaterial = seve.process_material
	mouvement.gravity = Vector3.DOWN * 3.0
	mouvement.spread = 90.0
	var rampe := GradientTexture1D.new()
	rampe.gradient = Gradient.new()
	rampe.gradient.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	rampe.gradient.colors = PackedColorArray([Color(1.0, 0.42, 0.34), Color(0.95, 0.10, 0.10, 0.9), Color(0.5, 0.01, 0.03, 0.0)])
	mouvement.color_ramp = rampe
	return seve


static func lumiere(force: float, portee: float) -> OmniLight3D:
	var lampe: OmniLight3D = Feu.lumiere(force, portee)
	lampe.light_color = COULEUR_LUMIERE
	return lampe


## Une lumière qui jaillit avec le bois, puis baisse et s'éteint.
static func eclairer(parent: Node3D, ou: Vector3, force: float, portee: float, duree: float) -> void:
	var lampe: OmniLight3D = lumiere(force, portee)
	parent.add_child(lampe)
	lampe.global_position = ou
	var baisse: Tween = lampe.create_tween()
	baisse.tween_property(lampe, "light_energy", force * 0.45, duree * 0.3)
	baisse.tween_interval(duree * 0.4)
	baisse.tween_property(lampe, "light_energy", 0.0, duree * 0.3)
	baisse.tween_callback(lampe.queue_free)


static func un_seul_coup(parent: Node3D, particules: GPUParticles3D, etalement: float) -> void:
	Givre.un_seul_coup(parent, particules, etalement)


static func _scene(parent: Node, ou: Vector3, duree: float) -> Node3D:
	var scene := Node3D.new()
	parent.add_child(scene)
	scene.global_position = ou
	scene.get_tree().create_timer(duree).timeout.connect(scene.queue_free)
	return scene


static func _en_disque(particules: GPUParticles3D, rayon: float) -> void:
	var envol: ParticleProcessMaterial = particules.process_material
	envol.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	envol.emission_ring_axis = Vector3.UP
	envol.emission_ring_radius = rayon
	envol.emission_ring_inner_radius = 0.0
	envol.emission_ring_height = 0.1


# Une motte (un caillou à facettes), une écharde (un long éclat) ou une feuille
# pliée en deux.
static func _forme_du_morceau(sorte: String) -> ArrayMesh:
	if _morceaux.has(sorte):
		return _morceaux[sorte]
	var points: Array[Vector3] = [Vector3(-0.45, -0.2, 0.3), Vector3(0.42, -0.28, 0.24), Vector3(0.05, 0.42, 0.05),
			Vector3(0.02, -0.12, -0.5), Vector3(0.1, -0.45, 0.0)]
	var faces: Array = [[0, 1, 2], [1, 3, 2], [3, 0, 2], [1, 0, 4], [3, 1, 4], [0, 3, 4]]
	var couleur: Color = COULEUR_TERRE
	if sorte == "echarde":
		points = [Vector3(-0.07, -0.05, 0.1), Vector3(0.08, -0.03, 0.05), Vector3(0.0, 0.08, -0.05),
				Vector3(0.05, 0.02, 0.95), Vector3(-0.03, -0.02, -0.8)]
		faces = [[0, 1, 3], [1, 2, 3], [2, 0, 3], [1, 0, 4], [2, 1, 4], [0, 2, 4]]
		couleur = COULEUR_BOIS
	elif sorte == "feuille":
		points = [Vector3(0.0, 0.0, 0.55), Vector3(0.3, 0.1, 0.05), Vector3(0.0, 0.0, -0.5), Vector3(-0.3, 0.1, 0.05)]
		faces = [[0, 1, 2], [0, 2, 3]]
		couleur = COULEUR_FEUILLE
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: Array in faces:
		var a: Vector3 = points[face[0]]
		var b: Vector3 = points[face[1]]
		var c: Vector3 = points[face[2]]
		outil.set_normal((c - a).cross(b - a).normalized())
		for point: Vector3 in [a, b, c]:
			outil.add_vertex(point)
	var matiere_du_morceau := StandardMaterial3D.new()
	matiere_du_morceau.albedo_color = couleur
	matiere_du_morceau.roughness = 0.95
	matiere_du_morceau.cull_mode = BaseMaterial3D.CULL_DISABLED
	outil.set_material(matiere_du_morceau)
	_morceaux[sorte] = outil.commit()
	return _morceaux[sorte]

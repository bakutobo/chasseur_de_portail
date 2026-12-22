extends Node3D
class_name VieDeLaVille
## VieDeLaVille : tout ce qui rend la ville vivante, réuni sous un nœud.
##
## Au lancement, il :
## - habille le décor de vraies matières (`MatieresVille.habiller`) ;
## - fait fumer une partie des cheminées (marqueurs `Cheminee_xx` du décor)
##   et la forge (`ForgeCheminee`) ;
## - pose les chevaux dans les stalles (`Stalle_0` à `Stalle_3`) et les poules
##   autour de `Poulailler` ;
## - plante les arbres (marqueurs `Arbre_xx` du décor, et `ArbreLointain_xx`
##   pour la forêt hors des murs) et fait tomber quelques-unes de leurs feuilles ;
## - fait sonner de temps en temps la cloche du beffroi.
## Les habitants, les chemins, les pigeons, les hirondelles, la fontaine et les
## sons d'ambiance sont des nœuds de la scène (enfants de ce nœud) : on les
## règle et on en ajoute dans l'éditeur. Voir ARCHITECTURE.md, section 15.
##
## Quand la tempête du portail se lève (`calmer_tout`), la vie s'arrête : les
## habitants regardent la place, les oiseaux s'en vont, les bruits s'éteignent.

const FUMEE_SHADER: Shader = preload("res://scenes/zones/ville_accueil/fumee.gdshader")
## Une cheminée sur combien fume (les autres maisons n'ont pas de feu allumé).
const UNE_CHEMINEE_SUR: int = 2
const BOUFFEES_PAR_CHEMINEE: int = 22
const DUREE_D_UNE_BOUFFEE: float = 7.0
const COULEUR_FUMEE: Color = Color(0.78, 0.76, 0.74, 0.3)
const COULEUR_FUMEE_FORGE: Color = Color(0.42, 0.4, 0.39, 0.42)
## Le vent qui emporte la fumée et les feuilles (le même sens que les tissus).
const VENT: Vector3 = Vector3(0.32, 0.0, -0.14)
## Combien de chevaux, et leur robe (voir `cheval.gd`, `Cheval.Robe`) : un
## par stalle, -1 = stalle vide. Puis les marques blanches de chacun : ses
## balzanes (hauteur du blanc de chaque jambe, voir `Cheval.balzanes`) et sa
## liste (0 = rien, 1 = étoile, 2 = liste).
const ROBES_DES_STALLES: Array[int] = [Cheval.Robe.BAI, Cheval.Robe.NOIR, Cheval.Robe.ALEZAN,
		Cheval.Robe.GRIS_POMMELE]
const BALZANES_DES_STALLES: Array[Vector4] = [Vector4(0.0, 0.0, 0.2, 0.0), Vector4(0.0, 0.13, 0.0, 0.0),
		Vector4(0.24, 0.0, 0.28, 0.22), Vector4.ZERO]
const LISTES_DES_STALLES: Array[int] = [1, 1, 2, 0]
const NOMBRE_DE_POULES: int = 6
const RAYON_DU_POULAILLER: float = 2.0
## Les arbres (fabriqués par `scripts_blender/arbres.py`) : trois modèles pour
## la ville, un plus simple pour la forêt. Leur tronc prend l'écorce, leurs
## cartes de feuillage le shader du vent.
const ARBRES_DE_LA_VILLE: Array[PackedScene] = [
	preload("res://assets/modeles/decor/arbres/arbre_ville_0.glb"),
	preload("res://assets/modeles/decor/arbres/arbre_ville_1.glb"),
	preload("res://assets/modeles/decor/arbres/arbre_ville_2.glb"),
]
const ARBRE_LOINTAIN: PackedScene = preload("res://assets/modeles/decor/arbres/arbre_lointain.glb")
const SHADER_FEUILLAGE: Shader = preload("res://scenes/zones/ville_accueil/feuillage.gdshader")
const IMAGE_FEUILLES: Texture2D = preload("res://assets/textures/ville/feuilles.png")
const ECORCE_ALBEDO: Texture2D = preload("res://assets/textures/ville/ecorce_albedo.png")
const ECORCE_RELIEF: Texture2D = preload("res://assets/textures/ville/ecorce_normal.png")
const ECORCE_RUGOSITE: Texture2D = preload("res://assets/textures/ville/ecorce_rugosite.png")
## La forêt est loin : au-delà de cette distance, on ne la dessine plus.
const DISTANCE_FORET: float = 260.0
const FEUILLES_PAR_ARBRE: int = 6
## La cloche du beffroi, dans la ville haute : de temps en temps.
const PAUSE_ENTRE_CLOCHES: Vector2 = Vector2(70.0, 140.0)
const POSITION_CLOCHE: Vector3 = Vector3(0.0, 20.0, -41.0)
const VOLUME_CLOCHE: float = -6.0
const DUREE_DU_SILENCE: float = 3.0

## Le décor de la ville (le .glb de Blender, avec ses marqueurs).
@export var decor: Node3D

var _prochaine_cloche: float = 0.0
var _est_calme: bool = false


func _ready() -> void:
	MatieresVille.habiller(decor)
	_allumer_les_cheminees()
	_installer_l_ecurie()
	_installer_les_poules()
	_planter_les_arbres()
	_faire_tomber_des_feuilles()
	_prochaine_cloche = randf_range(PAUSE_ENTRE_CLOCHES.x * 0.3, PAUSE_ENTRE_CLOCHES.y * 0.5)


func _process(delta: float) -> void:
	if _est_calme:
		return
	_prochaine_cloche -= delta
	if _prochaine_cloche <= 0.0:
		_prochaine_cloche = randf_range(PAUSE_ENTRE_CLOCHES.x, PAUSE_ENTRE_CLOCHES.y)
		Sons.jouer("cloche_lointaine", POSITION_CLOCHE, VOLUME_CLOCHE)


## La tempête se lève : tout le monde s'arrête et regarde `point`, les
## oiseaux partent, les bruits de la ville s'éteignent en `duree` secondes.
func calmer_tout(point: Vector3, duree: float = DUREE_DU_SILENCE) -> void:
	_est_calme = true
	for noeud: Node in find_children("*", "", true, false):
		if noeud is Habitant:
			(noeud as Habitant).regarder(point)
		elif noeud is Pigeons:
			(noeud as Pigeons).partir()
		elif noeud is OiseauxDuCiel:
			var envol: Tween = create_tween()
			envol.tween_property(noeud, "position:y", 40.0, duree * 2.0)
			envol.tween_callback(noeud.queue_free)
		elif noeud is AudioStreamPlayer or noeud is AudioStreamPlayer3D:
			var fondu: Tween = create_tween()
			fondu.tween_property(noeud, "volume_db", -60.0, duree)


# --- Au lancement ---------------------------------------------------------------

func _allumer_les_cheminees() -> void:
	var numero: int = 0
	for marqueur: Node in decor.find_children("Cheminee_*", "Node3D", true, false):
		if numero % UNE_CHEMINEE_SUR == 0:
			_ajouter_de_la_fumee((marqueur as Node3D).global_position, COULEUR_FUMEE, 1.0)
		numero += 1
	var forge: Node3D = decor.find_child("ForgeCheminee", true, false) as Node3D
	if forge != null:
		_ajouter_de_la_fumee(forge.global_position, COULEUR_FUMEE_FORGE, 1.4)


func _ajouter_de_la_fumee(ou: Vector3, couleur: Color, grosseur: float) -> void:
	var processus := ParticleProcessMaterial.new()
	processus.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	processus.emission_sphere_radius = 0.12
	processus.direction = Vector3.UP
	processus.spread = 12.0
	processus.initial_velocity_min = 0.55
	processus.initial_velocity_max = 0.9
	processus.gravity = VENT
	processus.damping_min = 0.05
	processus.damping_max = 0.1
	processus.angle_min = -180.0
	processus.angle_max = 180.0
	processus.angular_velocity_min = -12.0
	processus.angular_velocity_max = 12.0
	processus.turbulence_enabled = true
	processus.turbulence_noise_strength = 0.4
	processus.turbulence_noise_scale = 3.0
	var grossit := Curve.new()
	grossit.add_point(Vector2(0.0, 0.25))
	grossit.add_point(Vector2(1.0, 1.0))
	var courbe := CurveTexture.new()
	courbe.curve = grossit
	processus.scale_curve = courbe
	processus.scale_min = 1.6 * grosseur
	processus.scale_max = 2.4 * grosseur
	var degrade := Gradient.new()
	degrade.offsets = PackedFloat32Array([0.0, 0.12, 0.6, 1.0])
	var c0: Color = couleur
	c0.a = 0.0
	var c1: Color = couleur.lightened(0.1)
	c1.a = 0.0
	degrade.colors = PackedColorArray([c0, couleur, Color(couleur, couleur.a * 0.55), c1])
	var rampe := GradientTexture1D.new()
	rampe.gradient = degrade
	processus.color_ramp = rampe
	var bruit := NoiseTexture2D.new()
	bruit.seamless = true
	bruit.width = 128
	bruit.height = 128
	var generateur := FastNoiseLite.new()
	generateur.frequency = 0.03
	generateur.fractal_octaves = 4
	bruit.noise = generateur
	var matiere := ShaderMaterial.new()
	matiere.shader = FUMEE_SHADER
	matiere.set_shader_parameter(&"bruit", bruit)
	var bouffee := QuadMesh.new()
	bouffee.size = Vector2(1.0, 1.0)
	bouffee.material = matiere
	var fumee := GPUParticles3D.new()
	fumee.name = "Fumee"
	fumee.amount = BOUFFEES_PAR_CHEMINEE
	fumee.lifetime = DUREE_D_UNE_BOUFFEE
	fumee.preprocess = DUREE_D_UNE_BOUFFEE
	fumee.randomness = 0.3
	fumee.process_material = processus
	fumee.draw_pass_1 = bouffee
	fumee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fumee.visibility_aabb = AABB(Vector3(-6.0, -1.0, -6.0), Vector3(12.0, 12.0, 12.0))
	add_child(fumee)
	fumee.global_position = ou


func _installer_l_ecurie() -> void:
	for i: int in ROBES_DES_STALLES.size():
		var stalle: Node3D = decor.find_child("Stalle_%d" % i, true, false) as Node3D
		if stalle == null or ROBES_DES_STALLES[i] < 0:
			continue
		var cheval := Cheval.new()
		cheval.name = "Cheval%d" % i
		cheval.robe = ROBES_DES_STALLES[i] as Cheval.Robe
		cheval.balzanes = BALZANES_DES_STALLES[i]
		cheval.liste = LISTES_DES_STALLES[i]
		# Le marqueur et le cheval regardent tous deux l'allée (leur +Z).
		cheval.transform = stalle.global_transform
		cheval.rotate_y(randf_range(-0.12, 0.12))
		add_child(cheval)


func _installer_les_poules() -> void:
	var poulailler: Node3D = decor.find_child("Poulailler", true, false) as Node3D
	if poulailler == null:
		return
	for i: int in NOMBRE_DE_POULES:
		var poule := Poule.new()
		poule.name = "Poule%d" % i
		poule.centre = poulailler.global_position
		poule.rayon = RAYON_DU_POULAILLER
		var angle: float = randf() * TAU
		poule.position = poulailler.global_position + Vector3(cos(angle), 0.0, sin(angle)) * randf() * RAYON_DU_POULAILLER
		poule.rotation.y = randf() * TAU
		add_child(poule)


func _planter_les_arbres() -> void:
	var ecorce := StandardMaterial3D.new()
	ecorce.albedo_texture = ECORCE_ALBEDO
	ecorce.normal_enabled = true
	ecorce.normal_texture = ECORCE_RELIEF
	ecorce.roughness_texture = ECORCE_RUGOSITE
	ecorce.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	var feuillage := ShaderMaterial.new()
	feuillage.shader = SHADER_FEUILLAGE
	feuillage.set_shader_parameter(&"image_feuilles", IMAGE_FEUILLES)
	var numero: int = 0
	for marqueur: Node in decor.find_children("Arbre_*", "Node3D", true, false):
		var arbre: Node3D = ARBRES_DE_LA_VILLE[numero % ARBRES_DE_LA_VILLE.size()].instantiate() as Node3D
		arbre.name = "Arbre%d" % numero
		add_child(arbre)
		arbre.global_transform = (marqueur as Node3D).global_transform
		_habiller_l_arbre(_maillage_de(arbre), ecorce, feuillage)
		numero += 1
	# La forêt : un seul « MultiMesh » (Godot dessine tous ses arbres d'un coup).
	var places: Array[Node] = decor.find_children("ArbreLointain_*", "Node3D", true, false)
	if places.is_empty():
		return
	var modele: Node3D = ARBRE_LOINTAIN.instantiate() as Node3D
	var maillage: Mesh = _maillage_de(modele).mesh.duplicate() as Mesh
	modele.free()
	for i: int in maillage.get_surface_count():
		var nom: String = maillage.surface_get_material(i).resource_name if maillage.surface_get_material(i) else ""
		maillage.surface_set_material(i, feuillage if nom == "Feuilles" else ecorce)
	var foret := MultiMesh.new()
	foret.transform_format = MultiMesh.TRANSFORM_3D
	foret.mesh = maillage
	foret.instance_count = places.size()
	for i: int in places.size():
		foret.set_instance_transform(i, decor.global_transform.affine_inverse() * (places[i] as Node3D).global_transform)
	var dessin := MultiMeshInstance3D.new()
	dessin.name = "Foret"
	dessin.multimesh = foret
	dessin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dessin.visibility_range_end = DISTANCE_FORET
	add_child(dessin)
	dessin.global_transform = decor.global_transform


func _maillage_de(modele: Node3D) -> MeshInstance3D:
	return modele.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D


func _habiller_l_arbre(piece: MeshInstance3D, ecorce: Material, feuillage: Material) -> void:
	for i: int in piece.mesh.get_surface_count():
		var matiere: Material = piece.mesh.surface_get_material(i)
		var est_feuillage: bool = matiere != null and matiere.resource_name == "Feuilles"
		piece.set_surface_override_material(i, feuillage if est_feuillage else ecorce)


func _faire_tomber_des_feuilles() -> void:
	var degrade := Gradient.new()
	degrade.offsets = PackedFloat32Array([0.0, 0.4, 0.75, 1.0])
	degrade.colors = PackedColorArray([Color(0.42, 0.45, 0.16), Color(0.62, 0.48, 0.16),
			Color(0.55, 0.3, 0.12), Color(0.68, 0.55, 0.28)])
	var teintes := GradientTexture1D.new()
	teintes.gradient = degrade
	var apparait := Gradient.new()
	apparait.offsets = PackedFloat32Array([0.0, 0.08, 0.9, 1.0])
	apparait.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	var transparence := GradientTexture1D.new()
	transparence.gradient = apparait
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.vertex_color_use_as_albedo = true
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.roughness = 0.85
	matiere.backlight_enabled = true
	matiere.backlight = Color(0.35, 0.3, 0.1)
	var feuille := QuadMesh.new()
	feuille.size = Vector2(0.09, 0.06)
	feuille.material = matiere
	for marqueur: Node in decor.find_children("Arbre_*", "Node3D", true, false):
		var pied: Vector3 = (marqueur as Node3D).global_position
		var taille: float = (marqueur as Node3D).global_basis.get_scale().y
		var processus := ParticleProcessMaterial.new()
		processus.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		processus.emission_box_extents = Vector3(1.6, 0.6, 1.6) * taille
		processus.gravity = Vector3(VENT.x, -0.4, VENT.z)
		processus.initial_velocity_min = 0.0
		processus.initial_velocity_max = 0.2
		processus.angular_velocity_min = -220.0
		processus.angular_velocity_max = 220.0
		processus.turbulence_enabled = true
		processus.turbulence_noise_strength = 1.2
		processus.turbulence_noise_scale = 2.0
		processus.color_initial_ramp = teintes
		processus.color_ramp = transparence
		var feuilles := GPUParticles3D.new()
		feuilles.name = "Feuilles"
		feuilles.amount = FEUILLES_PAR_ARBRE
		feuilles.lifetime = 4.5
		feuilles.preprocess = 4.5
		feuilles.randomness = 0.5
		feuilles.process_material = processus
		feuilles.draw_pass_1 = feuille
		feuilles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		feuilles.visibility_aabb = AABB(Vector3(-5.0, -6.0, -5.0), Vector3(10.0, 9.0, 10.0))
		feuilles.position = pied + Vector3.UP * 3.8 * taille
		add_child(feuilles)

extends Node3D
class_name AmbianceBrumefer
## AmbianceBrumefer : la lumière, le feu, la fumée et la neige de Brumefer.
##
## Au lancement, il :
## - habille le décor de ses vraies matières (`MatieresBrumefer`) ;
## - tourne la photo du ciel pour que la lueur du couchant soit du côté du
##   `Soleil` (tourner le soleil dans la scène suffit, le ciel suit) ;
## - allume les lanternes, les braseros, les fenêtres et la forge ;
## - fait fumer les cheminées et tomber une neige légère autour de la caméra.
##
## Les places viennent des repères vides du décor de Blender (`brumefer.py`).
## Ceux dont le nom finit par « A_… » vivent tout le temps ; les « B_… »
## seulement quand la forge est rallumée (`regler`).

const FUMEE_SHADER: Shader = preload("res://scenes/zones/ville_accueil/fumee.gdshader")
const FLOCON_SHADER: Shader = preload("res://scenes/zones/brumefer/flocon.gdshader")
## La colonne de la lueur la plus forte dans la photo du ciel (voir `CielChateau`).
const COLONNE_LUEUR_PHOTO: float = 0.604
const COULEUR_LANTERNE: Color = Color(1.0, 0.6, 0.28)
const COULEUR_FENETRE: Color = Color(1.0, 0.55, 0.24)
const COULEUR_FORGE: Color = Color(1.0, 0.42, 0.13)
const COULEUR_BRASERO: Color = Color(1.0, 0.36, 0.08)
const COULEUR_NEANT: Color = Color(0.55, 0.3, 1.0)
const FUMEE_MAISON: Color = Color(0.5, 0.52, 0.57, 0.3)
const FUMEE_FORGE: Color = Color(0.2, 0.2, 0.22, 0.5)
## Le vent emporte la fumée et les flocons vers l'est et la vallée.
const VENT: Vector3 = Vector3(0.34, 0.0, 0.16)
const DUREE_D_UNE_BOUFFEE: float = 9.0
## Les petites pièces du décor ne se dessinent plus au-delà.
const DISTANCE_DES_DETAILS: float = 48.0
const FLOCONS: int = 2400
const DEMI_ZONE_DES_FLOCONS: Vector3 = Vector3(17.0, 9.0, 17.0)
## La ville vue de haut, pour que la neige s'arrête aux toits (centre, taille).
const CENTRE_DES_TOITS: Vector3 = Vector3(5.0, 17.0, -8.0)
const TAILLE_DES_TOITS: Vector3 = Vector3(62.0, 44.0, 140.0)

@export var decor: Node3D
@export var soleil: DirectionalLight3D
@export var environnement: WorldEnvironment

var _neige: GPUParticles3D = null
# Ce qui n'existe que quand la forge est rallumée.
var _du_rallumage: Array[Node3D] = []


func _ready() -> void:
	MatieresBrumefer.habiller(decor)
	_regler_les_morceaux()
	_tourner_le_ciel()
	for lanterne: Node3D in _reperes("LanterneA_*") + _reperes("LanterneB_*"):
		_lampe(lanterne, COULEUR_LANTERNE, 1.9, 9.0)
	for fenetre: Node3D in _reperes("LueurA_*") + _reperes("LueurB_*"):
		_lampe(fenetre, COULEUR_FENETRE, 0.9, 5.0)
	for brasero: Node3D in _reperes("Brasero_*"):
		var feu: Flamme = Flamme.creer(Flamme.Sorte.BRASERO)
		feu.couleur = COULEUR_BRASERO
		add_child(feu)
		feu.global_position = brasero.global_position
	for conduit: Node3D in _reperes("Cheminee_A_*") + _reperes("Cheminee_B_*"):
		_fumee(conduit, FUMEE_MAISON, 1.0, conduit.name.begins_with("Cheminee_B"))
	for conduit: Node3D in _reperes("ForgeCheminee_*"):
		_fumee(conduit, FUMEE_FORGE, 2.2 if conduit.name.ends_with("01") else 1.2, true)
	_allumer_la_forge()
	_eclairer_le_neant()
	_faire_neiger()


func _process(_delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		# Les flocons sont devant la caméra, pas derrière elle.
		_neige.global_position = camera.global_position - camera.global_basis.z * DEMI_ZONE_DES_FLOCONS.z * 0.7


## La ville « éteinte » (faux) ou « rallumée » (vrai).
func regler(est_rallumee: bool) -> void:
	MatieresBrumefer.rallumer(est_rallumee)
	for noeud: Node3D in _du_rallumage:
		noeud.visible = est_rallumee
		if noeud is GPUParticles3D:
			(noeud as GPUParticles3D).emitting = est_rallumee


func _reperes(motif: String) -> Array[Node3D]:
	var trouves: Array[Node3D] = []
	for noeud: Node in decor.find_children(motif, "Node3D", true, false):
		trouves.append(noeud as Node3D)
	return trouves


# Les ombres et les distances, selon la sorte de morceau (voir `brumefer.py`).
func _regler_les_morceaux() -> void:
	for maillage: MeshInstance3D in decor.find_children("*", "MeshInstance3D", true, false):
		var nom: String = maillage.name
		if nom.begins_with("Details"):
			maillage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			maillage.visibility_range_end = DISTANCE_DES_DETAILS
			maillage.visibility_range_end_margin = 5.0
			maillage.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		elif nom.begins_with("Lointain") or nom.begins_with("Sol"):
			maillage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nom.begins_with("Falaise"):
			# Une paroi n'a qu'une face : sans cela, le soleil passe au travers.
			maillage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED


func _tourner_le_ciel() -> void:
	var vers_soleil: Vector3 = soleil.global_basis.z
	var ciel: ShaderMaterial = environnement.environment.sky.sky_material as ShaderMaterial
	var rotation_ciel: float = (COLONNE_LUEUR_PHOTO - 0.5) * TAU - atan2(vers_soleil.x, -vers_soleil.z)
	ciel.set_shader_parameter("rotation_ciel", rotation_ciel)
	# Les montagnes se perdent dans la couleur exacte du ciel derrière elles.
	for nom: String in ["Montagne", "Sapin"]:
		for reglage: String in CielChateau.REGLAGES_PARTAGES:
			var valeur: Variant = ciel.get_shader_parameter(reglage)
			if valeur != null:
				(MatieresBrumefer.matiere(nom) as ShaderMaterial).set_shader_parameter(reglage, valeur)


func _lampe(repere: Node3D, couleur: Color, force: float, portee: float) -> void:
	var lampe := OmniLight3D.new()
	lampe.light_color = couleur
	lampe.light_energy = force
	lampe.omni_range = portee
	lampe.omni_attenuation = 1.4
	lampe.light_specular = 0.7
	lampe.light_volumetric_fog_energy = 1.2
	lampe.distance_fade_enabled = true
	lampe.distance_fade_begin = 50.0
	lampe.distance_fade_length = 15.0
	add_child(lampe)
	lampe.global_position = repere.global_position
	if repere.name.contains("B_"):
		_du_rallumage.append(lampe)


# Le grand feu du four : sa flamme, une lumière avec ombres qui sort sur la rue,
# et le ronflement du foyer.
func _allumer_la_forge() -> void:
	var foyer := Node3D.new()
	foyer.name = "FeuDeLaForge"
	add_child(foyer)
	foyer.global_position = _reperes("ForgeFeu")[0].global_position
	for dz: float in [-0.9, 0.9]:
		var feu: Flamme = Flamme.creer(Flamme.Sorte.CHEMINEE)
		feu.couleur = COULEUR_BRASERO
		foyer.add_child(feu)
		feu.position = Vector3(0.0, 0.0, dz)
	var lueur := OmniLight3D.new()
	lueur.light_color = COULEUR_FORGE
	lueur.light_energy = 7.0
	lueur.omni_range = 24.0
	lueur.omni_attenuation = 1.1
	lueur.shadow_enabled = true
	lueur.shadow_bias = 0.08
	lueur.light_volumetric_fog_energy = 1.5
	lueur.distance_fade_enabled = true
	lueur.distance_fade_begin = 70.0
	lueur.distance_fade_shadow = 45.0
	foyer.add_child(lueur)
	lueur.position = Vector3(2.6, 1.6, 0.0)
	var son: AudioStream = Sons.boucle("forge_feu_boucle")
	if son != null:
		var ronflement: AudioStreamPlayer3D = Sons.creer_un_son_3d(son, -8.0, 22.0)
		ronflement.bus = Sons.BUS_AMBIANCES
		ronflement.autoplay = true
		foyer.add_child(ronflement)
	_du_rallumage.append(foyer)


# Tout au fond de la mine, une lueur violette, discrète.
func _eclairer_le_neant() -> void:
	var lueur := OmniLight3D.new()
	lueur.light_color = COULEUR_NEANT
	lueur.light_energy = 0.9
	lueur.omni_range = 7.0
	lueur.light_volumetric_fog_energy = 1.0
	lueur.distance_fade_enabled = true
	lueur.distance_fade_begin = 60.0
	add_child(lueur)
	lueur.global_position = _reperes("LueurDuNeant")[0].global_position


func _fumee(repere: Node3D, couleur: Color, grosseur: float, seulement_rallumee: bool) -> void:
	var processus := ParticleProcessMaterial.new()
	processus.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	processus.emission_sphere_radius = 0.15 * grosseur
	processus.direction = Vector3.UP
	processus.spread = 10.0
	processus.initial_velocity_min = 0.7 * sqrt(grosseur)
	processus.initial_velocity_max = 1.1 * sqrt(grosseur)
	processus.gravity = VENT
	processus.damping_min = 0.04
	processus.damping_max = 0.09
	processus.angle_min = -180.0
	processus.angle_max = 180.0
	processus.angular_velocity_min = -10.0
	processus.angular_velocity_max = 10.0
	processus.turbulence_enabled = true
	processus.turbulence_noise_strength = 0.4
	processus.turbulence_noise_scale = 3.0
	processus.scale_min = 2.0 * grosseur
	processus.scale_max = 3.0 * grosseur
	var grossit := Curve.new()
	grossit.add_point(Vector2(0.0, 0.2))
	grossit.add_point(Vector2(1.0, 1.0))
	var courbe := CurveTexture.new()
	courbe.curve = grossit
	processus.scale_curve = courbe
	var degrade := Gradient.new()
	degrade.offsets = PackedFloat32Array([0.0, 0.1, 0.55, 1.0])
	degrade.colors = PackedColorArray([Color(couleur, 0.0), couleur, Color(couleur.lightened(0.1), couleur.a * 0.5),
			Color(couleur.lightened(0.15), 0.0)])
	var rampe := GradientTexture1D.new()
	rampe.gradient = degrade
	processus.color_ramp = rampe
	var matiere := ShaderMaterial.new()
	matiere.shader = FUMEE_SHADER
	matiere.set_shader_parameter(&"bruit", MatieresBrumefer.bruit())
	var bouffee := QuadMesh.new()
	bouffee.material = matiere
	var fumee := GPUParticles3D.new()
	fumee.amount = 26
	fumee.lifetime = DUREE_D_UNE_BOUFFEE
	fumee.preprocess = DUREE_D_UNE_BOUFFEE
	fumee.randomness = 0.3
	fumee.process_material = processus
	fumee.draw_pass_1 = bouffee
	fumee.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fumee.visibility_aabb = AABB(Vector3(-8, -2, -8), Vector3(32, 24, 24))
	add_child(fumee)
	fumee.global_position = repere.global_position
	if seulement_rallumee:
		_du_rallumage.append(fumee)


# Une neige légère : les flocons naissent dans une grande boîte autour de la
# caméra, et disparaissent dès qu'ils touchent un toit (rien ne tombe dedans).
func _faire_neiger() -> void:
	var toits := GPUParticlesCollisionHeightField3D.new()
	toits.size = TAILLE_DES_TOITS
	toits.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_1024
	toits.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	add_child(toits)
	toits.global_position = CENTRE_DES_TOITS
	var processus := ParticleProcessMaterial.new()
	processus.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	processus.emission_box_extents = DEMI_ZONE_DES_FLOCONS
	processus.direction = Vector3(VENT.x * 1.4, -1.0, VENT.z * 1.4)
	processus.spread = 9.0
	processus.initial_velocity_min = 0.8
	processus.initial_velocity_max = 1.5
	processus.gravity = Vector3.ZERO
	processus.turbulence_enabled = true
	processus.turbulence_noise_strength = 0.35
	processus.turbulence_noise_scale = 4.0
	processus.turbulence_influence_min = 0.03
	processus.turbulence_influence_max = 0.1
	processus.scale_min = 0.5
	processus.scale_max = 1.3
	processus.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	var degrade := Gradient.new()
	degrade.offsets = PackedFloat32Array([0.0, 0.15, 0.85, 1.0])
	degrade.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	var rampe := GradientTexture1D.new()
	rampe.gradient = degrade
	processus.color_ramp = rampe
	var matiere := ShaderMaterial.new()
	matiere.shader = FLOCON_SHADER
	var flocon := QuadMesh.new()
	flocon.size = Vector2.ONE * 0.06
	flocon.material = matiere
	_neige = GPUParticles3D.new()
	_neige.name = "Neige"
	_neige.amount = FLOCONS
	_neige.lifetime = 7.0
	_neige.preprocess = 7.0
	_neige.process_material = processus
	_neige.draw_pass_1 = flocon
	_neige.local_coords = false
	_neige.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_neige.visibility_aabb = AABB(-DEMI_ZONE_DES_FLOCONS * 1.6, DEMI_ZONE_DES_FLOCONS * 3.2)
	add_child(_neige)

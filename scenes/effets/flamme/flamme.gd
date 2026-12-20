extends Node3D
class_name Flamme
## Flamme : un feu qui danse (torche, brasero, bougies, lustre), avec sa lumière.
##
## Il est fait de trois morceaux fabriqués par le calcul :
##   - des langues de feu (des particules qui montent, rétrécissent et passent
##     du jaune au rouge sombre), en mélange « additif » : elles s'éclairent
##     les unes les autres comme un vrai feu ;
##   - des braises qui s'envolent ;
##   - une lumière qui vacille (elle éclaire le décor autour).
##
##     var feu: Flamme = Flamme.creer(Flamme.Sorte.TORCHE)
##     add_child(feu)
##     feu.eteindre(0.4)                         # elle meurt en 0,4 s
##     feu.rallumer(Color("9b4dff"), 0.3)        # et renaît, violette
##
## `ombres` : la lumière fait des ombres (beau, mais coûteux : à réserver aux
## feux importants).

enum Sorte { TORCHE, BRASERO, BOUGIES, LUSTRE, CHEMINEE }

const COULEUR_DU_FEU: Color = Color(1.0, 0.55, 0.2)
## Pour chaque sorte : taille des langues, nombre, largeur du foyer, hauteur
## des flammes, force et portée de la lumière.
const REGLAGES: Dictionary = {
	Sorte.TORCHE: {"taille": 0.24, "nombre": 34, "largeur": 0.07, "hauteur": 0.55, "force": 2.2, "portee": 9.0},
	Sorte.BRASERO: {"taille": 0.44, "nombre": 70, "largeur": 0.38, "hauteur": 1.1, "force": 3.6, "portee": 14.0},
	Sorte.BOUGIES: {"taille": 0.07, "nombre": 14, "largeur": 0.3, "hauteur": 0.12, "force": 0.8, "portee": 4.0},
	Sorte.LUSTRE: {"taille": 0.09, "nombre": 36, "largeur": 1.8, "hauteur": 0.14, "force": 2.6, "portee": 13.0},
	Sorte.CHEMINEE: {"taille": 0.8, "nombre": 60, "largeur": 1.4, "hauteur": 1.4, "force": 4.0, "portee": 14.0},
}
## Le feu crépite : on l'entend de près seulement (torches, braseros, cheminée).
const VOLUME_CREPITEMENT: float = -9.0
const DISTANCE_CREPITEMENT: float = 9.0
## Le vacillement de la lumière : vitesse et force.
const VITESSE_VACILLEMENT: float = 9.0
const FORCE_VACILLEMENT: float = 0.18

@export var sorte: Sorte = Sorte.TORCHE
@export var ombres: bool = false

var couleur: Color = COULEUR_DU_FEU
var _force: float = 1.0          # 0 = éteinte, 1 = allumée (pour les fondus)
var _decalage: float = 0.0
var _reglages: Dictionary = {}
var _langues: GPUParticles3D = null
var _braises: GPUParticles3D = null
var _lumiere: OmniLight3D = null
var _crepitement: AudioStreamPlayer3D = null
var _matiere_langues: StandardMaterial3D = null
var _rampe: GradientTexture1D = null

# Une seule texture de flamme (une tache douce) pour tous les feux.
static var _tache: GradientTexture2D = null


## Fabrique une flamme prête à poser.
static func creer(sorte_voulue: Sorte, avec_ombres: bool = false) -> Flamme:
	var flamme := Flamme.new()
	flamme.sorte = sorte_voulue
	flamme.ombres = avec_ombres
	return flamme


func _ready() -> void:
	_reglages = REGLAGES[sorte]
	_decalage = randf() * 100.0
	_fabriquer_les_langues()
	_fabriquer_les_braises()
	_fabriquer_la_lumiere()
	_fabriquer_le_crepitement()
	_appliquer_la_couleur()


func _process(_delta: float) -> void:
	var t: float = Time.get_ticks_msec() / 1000.0 * VITESSE_VACILLEMENT + _decalage
	var vague: float = sin(t) * 0.5 + sin(t * 2.3 + 1.7) * 0.3 + sin(t * 5.1 + 0.4) * 0.2
	_lumiere.light_energy = _reglages["force"] * _force * (1.0 + vague * FORCE_VACILLEMENT)
	_lumiere.position.x = sin(t * 0.7) * 0.03
	_lumiere.position.z = cos(t * 0.9) * 0.03


## Éteint le feu en `duree` secondes : les langues rapetissent, la lumière meurt.
func eteindre(duree: float = 0.3) -> void:
	if _crepitement != null:
		create_tween().tween_property(_crepitement, "volume_db", -60.0, duree)
	var fondu: Tween = create_tween()
	fondu.tween_property(self, "_force", 0.0, duree)
	fondu.tween_callback(func() -> void:
		_langues.emitting = false
		_braises.emitting = false)


## Rallume le feu, d'une nouvelle couleur, en `duree` secondes.
func rallumer(nouvelle_couleur: Color, duree: float = 0.25) -> void:
	if _crepitement != null:
		create_tween().tween_property(_crepitement, "volume_db", VOLUME_CREPITEMENT, duree)
	couleur = nouvelle_couleur
	_appliquer_la_couleur()
	_langues.emitting = true
	_braises.emitting = true
	_force = 0.0
	var fondu: Tween = create_tween()
	fondu.tween_property(self, "_force", 1.6, duree * 0.4)
	fondu.tween_property(self, "_force", 1.0, duree * 0.6)


## Vrai si le feu brûle encore.
func est_allumee() -> bool:
	return _force > 0.05


func _fabriquer_les_langues() -> void:
	_langues = GPUParticles3D.new()
	_langues.amount = _reglages["nombre"]
	_langues.lifetime = 0.55 if sorte != Sorte.BOUGIES else 0.35
	_langues.local_coords = false
	_langues.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_langues.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 4, 4))
	var process := ParticleProcessMaterial.new()
	if sorte == Sorte.LUSTRE:
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
		process.emission_ring_axis = Vector3.UP
		process.emission_ring_radius = _reglages["largeur"]
		process.emission_ring_inner_radius = _reglages["largeur"] - 0.05
		process.emission_ring_height = 0.01
	else:
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		process.emission_sphere_radius = _reglages["largeur"]
	var hauteur: float = _reglages["hauteur"]
	process.direction = Vector3.UP
	process.spread = 8.0
	process.initial_velocity_min = hauteur * 1.3
	process.initial_velocity_max = hauteur * 2.0
	process.gravity = Vector3(0.0, hauteur * 1.5, 0.0)
	process.damping_min = 0.5
	process.damping_max = 1.5
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.6
	process.turbulence_noise_scale = 1.5
	process.turbulence_noise_speed = Vector3(0.0, 1.5, 0.0)
	process.turbulence_influence_min = 0.05
	process.turbulence_influence_max = 0.15
	process.angle_min = -30.0
	process.angle_max = 30.0
	process.scale_min = 0.7
	process.scale_max = 1.2
	var courbe := Curve.new()
	courbe.add_point(Vector2(0.0, 0.55))
	courbe.add_point(Vector2(0.25, 1.0))
	courbe.add_point(Vector2(1.0, 0.0))
	var taille_courbe := CurveTexture.new()
	taille_courbe.curve = courbe
	process.scale_curve = taille_courbe
	_rampe = GradientTexture1D.new()
	_rampe.gradient = Gradient.new()
	process.color_ramp = _rampe
	_langues.process_material = process
	var quad := QuadMesh.new()
	# Une langue de feu est plus haute que large.
	quad.size = Vector2(0.7, 1.25) * float(_reglages["taille"])
	_matiere_langues = StandardMaterial3D.new()
	_matiere_langues.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_matiere_langues.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_matiere_langues.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_matiere_langues.vertex_color_use_as_albedo = true
	_matiere_langues.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_matiere_langues.albedo_texture = _texture_de_tache()
	_matiere_langues.disable_receive_shadows = true
	quad.material = _matiere_langues
	_langues.draw_pass_1 = quad
	add_child(_langues)


func _fabriquer_les_braises() -> void:
	_braises = GPUParticles3D.new()
	_braises.amount = 6 if sorte in [Sorte.TORCHE, Sorte.BOUGIES, Sorte.LUSTRE] else 18
	_braises.lifetime = 1.8
	_braises.local_coords = false
	_braises.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_braises.visibility_aabb = AABB(Vector3(-3, -1, -3), Vector3(6, 6, 6))
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = float(_reglages["largeur"]) * 0.8
	process.direction = Vector3.UP
	process.spread = 25.0
	process.initial_velocity_min = 0.6
	process.initial_velocity_max = 1.6
	process.gravity = Vector3(0.0, 0.4, 0.0)
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 1.4
	process.scale_min = 0.5
	process.scale_max = 1.0
	var rampe := GradientTexture1D.new()
	rampe.gradient = Gradient.new()
	rampe.gradient.set_color(0, Color(1.0, 0.8, 0.4, 1.0))
	rampe.gradient.set_color(1, Color(1.0, 0.25, 0.05, 0.0))
	process.color_ramp = rampe
	_braises.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.035
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.vertex_color_use_as_albedo = true
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.albedo_texture = _texture_de_tache()
	quad.material = matiere
	_braises.draw_pass_1 = quad
	add_child(_braises)


func _fabriquer_la_lumiere() -> void:
	_lumiere = OmniLight3D.new()
	_lumiere.omni_range = _reglages["portee"]
	_lumiere.omni_attenuation = 1.3
	_lumiere.shadow_enabled = ombres
	_lumiere.shadow_bias = 0.08
	_lumiere.light_volumetric_fog_energy = 1.4
	_lumiere.position = Vector3.UP * float(_reglages["hauteur"]) * 0.4
	# Une petite lampe : Godot l'éteint toute seule quand elle est loin.
	_lumiere.distance_fade_enabled = true
	_lumiere.distance_fade_begin = 38.0
	_lumiere.distance_fade_length = 10.0
	add_child(_lumiere)


func _appliquer_la_couleur() -> void:
	# Le cœur est presque blanc, les bords prennent la couleur, la fin s'efface.
	var degrade: Gradient = _rampe.gradient
	degrade.offsets = PackedFloat32Array([0.0, 0.15, 0.5, 1.0])
	degrade.colors = PackedColorArray([
		Color(couleur.lightened(0.55), 0.0),
		Color(couleur.lightened(0.3), 0.5),
		Color(couleur, 0.32),
		Color(couleur.darkened(0.7), 0.0),
	])
	_lumiere.light_color = couleur.lerp(Color.WHITE, 0.15)
	var process: ParticleProcessMaterial = _braises.process_material
	(process.color_ramp as GradientTexture1D).gradient.set_color(0, couleur.lerp(Color.WHITE, 0.5))
	(process.color_ramp as GradientTexture1D).gradient.set_color(1, Color(couleur, 0.0))


static func _texture_de_tache() -> GradientTexture2D:
	if _tache == null:
		_tache = GradientTexture2D.new()
		_tache.fill = GradientTexture2D.FILL_RADIAL
		_tache.fill_from = Vector2(0.5, 0.5)
		_tache.fill_to = Vector2(0.5, 0.0)
		_tache.width = 64
		_tache.height = 64
		var degrade := Gradient.new()
		degrade.set_color(0, Color(1, 1, 1, 1))
		degrade.set_color(1, Color(1, 1, 1, 0))
		degrade.add_point(0.45, Color(1, 1, 1, 0.55))
		_tache.gradient = degrade
	return _tache


# Le crépitement du feu, en boucle, en 3D, sans écho (une ambiance).
func _fabriquer_le_crepitement() -> void:
	if sorte in [Sorte.BOUGIES, Sorte.LUSTRE]:
		return
	var son: AudioStream = Sons.boucle("torche_boucle")
	if son == null:
		return
	_crepitement = Sons.creer_un_son_3d(son, VOLUME_CREPITEMENT, DISTANCE_CREPITEMENT)
	_crepitement.bus = Sons.BUS_AMBIANCES
	add_child(_crepitement)
	_crepitement.play(randf() * son.get_length())


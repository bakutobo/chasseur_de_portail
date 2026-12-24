extends Node3D
class_name AmbianceMine
## AmbianceMine : la lumière de la mine, et ce qu'on dessine selon l'endroit.
##
## - habille le décor de ses matières (`MatieresMine`) ;
## - allume les lanternes, les cristaux, les braseros et le fourneau, là où
##   Blender (`mine.py`) a laissé des repères : `Puits_LanterneA_01`... ;
## - pose une faible lueur sur le héros : même dans la galerie noire, on voit
##   toujours le sol à ses pieds et l'ennemi devant lui ;
## - range tout par LIEU et ne montre que celui de la caméra et ses voisins
##   (depuis l'entrée, la fonderie n'est pas dessinée).
##
## Le chaud vient des lanternes et du feu. Le violet, seulement des cristaux.

enum Lieu { ENTREE, PUITS, GALERIE, VEINE, FONDERIE }
const NOMS: Array[String] = ["Entree", "Puits", "Galerie", "Veine", "Fonderie"]
const COULEUR_LANTERNE: Color = Color(1.0, 0.7, 0.42)
const COULEUR_CRISTAL: Color = Color("9b4dff")
const COULEUR_FONTE: Color = Color(1.0, 0.42, 0.13)
const COULEUR_JOUR: Color = Color(0.68, 0.8, 1.0)
## La force et la portée des lanternes de chaque lieu.
const LANTERNES: Array[Vector2] = [Vector2(3.6, 13.0), Vector2(3.0, 12.0), Vector2(2.6, 10.0), Vector2(3.6, 15.0), Vector2(2.6, 13.0)]
## La force et la portée des cristaux de chaque lieu.
const CRISTAUX: Array[Vector2] = [Vector2(1.5, 6.0), Vector2(3.2, 15.0), Vector2(1.3, 5.5), Vector2(2.6, 13.0), Vector2(1.3, 6.0)]
## Les petites pièces ne se dessinent plus au-delà.
const DISTANCE_DES_DETAILS: float = 38.0
const INTERVALLE: float = 0.15
## La poussière en suspension : [lieu, centre, taille, nombre].
const POUSSIERES: Array = [
	[Lieu.ENTREE, Vector3(0, 4, -6), Vector3(14, 8, 30), 140],
	[Lieu.PUITS, Vector3(0, -8, -46), Vector3(30, 34, 30), 420],
	[Lieu.GALERIE, Vector3(12, -15, -86), Vector3(34, 7, 46), 220],
	[Lieu.VEINE, Vector3(24, -16, -130), Vector3(40, 14, 40), 420],
	[Lieu.FONDERIE, Vector3(24, -22, -182), Vector3(30, 10, 30), 220],
]

@export var decor: Node3D

# Pour chaque lieu : tout ce qu'on montre ou qu'on cache ensemble.
var _morceaux: Array[Array] = [[], [], [], [], []]
var _cristaux: Array[OmniLight3D] = []
var _forces: Array[float] = []
var _lieu: int = -1
var _temps: float = 0.0
var _lueur_du_heros: OmniLight3D = null
var _supports: Array[Node3D] = []


func _ready() -> void:
	MatieresMine.habiller(decor)
	for nom: String in NOMS:
		var support := Node3D.new()
		support.name = "Lumieres" + nom
		add_child(support)
		_supports.append(support)
		_morceaux[_supports.size() - 1].append(support)
	_ranger_le_decor()
	_allumer()
	_poser_la_poussiere()
	_lueur_du_heros = _lampe(self, Vector3.ZERO, Color(1.0, 0.82, 0.62), 0.85, 8.5)
	_lueur_du_heros.light_specular = 0.1
	_lueur_du_heros.light_volumetric_fog_energy = 0.0
	_lueur_du_heros.distance_fade_enabled = false


func _process(delta: float) -> void:
	var t: float = Time.get_ticks_msec() / 1000.0
	for i: int in _cristaux.size():
		_cristaux[i].light_energy = _forces[i] * (0.86 + 0.14 * sin(t * 1.1 + i * 1.7))
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	_lueur_du_heros.visible = heros != null
	if heros != null:
		_lueur_du_heros.global_position = heros.global_position + Vector3.UP * 2.4
	_temps -= delta
	if _temps > 0.0:
		return
	_temps = INTERVALLE
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera != null:
		montrer_autour(camera.global_position)


## Le lieu où se trouve un point de la mine.
static func lieu_de(p: Vector3) -> Lieu:
	if p.z > -30.0:
		return Lieu.ENTREE
	if p.z > -62.2:
		return Lieu.PUITS
	if p.z > -109.6:
		return Lieu.GALERIE
	return Lieu.VEINE if p.z > -166.8 else Lieu.FONDERIE


## La lumière la plus proche de `p`, à moins de deux mètres (la lampe d'un pilier).
func lampe_pres_de(p: Vector3) -> Light3D:
	var trouvee: Light3D = null
	var distance: float = 2.0
	for lampe: Node in find_children("*", "OmniLight3D", true, false):
		var ecart: float = (lampe as Node3D).global_position.distance_to(p)
		if ecart < distance:
			distance = ecart
			trouvee = lampe as Light3D
	return trouvee


## Montre le lieu de `p` et ce qu'on peut en voir ; cache le reste.
func montrer_autour(p: Vector3) -> void:
	var lieu: Lieu = lieu_de(p)
	var debut: int = maxi(0, lieu - 1)
	var fin: int = mini(NOMS.size() - 1, lieu + 1)
	# La galerie fait deux coudes : d'un bout, on ne voit pas ce qui suit l'autre.
	if lieu == Lieu.GALERIE:
		if p.z > -81.0:
			fin = Lieu.GALERIE
		elif p.x > 6.0:
			debut = Lieu.GALERIE
	var cle: int = debut * 10 + fin
	if cle == _lieu:
		return
	_lieu = cle
	for i: int in _morceaux.size():
		for noeud: Node3D in _morceaux[i]:
			noeud.visible = i >= debut and i <= fin


func _ranger_le_decor() -> void:
	for maillage: MeshInstance3D in decor.find_children("*", "MeshInstance3D", true, false):
		var nom: String = maillage.name
		for i: int in NOMS.size():
			if nom.ends_with("_" + NOMS[i]):
				_morceaux[i].append(maillage)
		if nom.begins_with("Details"):
			maillage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif nom.begins_with("Roche"):
			# Une paroi n'a qu'une face : la lumière passerait au travers.
			maillage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED


func _allumer() -> void:
	for repere: Node3D in decor.find_children("*_*", "Node3D", true, false):
		if repere is VisualInstance3D or repere is CollisionObject3D:
			continue
		var lieu: int = NOMS.find(String(repere.name).get_slice("_", 0))
		if lieu < 0:
			continue
		var p: Vector3 = repere.global_position
		match String(repere.name).get_slice("_", 1):
			"LanterneA":
				_lampe(_supports[lieu], p, COULEUR_LANTERNE, LANTERNES[lieu].x, LANTERNES[lieu].y)
			"Cristal":
				var lueur: OmniLight3D = _lampe(_supports[lieu], p, COULEUR_CRISTAL, CRISTAUX[lieu].x, CRISTAUX[lieu].y)
				lueur.light_volumetric_fog_energy = 1.8
				_cristaux.append(lueur)
				_forces.append(lueur.light_energy)
			"Coulee":
				_lampe(_supports[lieu], p, COULEUR_FONTE, 3.6, 15.0)
			"Brasero":
				_feu(lieu, p, Flamme.Sorte.BRASERO)
			"FeuDuFourneau":
				_feu(lieu, p + Vector3(0, -0.6, -0.9), Flamme.Sorte.CHEMINEE)
				var foyer: OmniLight3D = _lampe(_supports[lieu], p + Vector3(0, 2.0, 1.2), COULEUR_FONTE, 7.0, 26.0)
				foyer.shadow_enabled = true
				foyer.shadow_bias = 0.08
			"Jour":
				_poser_le_jour(lieu, p)


func _lampe(parent: Node3D, p: Vector3, couleur: Color, force: float, portee: float) -> OmniLight3D:
	var lampe := OmniLight3D.new()
	lampe.light_color = couleur
	lampe.light_energy = force
	lampe.omni_range = portee
	lampe.omni_attenuation = 1.2
	lampe.light_specular = 0.6
	lampe.light_volumetric_fog_energy = 1.0
	lampe.distance_fade_enabled = true
	lampe.distance_fade_begin = 48.0
	lampe.distance_fade_length = 14.0
	parent.add_child(lampe)
	lampe.global_position = p
	return lampe


func _feu(lieu: int, p: Vector3, sorte: Flamme.Sorte) -> void:
	var feu: Flamme = Flamme.creer(sorte)
	feu.couleur = Color(1.0, 0.36, 0.08)
	_supports[lieu].add_child(feu)
	feu.global_position = p


# Le puits monte jusqu'au chevalement : un peu de jour pâle tombe dans le vide et
# dessine les passerelles.
func _poser_le_jour(lieu: int, p: Vector3) -> void:
	var jour := SpotLight3D.new()
	jour.light_color = COULEUR_JOUR
	jour.light_energy = 9.0
	jour.spot_range = 50.0
	jour.spot_angle = 24.0
	jour.spot_attenuation = 0.7
	jour.spot_angle_attenuation = 0.8
	jour.light_volumetric_fog_energy = 2.4
	jour.shadow_enabled = true
	_supports[lieu].add_child(jour)
	jour.global_position = p
	jour.rotation = Vector3(-PI / 2.0, 0.0, 0.0)


func _poser_la_poussiere() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.024
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = Flamme._texture_de_tache()
	quad.material = matiere
	for fiche: Array in POUSSIERES:
		var taille: Vector3 = fiche[2]
		var process := ParticleProcessMaterial.new()
		process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		process.emission_box_extents = taille / 2.0
		process.spread = 180.0
		process.initial_velocity_min = 0.02
		process.initial_velocity_max = 0.1
		process.gravity = Vector3(0.0, -0.006, 0.0)
		process.turbulence_enabled = true
		process.turbulence_noise_strength = 0.25
		process.scale_min = 0.5
		process.scale_max = 1.5
		var rampe := GradientTexture1D.new()
		rampe.gradient = Gradient.new()
		rampe.gradient.offsets = PackedFloat32Array([0.0, 0.2, 0.8, 1.0])
		rampe.gradient.colors = PackedColorArray([Color(0.9, 0.8, 0.7, 0.0), Color(0.9, 0.8, 0.7, 0.28),
				Color(0.9, 0.8, 0.7, 0.28), Color(0.9, 0.8, 0.7, 0.0)])
		process.color_ramp = rampe
		var poussiere := GPUParticles3D.new()
		poussiere.amount = fiche[3]
		poussiere.lifetime = 14.0
		poussiere.preprocess = 14.0
		poussiere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		poussiere.visibility_aabb = AABB(-taille / 2.0, taille)
		poussiere.process_material = process
		poussiere.draw_pass_1 = quad
		_supports[fiche[0]].add_child(poussiere)
		poussiere.global_position = fiche[1]

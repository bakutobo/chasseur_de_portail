extends StaticBody3D
class_name PilierFonderie
## PilierFonderie : un des quatre piliers de la fonderie, que le boss peut casser.
##
## Entier, c'est un pilier de maçonnerie : on se cache derrière, et la chaîne du
## Contremaître s'arrête dessus. Quand sa masse le touche (`casser`), le milieu
## éclate : les pierres et les cercles de fer tombent, la lampe s'éteint. Il
## reste une souche au sol et un moignon pendu au plafond. Il ne sert qu'une fois.
##
## Les morceaux sont découpés à l'avance dans Blender (`pilier_casse.glb`, fait
## par `mine.py`) et préparés au chargement : au moment du choc, il n'y a plus
## qu'à les lâcher.

## Annoncé au moment où il casse (pour sonner le boss qui l'a frappé).
signal casse(pilier: PilierFonderie)

const MORCEAUX: PackedScene = preload("res://assets/modeles/decor/mine/pilier_casse.glb")
const LARGEUR: float = 2.2
const HAUTEUR: float = 13.0
## Ce qui reste au sol arrête encore les pas, mais plus les coups.
const HAUTEUR_DE_LA_SOUCHE: float = 1.1
## La masse touche le pilier si elle passe à moins de tant de mètres de son axe.
const RAYON_DE_TOUCHE: float = 1.9
## La couche 12 : les objets qui bougent (voir `ObjetPhysique`).
const COUCHE_DES_BLOCS: int = 1 << 11
const COUCHE_DES_ENNEMIS: int = 1 << 2
const DENSITE: float = 900.0
## L'élan des pierres : vers celui qui a frappé, un peu au hasard.
const ELAN: float = 2.6
const HASARD: float = 1.6
## Elles restent peu, puis s'enfoncent dans le sol : le boss sonné doit se voir.
const DUREE_DES_BLOCS: float = 2.1
const DUREE_DE_L_ENFONCEMENT: float = 1.1
## La taille d'un gros bloc : le tas s'enfonce de sa hauteur, plus ça.
const TAILLE_D_UN_BLOC: float = 1.6
const SECOUSSE: float = 0.8
const COULEUR_POUSSIERE: Color = Color(0.72, 0.67, 0.62, 0.42)
## Les petits éclats qui sautent avec les blocs.
const NOMBRE_D_ECLATS: int = 90
## Les deux morceaux qui restent en place.
const FIXES: Array[StringName] = [&"Souche", &"Moignon"]

## Une bouffée de fumée : la même image pour tous les piliers.
const COTE_DE_LA_FUMEE: int = 96

static var _image_de_fumee: ImageTexture = null

var est_casse: bool = false

var _entier: MeshInstance3D = null
var _lampe: Light3D = null
var _forme: CollisionShape3D = null
var _debris: Node3D = null
var _blocs: Array[RigidBody3D] = []


## Fabrique le corps solide d'un pilier et cache ses morceaux dedans.
## `entier` : son dessin dans `mine.glb` ; `lampe` : la lumière accrochée dessus.
static func poser(parent: Node3D, pied: Vector3, entier: MeshInstance3D, lampe: Light3D) -> PilierFonderie:
	var pilier := PilierFonderie.new()
	pilier.name = "Pilier"
	pilier._entier = entier
	pilier._lampe = lampe
	parent.add_child(pilier, true)
	pilier.global_position = pied
	return pilier


## Montre en tout petit, à `devant`, un pilier cassé, sa poussière et ses éclats :
## la carte graphique les prépare au chargement. Sans ça, l'image se figeait une
## seconde au premier pilier cassé (voir `Prechauffage`, qui efface l'aperçu).
static func montrer_un_apercu(parent: Node3D, devant: Vector3) -> Node3D:
	var apercu := Node3D.new()
	parent.add_child(apercu)
	apercu.global_position = devant
	apercu.scale = Vector3.ONE * 0.01
	var morceaux: Node3D = MORCEAUX.instantiate() as Node3D
	apercu.add_child(morceaux)
	for maillage: MeshInstance3D in morceaux.find_children("*", "MeshInstance3D", true, false):
		MatieresMine.habiller_un(maillage, maillage.name not in FIXES)
	for jet: GPUParticles3D in [_jet_de_poussiere(8, Vector3.ONE), _jet_d_eclats()]:
		apercu.add_child(jet)
		jet.emitting = true
	return apercu


func _ready() -> void:
	_fumee()   # calculée au chargement, pas au moment du choc
	collision_layer = 1
	collision_mask = 0
	_forme = CollisionShape3D.new()
	_forme.shape = BoxShape3D.new()
	add_child(_forme)
	_donner_la_hauteur(HAUTEUR)
	_preparer_les_morceaux()


## Vrai si un coup donné à `point` (le bout de la masse) touche ce pilier.
func est_touche_par(point: Vector3) -> bool:
	var ecart: Vector3 = point - global_position
	return not est_casse and Vector2(ecart.x, ecart.z).length() <= RAYON_DE_TOUCHE


## Le pilier éclate. Les pierres tombent du côté de `depuis`, celui qui a frappé.
func casser(depuis: Vector3) -> void:
	if est_casse:
		return
	est_casse = true
	_entier.mesh = null   # pas `visible` : `AmbianceMine` le remettrait
	_debris.visible = true
	_donner_la_hauteur(HAUTEUR_DE_LA_SOUCHE)
	if is_instance_valid(_lampe):
		_lampe.visible = false
	var vers: Vector3 = depuis - global_position
	vers.y = 0.0
	vers = vers.normalized()
	for bloc: RigidBody3D in _blocs:
		bloc.process_mode = Node.PROCESS_MODE_INHERIT
		bloc.freeze = false
		bloc.linear_velocity = vers * ELAN + Vector3(randf_range(-HASARD, HASARD), randf_range(0.0, 1.0),
				randf_range(-HASARD, HASARD))
		bloc.angular_velocity = Vector3(randf(), randf(), randf()) * 3.0 - Vector3.ONE * 1.5
	_soulever_la_poussiere()
	Rythme.secouer(SECOUSSE)
	Sons.jouer("eboulement", global_position + Vector3.UP * 3.0)
	casse.emit(self)
	var suite: Tween = create_tween()
	suite.tween_interval(DUREE_DES_BLOCS)
	suite.tween_callback(_enfoncer_les_blocs)


func _donner_la_hauteur(hauteur: float) -> void:
	(_forme.shape as BoxShape3D).size = Vector3(LARGEUR, hauteur, LARGEUR)
	_forme.position.y = hauteur / 2.0


# La souche et le moignon restent ; chaque bloc devient un corps qui dort.
func _preparer_les_morceaux() -> void:
	_debris = MORCEAUX.instantiate() as Node3D
	_debris.visible = false
	add_child(_debris)
	for maillage: MeshInstance3D in _debris.find_children("*", "MeshInstance3D", true, false):
		var est_fixe: bool = maillage.name in FIXES
		MatieresMine.habiller_un(maillage, not est_fixe)
		if est_fixe:
			continue
		var boite: AABB = maillage.get_aabb()
		var centre: Vector3 = boite.get_center()
		var bloc := RigidBody3D.new()
		bloc.collision_layer = COUCHE_DES_BLOCS
		bloc.collision_mask = 1 | COUCHE_DES_ENNEMIS | COUCHE_DES_BLOCS   # elles rebondissent sur le boss
		bloc.freeze = true
		bloc.process_mode = Node.PROCESS_MODE_DISABLED
		bloc.mass = maxf(20.0, boite.get_volume() * 0.5 * DENSITE)
		var forme := CollisionShape3D.new()
		forme.shape = maillage.mesh.create_convex_shape(true, false)
		forme.position = -centre
		bloc.add_child(forme)
		_debris.add_child(bloc)
		bloc.position = centre
		maillage.reparent(bloc, false)
		maillage.position = -centre
		_blocs.append(bloc)


func _enfoncer_les_blocs() -> void:
	# Le tas entier descend d'autant : sinon, les pierres du dessus
	# disparaîtraient en l'air.
	var profondeur: float = TAILLE_D_UN_BLOC
	for bloc: RigidBody3D in _blocs:
		profondeur = maxf(profondeur, bloc.global_position.y - global_position.y + TAILLE_D_UN_BLOC)
	var fin: Tween = create_tween().set_parallel()
	for bloc: RigidBody3D in _blocs:
		bloc.freeze = true
		bloc.collision_layer = 0
		fin.tween_property(bloc, "global_position:y", bloc.global_position.y - profondeur, DUREE_DE_L_ENFONCEMENT) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	fin.chain().tween_callback(func() -> void:
		for bloc: RigidBody3D in _blocs:
			bloc.queue_free()
		_blocs.clear())


func _soulever_la_poussiere() -> void:
	# Le nuage qui sort du pilier, puis celui que les pierres soulèvent au sol.
	_lancer(_jet_de_poussiere(80, Vector3(1.2, 3.6, 1.2)), 4.5, 0.0)
	_lancer(_jet_de_poussiere(70, Vector3(2.6, 0.3, 2.6)), 0.8, 0.55)
	_lancer(_jet_d_eclats(), 3.6, 0.0)


static func _jet_de_poussiere(nombre: int, etendue: Vector3) -> GPUParticles3D:
	var mouvement := ParticleProcessMaterial.new()
	mouvement.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mouvement.emission_box_extents = etendue
	mouvement.spread = 180.0
	mouvement.flatness = 0.6
	mouvement.initial_velocity_min = 0.8
	mouvement.initial_velocity_max = 4.2
	mouvement.damping_min = 1.2
	mouvement.damping_max = 2.4
	mouvement.gravity = Vector3(0.0, -0.35, 0.0)
	mouvement.angle_max = 360.0
	mouvement.scale_min = 0.8
	mouvement.scale_max = 2.4
	var fondu := Gradient.new()
	fondu.set_color(0, COULEUR_POUSSIERE)
	fondu.set_color(1, Color(COULEUR_POUSSIERE, 0.0))
	fondu.add_point(0.35, Color(COULEUR_POUSSIERE, COULEUR_POUSSIERE.a * 0.6))
	var degrade := GradientTexture1D.new()
	degrade.gradient = fondu
	mouvement.color_ramp = degrade
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.vertex_color_use_as_albedo = true
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.albedo_texture = _fumee()
	# La salle éclaire la poussière des deux côtés ; pas de bord net dans les murs.
	matiere.backlight_enabled = true
	matiere.backlight = Color(0.5, 0.5, 0.5)
	matiere.proximity_fade_enabled = true
	matiere.proximity_fade_distance = 0.8
	var carre := QuadMesh.new()
	carre.size = Vector2.ONE * 2.8
	carre.material = matiere
	return _jet(carre, mouvement, nombre, 3.6)


static func _jet_d_eclats() -> GPUParticles3D:
	var mouvement := ParticleProcessMaterial.new()
	mouvement.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mouvement.emission_box_extents = Vector3(1.1, 2.6, 1.1)
	mouvement.direction = Vector3.UP
	mouvement.spread = 100.0
	mouvement.initial_velocity_min = 1.5
	mouvement.initial_velocity_max = 6.5
	mouvement.angular_velocity_max = 500.0
	mouvement.particle_flag_rotate_y = true
	mouvement.scale_min = 0.35
	mouvement.scale_max = 1.5
	var eclat := PrismMesh.new()
	eclat.size = Vector3(0.16, 0.12, 0.13)
	eclat.material = MatieresMine.matiere("CoeurDePierre")
	return _jet(eclat, mouvement, NOMBRE_D_ECLATS, 1.6)


# Un jet de particules, prêt à partir une seule fois.
static func _jet(dessin: Mesh, mouvement: ParticleProcessMaterial, nombre: int, duree: float) -> GPUParticles3D:
	var jet := GPUParticles3D.new()
	jet.amount = nombre
	jet.lifetime = duree
	jet.one_shot = true
	jet.explosiveness = 0.85
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jet.visibility_aabb = AABB(Vector3(-9, -6, -9), Vector3(18, 16, 18))
	jet.process_material = mouvement
	jet.draw_pass_1 = dessin
	jet.emitting = false
	return jet


# Il part après `attente` secondes et s'efface tout seul.
func _lancer(jet: GPUParticles3D, hauteur: float, attente: float) -> void:
	add_child(jet)
	jet.position.y = hauteur
	jet.finished.connect(jet.queue_free)
	var depart: Tween = create_tween()
	depart.tween_interval(attente)
	depart.tween_callback(jet.set_emitting.bind(true))


# Une tache ronde rongée par un bruit : des volutes, pas des boules.
static func _fumee() -> ImageTexture:
	if _image_de_fumee == null:
		var bruit := FastNoiseLite.new()
		bruit.frequency = 0.035
		bruit.fractal_octaves = 4
		var image: Image = Image.create_empty(COTE_DE_LA_FUMEE, COTE_DE_LA_FUMEE, true, Image.FORMAT_RGBA8)
		var milieu: float = COTE_DE_LA_FUMEE / 2.0
		for y: int in COTE_DE_LA_FUMEE:
			for x: int in COTE_DE_LA_FUMEE:
				var au_bord: float = minf(Vector2(x + 0.5 - milieu, y + 0.5 - milieu).length() / milieu, 1.0)
				var volute: float = bruit.get_noise_2d(x, y) * 0.9 + 0.62
				image.set_pixel(x, y, Color(1, 1, 1, clampf(volute * (1.0 - au_bord) - 0.12 * au_bord, 0.0, 1.0)))
		image.generate_mipmaps()
		_image_de_fumee = ImageTexture.create_from_image(image)
	return _image_de_fumee

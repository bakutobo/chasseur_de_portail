extends RigidBody3D
class_name ObjetPhysique
## ObjetPhysique : un petit objet de la ville qu'on peut pousser, et parfois
## casser (pot de fleurs, tonneau, caisse, sac).
##
## LE CORPS. C'est un `RigidBody3D` : Godot (avec Jolt) le fait tomber, rouler,
## basculer, selon sa masse. Le héros, les créatures et les habitants le
## POUSSENT en passant, mais ne sont pas arrêtés par lui : il est sur une
## couche à part (`COUCHE`) que leurs corps ne regardent pas, alors que lui
## les regarde. Résultat : un tonneau lourd bouge à peine, un pot glisse.
##
## LA CASSE. Les objets cassables emportent leurs morceaux, découpés à
## l'avance dans Blender (`ville_accueil.py`, `decouper`). Un coup d'épée
## (`casser`) remplace l'objet par ses morceaux, qui partent dans le sens du
## coup, tombent, puis disparaissent en douceur. Un peu de poussière, un son.
##
## Les habitants le contournent : il porte un « obstacle d'évitement ».
## Une fois cassé, il ne bloque plus rien.

## La couche 12 : les objets qui bougent.
const COUCHE: int = 1 << 11
## Ce que l'objet touche : le décor, le héros, les créatures, les autres objets.
const MASQUE: int = 1 | 2 | 4 | (1 << 11)
## La masse de chaque sorte d'objet (kg) et le son de sa casse (`Sons`).
const SORTES: Dictionary = {
	"pot": {"masse": 6.0, "son": "casse_poterie"},
	"caisse": {"masse": 22.0, "son": "casse_bois"},
	"tonneau": {"masse": 55.0, "son": "casse_bois"},
	"sac": {"masse": 15.0, "son": ""},
}
## Les morceaux : leur élan, puis combien de temps ils restent, et leur fondu.
const ELAN_DES_MORCEAUX: float = 3.0
const SAUT_DES_MORCEAUX: float = 1.8
const DUREE_DES_MORCEAUX: float = 3.5
const DUREE_DU_FONDU: float = 0.8
const COULEUR_POUSSIERE: Color = Color(0.62, 0.55, 0.45, 0.4)
## Le choc de la casse : un arrêt sur image très court et une petite secousse.
const ARRET_DE_LA_CASSE: float = 0.045
const SECOUSSE_DE_LA_CASSE: float = 0.18
## Les éclats (bois ou terre cuite) : combien, leur taille, leur vitesse.
const NOMBRE_D_ECLATS: int = 18
const TAILLE_D_ECLAT: Vector3 = Vector3(0.06, 0.025, 0.1)
const ELAN_DES_ECLATS: float = 4.5
const DUREE_DES_ECLATS: float = 1.8
## Un pot renverse sa terre et ses feuilles.
const COULEUR_TERRE: Color = Color(0.33, 0.24, 0.16)
const COULEUR_FEUILLES: Color = Color(0.3, 0.42, 0.18)

var sorte: String = "pot"
var _morceaux: Array[MeshInstance3D] = []
# La forme de chaque morceau, calculée au chargement (la calculer au moment du
# coup figeait le jeu près d'une demi-seconde).
# Sans « simplifier » (2e argument de `create_convex_shape` à faux) : la
# simplification coûtait 6 secondes pour les 95 objets de la ville, à chaque
# arrivée en ville (le gros freeze au retour du château). Ces petits objets
# ont peu de sommets : la forme exacte coûte 0,02 s en tout.
var _formes_des_morceaux: Array[Shape3D] = []
# La poussière : une seule matière, partagée et préparée au chargement.
static var _poussiere: Array = []
# Le mouvement des éclats (partagé) ; leur forme est faite par sorte d'objet.
static var _mouvement_eclats: ParticleProcessMaterial = null
static var _formes_eclats: Dictionary = {}
var _est_casse: bool = false
# Le raclement d'un tonneau ou d'une caisse poussé : une fois par poussée,
# pas en boucle (il faut que l'objet se soit arrêté avant d'en rejouer un).
const VITESSE_DU_RACLEMENT: float = 1.2
const VITESSE_DE_L_ARRET: float = 0.3
var _racle: bool = false


## Fabrique l'objet physique à partir d'un objet du fichier Blender
## (`Objet_<sorte>_<n>`, avec ses morceaux `..._morceau_<k>` dedans).
static func depuis(modele: Node3D) -> ObjetPhysique:
	var objet: ObjetPhysique = ObjetPhysique.new()
	objet.name = modele.name
	objet.sorte = String(modele.name).get_slice("_", 1)
	var fiche: Dictionary = SORTES.get(objet.sorte, SORTES["caisse"])
	objet.mass = fiche["masse"]
	objet.collision_layer = COUCHE
	objet.collision_mask = MASQUE
	objet.add_to_group(&"objets_physiques")
	var dessin: MeshInstance3D = modele as MeshInstance3D
	if dessin == null:
		dessin = modele.find_children("*", "MeshInstance3D", false, false)[0]
	for enfant: Node in modele.get_children():
		if enfant is MeshInstance3D and String(enfant.name).contains("_morceau_"):
			objet._morceaux.append(enfant)
	var forme: CollisionShape3D = CollisionShape3D.new()
	forme.shape = dessin.mesh.create_convex_shape(true, false)
	objet.add_child(forme)
	var copie: MeshInstance3D = MeshInstance3D.new()
	copie.name = "Dessin"
	copie.mesh = dessin.mesh
	objet.add_child(copie)
	for morceau: MeshInstance3D in objet._morceaux:
		morceau.get_parent().remove_child(morceau)
		morceau.visible = false
		objet.add_child(morceau)
		objet._formes_des_morceaux.append(morceau.mesh.create_convex_shape(true, false))
	var evite: NavigationObstacle3D = NavigationObstacle3D.new()
	evite.radius = dessin.get_aabb().size.length() * 0.35
	evite.avoidance_enabled = true
	objet.add_child(evite)
	return objet


## Vrai si cet objet peut se casser.
func est_cassable() -> bool:
	return not _morceaux.is_empty() and not _est_casse


## Casse l'objet. `direction` : le sens du coup (les morceaux partent par là).
func casser(direction: Vector3) -> void:
	if not est_cassable():
		return
	_est_casse = true
	var fiche: Dictionary = SORTES.get(sorte, {})
	if fiche.get("son", "") != "":
		Sons.jouer(fiche["son"], global_position)
	_souffle_de_poussiere()
	_projeter_les_eclats(direction)
	if sorte == "pot":
		_projeter_les_eclats(direction, COULEUR_TERRE, 14)
		_projeter_les_eclats(direction, COULEUR_FEUILLES, 8)
	Rythme.figer(ARRET_DE_LA_CASSE)
	Rythme.secouer(SECOUSSE_DE_LA_CASSE)
	for numero: int in _morceaux.size():
		var morceau: MeshInstance3D = _morceaux[numero]
		var corps: RigidBody3D = RigidBody3D.new()
		corps.mass = maxf(0.5, mass / _morceaux.size())
		corps.collision_layer = COUCHE
		corps.collision_mask = 1 | (1 << 11)
		var forme: CollisionShape3D = CollisionShape3D.new()
		forme.shape = _formes_des_morceaux[numero]
		corps.add_child(forme)
		var dessin: MeshInstance3D = MeshInstance3D.new()
		dessin.mesh = morceau.mesh
		corps.add_child(dessin)
		get_parent().add_child(corps)
		corps.global_transform = morceau.global_transform
		# Chaque morceau part du centre vers l'extérieur, et dans le sens du coup.
		var dehors: Vector3 = morceau.global_transform * morceau.mesh.get_aabb().get_center() - global_position
		dehors.y = 0.0
		corps.linear_velocity = (direction.normalized() + dehors.normalized() * 0.6) * ELAN_DES_MORCEAUX \
				+ Vector3.UP * SAUT_DES_MORCEAUX * randf_range(0.5, 1.0)
		corps.angular_velocity = Vector3(randf_range(-6, 6), randf_range(-6, 6), randf_range(-6, 6))
		_faire_disparaitre(corps)
	queue_free()


# Après quelques secondes, le morceau rapetisse et s'en va.
func _faire_disparaitre(corps: RigidBody3D) -> void:
	var fin: Tween = corps.create_tween()
	fin.tween_interval(DUREE_DES_MORCEAUX + randf_range(0.0, 0.8))
	fin.tween_callback(func() -> void: corps.freeze = true)
	fin.tween_property(corps, "scale", Vector3.ONE * 0.01, DUREE_DU_FONDU).set_trans(Tween.TRANS_SINE)
	fin.tween_callback(corps.queue_free)


## Prépare la poussière une fois (au chargement de la ville), et la montre
## une fois sous le sol : Godot compile ses dessins à ce moment-là, et pas au
## premier objet cassé.
static func prechauffer(parent: Node3D) -> void:
	if _poussiere.is_empty():
		_poussiere = _fabriquer_la_poussiere()
	var essai: GPUParticles3D = _nuage()
	parent.add_child(essai)
	essai.position = Vector3(0.0, -50.0, 0.0)
	essai.emitting = true
	essai.finished.connect(essai.queue_free)
	# Les éclats aussi (leur mouvement est partagé par tous les objets).
	var eclats: GPUParticles3D = GPUParticles3D.new()
	eclats.amount = 2
	eclats.lifetime = 0.2
	eclats.one_shot = true
	eclats.process_material = _le_mouvement_des_eclats()
	eclats.draw_pass_1 = BoxMesh.new()
	parent.add_child(eclats)
	eclats.position = Vector3(0.0, -50.0, 0.0)
	eclats.emitting = true
	eclats.finished.connect(eclats.queue_free)


# Un petit nuage de poussière qui retombe vite (pas d'effet de dessin animé).
func _souffle_de_poussiere() -> void:
	var nuage: GPUParticles3D = _nuage()
	get_parent().add_child(nuage)
	nuage.global_position = global_position + Vector3.UP * 0.4
	nuage.emitting = true
	nuage.finished.connect(nuage.queue_free)


static func _nuage() -> GPUParticles3D:
	if _poussiere.is_empty():
		_poussiere = _fabriquer_la_poussiere()
	var nuage: GPUParticles3D = GPUParticles3D.new()
	nuage.amount = 36
	nuage.lifetime = 1.6
	nuage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	nuage.one_shot = true
	nuage.explosiveness = 0.9
	nuage.process_material = _poussiere[0]
	nuage.draw_pass_1 = _poussiere[1]
	return nuage


static func _fabriquer_la_poussiere() -> Array:
	var processus: ParticleProcessMaterial = ParticleProcessMaterial.new()
	processus.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	processus.emission_sphere_radius = 0.3
	processus.direction = Vector3.UP
	processus.spread = 85.0
	processus.initial_velocity_min = 0.6
	processus.initial_velocity_max = 2.0
	processus.gravity = Vector3(0.0, -0.6, 0.0)
	processus.damping_min = 2.0
	processus.damping_max = 3.5
	processus.scale_min = 0.7
	processus.scale_max = 1.6
	# Chaque grain de poussière grossit en s'étalant.
	var grossit: Curve = Curve.new()
	grossit.add_point(Vector2(0.0, 0.5))
	grossit.add_point(Vector2(1.0, 1.4))
	var courbe: CurveTexture = CurveTexture.new()
	courbe.curve = grossit
	processus.scale_curve = courbe
	var rampe: GradientTexture1D = GradientTexture1D.new()
	rampe.gradient = Gradient.new()
	rampe.gradient.set_color(0, COULEUR_POUSSIERE)
	rampe.gradient.set_color(1, Color(COULEUR_POUSSIERE, 0.0))
	processus.color_ramp = rampe
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * 0.5
	var matiere: StandardMaterial3D = StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	# Éclairée par le soleil (pas une tache plate), aux bords doux.
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	var tache: GradientTexture2D = GradientTexture2D.new()
	tache.fill = GradientTexture2D.FILL_RADIAL
	tache.fill_from = Vector2(0.5, 0.5)
	tache.fill_to = Vector2(1.0, 0.5)
	var bord: Gradient = Gradient.new()
	bord.set_color(0, Color.WHITE)
	bord.set_color(1, Color(1, 1, 1, 0))
	tache.gradient = bord
	matiere.albedo_texture = tache
	quad.material = matiere
	return [processus, quad]


func _physics_process(_delta: float) -> void:
	if sorte != "tonneau" and sorte != "caisse":
		return
	var vitesse: float = Vector2(linear_velocity.x, linear_velocity.z).length()
	if not _racle and vitesse > VITESSE_DU_RACLEMENT:
		_racle = true
		Sons.jouer("pousse_bois", global_position)
	elif _racle and vitesse < VITESSE_DE_L_ARRET:
		_racle = false


# Des éclats de l'objet (sa propre matière : bois ou terre cuite) qui partent
# dans le sens du coup et retombent. `couleur` : à la place de sa matière
# (la terre et les feuilles d'un pot).
func _projeter_les_eclats(direction: Vector3, couleur: Color = Color(0, 0, 0, 0), nombre: int = NOMBRE_D_ECLATS) -> void:
	var eclats: GPUParticles3D = GPUParticles3D.new()
	eclats.amount = nombre
	eclats.lifetime = DUREE_DES_ECLATS
	eclats.one_shot = true
	eclats.explosiveness = 1.0
	eclats.process_material = _le_mouvement_des_eclats()
	eclats.draw_pass_1 = _forme_d_eclat(couleur)
	get_parent().add_child(eclats)
	eclats.global_position = global_position + Vector3.UP * 0.4
	# Le nuage d'éclats part dans le sens du coup (et un peu vers le haut).
	var a_plat: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if not a_plat.is_zero_approx():
		eclats.look_at(eclats.global_position + a_plat.normalized() + Vector3.UP * 0.6, Vector3.UP)
	eclats.collision_base_size = TAILLE_D_ECLAT.y
	eclats.emitting = true
	eclats.finished.connect(eclats.queue_free)
	# Un sol invisible, pour les éclats seulement : ils y rebondissent et y
	# restent couchés au lieu de passer à travers les pavés.
	var sol: GPUParticlesCollisionBox3D = GPUParticlesCollisionBox3D.new()
	sol.size = Vector3(8.0, 0.4, 8.0)
	get_parent().add_child(sol)
	sol.global_position = Vector3(global_position.x, global_position.y - 0.2, global_position.z)
	eclats.finished.connect(sol.queue_free)


static func _le_mouvement_des_eclats() -> ParticleProcessMaterial:
	if _mouvement_eclats != null:
		return _mouvement_eclats
	_mouvement_eclats = ParticleProcessMaterial.new()
	_mouvement_eclats.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	_mouvement_eclats.emission_sphere_radius = 0.2
	_mouvement_eclats.direction = Vector3(0, 0, -1)   # vers l'avant du nœud (voir look_at)
	_mouvement_eclats.spread = 55.0
	_mouvement_eclats.initial_velocity_min = ELAN_DES_ECLATS * 0.4
	_mouvement_eclats.initial_velocity_max = ELAN_DES_ECLATS
	_mouvement_eclats.gravity = Vector3(0.0, -12.0, 0.0)
	_mouvement_eclats.angular_velocity_min = -720.0
	_mouvement_eclats.angular_velocity_max = 720.0
	_mouvement_eclats.particle_flag_rotate_y = true
	_mouvement_eclats.collision_mode = ParticleProcessMaterial.COLLISION_RIGID
	_mouvement_eclats.collision_friction = 0.6
	_mouvement_eclats.collision_bounce = 0.25
	_mouvement_eclats.scale_min = 0.5
	_mouvement_eclats.scale_max = 1.4
	# Ils rapetissent à la fin au lieu de disparaître d'un coup.
	var fin: Curve = Curve.new()
	fin.add_point(Vector2(0.0, 1.0))
	fin.add_point(Vector2(0.8, 1.0))
	fin.add_point(Vector2(1.0, 0.0))
	var courbe: CurveTexture = CurveTexture.new()
	courbe.curve = fin
	_mouvement_eclats.scale_curve = courbe
	return _mouvement_eclats


# Un petit éclat plat, de la matière de l'objet (ou d'une couleur donnée).
func _forme_d_eclat(couleur: Color) -> Mesh:
	var cle: String = sorte + str(couleur)
	if _formes_eclats.has(cle):
		return _formes_eclats[cle]
	var forme: BoxMesh = BoxMesh.new()
	forme.size = TAILLE_D_ECLAT
	var dessin: MeshInstance3D = get_node_or_null(^"Dessin") as MeshInstance3D
	if couleur.a > 0.0 or dessin == null or dessin.mesh.surface_get_material(0) == null:
		var matiere: StandardMaterial3D = StandardMaterial3D.new()
		matiere.albedo_color = Color(couleur, 1.0) if couleur.a > 0.0 else Color(0.5, 0.38, 0.26)
		matiere.roughness = 0.9
		forme.material = matiere
	else:
		forme.material = dessin.mesh.surface_get_material(0)
	_formes_eclats[cle] = forme
	return forme

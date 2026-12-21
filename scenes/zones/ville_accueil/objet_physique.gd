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
	nuage.amount = 24
	nuage.lifetime = 1.0
	nuage.one_shot = true
	nuage.explosiveness = 0.9
	nuage.process_material = _poussiere[0]
	nuage.draw_pass_1 = _poussiere[1]
	return nuage


static func _fabriquer_la_poussiere() -> Array:
	var processus: ParticleProcessMaterial = ParticleProcessMaterial.new()
	processus.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	processus.emission_sphere_radius = 0.25
	processus.direction = Vector3.UP
	processus.spread = 80.0
	processus.initial_velocity_min = 0.4
	processus.initial_velocity_max = 1.4
	processus.gravity = Vector3(0.0, -1.0, 0.0)
	processus.damping_min = 1.5
	processus.damping_max = 3.0
	processus.scale_min = 0.6
	processus.scale_max = 1.3
	var rampe: GradientTexture1D = GradientTexture1D.new()
	rampe.gradient = Gradient.new()
	rampe.gradient.set_color(0, COULEUR_POUSSIERE)
	rampe.gradient.set_color(1, Color(COULEUR_POUSSIERE, 0.0))
	processus.color_ramp = rampe
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE * 0.35
	var matiere: StandardMaterial3D = StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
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

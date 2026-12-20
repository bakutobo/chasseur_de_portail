class_name Apparitions
## Apparitions : les façons dont les ennemis du château entrent en scène.
## Plus aucun portail : ils sont déjà là, ou ils sortent des murs.
##
##   STATUE    un garde maudit attend sur son socle, figé comme une armure de
##             décor ; ses yeux s'allument, la poussière tombe, il descend ;
##   SAUT      une créature saute d'un balcon ou d'un rempart et atterrit dans
##             un nuage de poussière ;
##   FISSURE   une fissure de cristal s'embrase et une créature s'en extirpe ;
##   TOMBEAU   le couvercle d'un tombeau glisse et tombe, une créature se
##             dresse et enjambe le bord.
##
## Chaque fonction prend la zone (le parent des créatures), la scène de la
## créature et les points de la mise en scène, et rend la créature. Elle
## appelle `fin` quand la créature est prête à se battre.
## `SalleChateau` s'en sert (voir le tableau SALLES de chateau.gd).

enum Sorte { STATUE, SAUT, FISSURE, TOMBEAU }

const COULEUR_NEANT: Color = Color("9b4dff")
## La statue : elle descend de son socle en tant de secondes.
const DUREE_DESCENTE_SOCLE: float = 0.55
const ECART_DU_SOCLE: float = 1.1
## Le saut : durée du vol, et hauteur de la courbe au-dessus du départ.
const DUREE_SAUT: float = 0.85
const HAUTEUR_SAUT: float = 1.6
## La fissure : la créature met tant de secondes à s'en extirper.
const DUREE_FISSURE: float = 1.3
## Le tombeau.
const DUREE_COUVERCLE: float = 0.7
const DUREE_SE_DRESSER: float = 0.9
const DUREE_ENJAMBER: float = 0.5


## Pose une statue (la créature, figée) : à appeler au chargement de la salle.
static func poser_statue(parent: Node3D, scene: PackedScene, socle: Vector3, regard: Vector3) -> Creature:
	var creature: Creature = _creer(parent, scene, socle, regard)
	creature.jouer_un_geste_de_mise_en_scene(&"repos")
	creature.figer.call_deferred(true)
	return creature


## Réveille une statue posée par `poser_statue`.
static func reveiller_statue(creature: Creature, fin: Callable) -> void:
	var socle: Vector3 = creature.global_position
	var regard: Vector3 = -creature.global_basis.z
	_lueur(creature, socle + Vector3.UP * 2.2, 0.8)
	_poussiere(creature.get_parent(), socle + Vector3.UP * 1.6, 0.6, 30)
	Sons.jouer("garde_eveil", socle)
	creature.figer(false)
	creature.jouer_un_geste_de_mise_en_scene(&"apparition")
	var en_bas: Vector3 = Vector3(socle.x, socle.y - 0.5, socle.z) + regard * ECART_DU_SOCLE
	var descente: Tween = creature.create_tween()
	descente.tween_interval(0.5)
	descente.tween_property(creature, "global_position", en_bas, DUREE_DESCENTE_SOCLE) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	descente.tween_callback(func() -> void:
		Sons.jouer("pas", en_bas)
		_poussiere(creature.get_parent(), en_bas, 0.4, 16)
		_liberer(creature, regard, fin))


## Une créature saute de `depart` (un balcon, un rempart) jusqu'à `arrivee`.
static func sauter(parent: Node3D, scene: PackedScene, depart: Vector3, arrivee: Vector3, fin: Callable) -> Creature:
	var regard: Vector3 = arrivee - depart
	var creature: Creature = _creer(parent, scene, depart, regard)
	creature.jouer_un_geste_de_mise_en_scene(&"apparition")
	var haut: float = maxf(depart.y, arrivee.y) + HAUTEUR_SAUT
	var vol: Tween = creature.create_tween()
	vol.tween_method(func(t: float) -> void:
		var p: Vector3 = depart.lerp(arrivee, t)
		# Une parabole : elle monte un peu, puis tombe de plus en plus vite.
		p.y = (1.0 - t) * (1.0 - t) * depart.y + 2.0 * (1.0 - t) * t * haut + t * t * arrivee.y
		creature.global_position = p, 0.0, 1.0, DUREE_SAUT)
	vol.tween_callback(func() -> void:
		Sons.jouer("impact_lourd", arrivee, -4.0)
		Rythme.secouer(0.15)
		_poussiere(creature.get_parent(), arrivee, 0.8, 34)
		_liberer(creature, regard, fin))
	return creature


## Une fissure de cristal s'embrase ; la créature sort du mur vers `sortie`.
static func sortir_d_une_fissure(parent: Node3D, scene: PackedScene, fissure: Vector3, sortie: Vector3,
		fin: Callable) -> Creature:
	var regard: Vector3 = sortie - fissure
	_lueur(parent, fissure + Vector3.UP * 1.0, 1.4)
	_eclats(parent, fissure + Vector3.UP * 1.0)
	Sons.jouer("fissure", fissure)
	var creature: Creature = _creer(parent, scene, fissure, regard)
	creature.jouer_un_geste_de_mise_en_scene(&"marche", 0.6)
	var sortie_du_mur: Tween = creature.create_tween()
	sortie_du_mur.tween_property(creature, "global_position", sortie, DUREE_FISSURE) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	sortie_du_mur.tween_callback(_liberer.bind(creature, regard, fin))
	return creature


## Le couvercle d'un tombeau glisse et tombe ; une créature se dresse dans le
## tombeau, puis enjambe le bord jusqu'à `sortie`.
static func sortir_d_un_tombeau(parent: Node3D, scene: PackedScene, couvercle: Node3D, sortie: Vector3,
		fin: Callable) -> Creature:
	var fond: Vector3 = couvercle.global_position + Vector3.DOWN * 1.3
	var vers_la_sortie: Vector3 = (sortie - couvercle.global_position) * Vector3(1, 0, 1)
	var glisse: Vector3 = couvercle.global_position + vers_la_sortie.normalized() * 1.1 + Vector3.DOWN * 0.55
	var chute: Tween = couvercle.create_tween().set_parallel()
	chute.tween_property(couvercle, "global_position", glisse, DUREE_COUVERCLE) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var axe: Vector3 = vers_la_sortie.normalized().cross(Vector3.UP)
	chute.tween_property(couvercle, "quaternion", Quaternion(axe, deg_to_rad(-28.0)) * couvercle.quaternion,
			DUREE_COUVERCLE).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	Sons.jouer("grondement", couvercle.global_position, -6.0)
	var creature: Creature = _creer(parent, scene, fond, vers_la_sortie)
	creature.visible = false
	var sequence: Tween = creature.create_tween()
	sequence.tween_interval(DUREE_COUVERCLE)
	sequence.tween_callback(func() -> void:
		Sons.jouer("impact_lourd", glisse)
		Rythme.secouer(0.2)
		_poussiere(parent, glisse, 0.7, 30)
		creature.visible = true
		creature.jouer_un_geste_de_mise_en_scene(&"apparition"))
	sequence.tween_property(creature, "global_position", couvercle.global_position + Vector3.UP * 0.1,
			DUREE_SE_DRESSER).set_trans(Tween.TRANS_SINE)
	sequence.tween_property(creature, "global_position", sortie, DUREE_ENJAMBER) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	sequence.tween_callback(func() -> void:
		_poussiere(parent, sortie, 0.4, 14)
		_liberer(creature, vers_la_sortie, fin))
	return creature


# --- Les outils --------------------------------------------------------------

static func _creer(parent: Node3D, scene: PackedScene, position: Vector3, regard: Vector3) -> Creature:
	var creature: Creature = scene.instantiate() as Creature
	parent.add_child(creature, true)
	creature.global_position = position
	var a_plat := Vector3(regard.x, 0.0, regard.z)
	if not a_plat.is_zero_approx():
		creature.rotation.y = atan2(-a_plat.x, -a_plat.z)
	# Pendant la mise en scène, c'est nous qui la déplaçons : pas de gravité,
	# pas de corps solide, rien ne la touche.
	creature.set_physics_process(false)
	(creature.get_node("Collision") as CollisionShape3D).disabled = true
	return creature


# La créature est arrivée : elle se bat.
static func _liberer(creature: Creature, regard: Vector3, fin: Callable) -> void:
	if not is_instance_valid(creature) or creature.est_mort:
		return
	(creature.get_node("Collision") as CollisionShape3D).disabled = false
	creature.set_physics_process(true)
	creature.reveiller(regard)
	if fin.is_valid():
		fin.call(creature)


# Une lueur violette qui s'allume d'un coup, puis s'éteint.
static func _lueur(parent: Node, position: Vector3, duree: float) -> void:
	var lumiere := OmniLight3D.new()
	lumiere.light_color = COULEUR_NEANT
	lumiere.omni_range = 6.0
	lumiere.light_energy = 0.0
	lumiere.light_volumetric_fog_energy = 2.0
	parent.add_child(lumiere)
	lumiere.global_position = position
	var anime: Tween = lumiere.create_tween()
	anime.tween_property(lumiere, "light_energy", 6.0, 0.12)
	anime.tween_property(lumiere, "light_energy", 0.0, duree)
	anime.tween_callback(lumiere.queue_free)


# Un nuage de poussière (même recette que le claquement des portes).
static func _poussiere(parent: Node, position: Vector3, taille: float, nombre: int) -> void:
	var nuage := GPUParticles3D.new()
	nuage.amount = nombre
	nuage.lifetime = 1.4
	nuage.one_shot = true
	nuage.explosiveness = 0.95
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.4 * taille
	process.direction = Vector3.UP
	process.spread = 90.0
	process.flatness = 0.6
	process.initial_velocity_min = 1.0 * taille
	process.initial_velocity_max = 3.5 * taille
	process.damping_min = 2.5
	process.damping_max = 4.0
	process.gravity = Vector3(0, 0.2, 0)
	process.scale_min = 0.8
	process.scale_max = 2.0
	var rampe := GradientTexture1D.new()
	rampe.gradient = Gradient.new()
	rampe.gradient.set_color(0, Color(0.5, 0.48, 0.46, 0.4))
	rampe.gradient.set_color(1, Color(0.5, 0.48, 0.46, 0.0))
	process.color_ramp = rampe
	nuage.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.8 * taille
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = Flamme._texture_de_tache()
	quad.material = matiere
	nuage.draw_pass_1 = quad
	parent.add_child(nuage)
	nuage.global_position = position + Vector3.UP * 0.2
	nuage.emitting = true
	nuage.finished.connect(nuage.queue_free)


# Des éclats de cristal violet qui jaillissent d'une fissure.
static func _eclats(parent: Node, position: Vector3) -> void:
	var eclats := GPUParticles3D.new()
	eclats.amount = 40
	eclats.lifetime = 1.0
	eclats.one_shot = true
	eclats.explosiveness = 0.9
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.5
	process.spread = 180.0
	process.initial_velocity_min = 2.0
	process.initial_velocity_max = 5.0
	process.gravity = Vector3(0, -6.0, 0)
	process.scale_min = 0.5
	process.scale_max = 1.2
	eclats.process_material = process
	var forme := PrismMesh.new()
	forme.size = Vector3(0.06, 0.16, 0.06)
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.6, 0.3, 1.0)
	matiere.emission_enabled = true
	matiere.emission = COULEUR_NEANT
	matiere.emission_energy_multiplier = 4.0
	forme.material = matiere
	eclats.draw_pass_1 = forme
	parent.add_child(eclats)
	eclats.global_position = position
	eclats.emitting = true
	eclats.finished.connect(eclats.queue_free)

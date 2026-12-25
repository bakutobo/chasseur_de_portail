class_name EclatsDeTerre
## EclatsDeTerre : la terre, les éclats de bois et les feuilles qui sautent quand
## quelque chose sort du sol (la Souche, les ronces semées, les racines du boss).
##
##     EclatsDeTerre.lancer(parent, position_au_sol, 1.0)

static var _motte: BoxMesh = null
static var _feuille: ArrayMesh = null


static func lancer(parent: Node, place: Vector3, taille: float = 1.0) -> void:
	if _motte == null:
		_preparer()
	_gerbe(parent, place, _motte, roundi(26 * taille), 5.2 * sqrt(taille), 14.0, 0.45 * taille, 1.1)
	_gerbe(parent, place, _feuille, roundi(18 * taille), 3.6 * sqrt(taille), 3.2, 0.7 * taille, 2.0)


static func _preparer() -> void:
	_motte = BoxMesh.new()
	_motte.size = Vector3(0.09, 0.06, 0.075)
	var terre := StandardMaterial3D.new()
	terre.albedo_color = Color(0.09, 0.065, 0.045)
	terre.roughness = 1.0
	_motte.material = terre
	# Une feuille morte : un losange, plié sur sa nervure.
	var dessin := SurfaceTool.new()
	dessin.begin(Mesh.PRIMITIVE_TRIANGLES)
	for point: Vector3 in [Vector3(0, -0.06, 0), Vector3(-0.03, 0.0, 0.014), Vector3(0, 0.07, 0), Vector3(0, -0.06, 0), Vector3(0, 0.07, 0), Vector3(0.03, 0.0, 0.014)]:
		dessin.add_vertex(point)
	dessin.generate_normals()
	_feuille = dessin.commit()
	var feuille := StandardMaterial3D.new()
	feuille.albedo_color = Color(0.42, 0.2, 0.06)
	feuille.cull_mode = BaseMaterial3D.CULL_DISABLED
	feuille.roughness = 0.9
	_feuille.surface_set_material(0, feuille)


static func _gerbe(parent: Node, place: Vector3, dessin: Mesh, nombre: int, vitesse: float, poids: float, rayon: float, duree: float) -> void:
	var gerbe := CPUParticles3D.new()
	gerbe.one_shot = true
	gerbe.explosiveness = 0.92
	gerbe.amount = maxi(nombre, 1)
	gerbe.lifetime = duree
	gerbe.mesh = dessin
	gerbe.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	gerbe.emission_sphere_radius = rayon
	gerbe.direction = Vector3.UP
	gerbe.spread = 48.0
	gerbe.initial_velocity_min = vitesse * 0.35
	gerbe.initial_velocity_max = vitesse
	gerbe.gravity = Vector3(0.0, -poids, 0.0)
	gerbe.angular_velocity_min = -420.0
	gerbe.angular_velocity_max = 420.0
	gerbe.particle_flag_rotate_y = true
	gerbe.scale_amount_min = 0.5
	gerbe.scale_amount_max = 1.6
	parent.add_child(gerbe)
	gerbe.global_position = place
	gerbe.emitting = true
	gerbe.finished.connect(gerbe.queue_free)

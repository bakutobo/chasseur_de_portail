extends Creature
class_name Piocheur
## Piocheur : un mineur maudit, lent, avec une pioche bien trop grosse.
##
## Il lève sa pioche très haut (0,9 s : on a le temps de le voir venir), puis
## l'abat droit devant lui. Ça fait très mal, mais le coup est étroit et il ne
## tourne plus une fois la pioche en l'air : un pas de côté suffit.
##
## S'IL RATE, le bec de sa pioche reste planté dans le sol pendant 1,5 s. Il
## tire dessus, par à-coups, sans pouvoir bouger : c'est le moment de le
## punir, chaque coup lui fait moitié plus mal. On le voit à la poussière, au
## sol fendu et à ses secousses.
## Un coup arrêté par le bouclier ou par la parade n'est pas raté : la pioche
## n'a pas touché le sol.
##
## Ses chiffres sont dans `piocheur.tscn` (panneau Inspecteur).

## Combien de temps la pioche reste plantée.
const DUREE_PLANTEE: float = 1.5
## Planté, il prend ce multiple des dégâts.
const DEGATS_SUBIS_PLANTE: float = 1.5
## La demi-largeur du coup, et ce qu'il touche au-delà du bec.
const DEMI_LARGEUR_DU_COUP: float = 0.4
const MARGE_DEVANT_LE_BEC: float = 0.35
## Le geste tombe un peu de travers : son corps se met de biais pendant qu'il
## prévient, pour que le bec arrive droit devant lui.
const BIAIS_DU_CORPS: float = -0.74
## Il suit sa cible des yeux pendant cette part de l'avertissement, pas après.
const PART_OU_IL_VISE: float = 0.45
const VITESSE_DE_VISEE: float = 4.0
## Planté, il tire sur le manche : tant de fois par seconde, le geste revient
## en arrière de tant de secondes (la pioche ne sort pas).
const SECOUSSES_PAR_SECONDE: float = 2.6
const AMPLITUDE_D_UNE_SECOUSSE: float = 0.012
## Le bec de la pioche dans le repère du squelette, bras en croix.
## À remesurer si on change le modèle : la touche et la fissure en dépendent.
const OS_DE_LA_MAIN: String = "DEF-hand.R"
const BEC_BRAS_EN_CROIX: Vector3 = Vector3(-0.777, 1.691, 0.75)
const SECOUSSE_DE_LA_CAMERA: float = 0.22
const RAYON_DE_LA_FENTE: float = 0.75
const COULEUR_POUSSIERE: Color = Color(0.42, 0.36, 0.3, 0.5)

## Vrai tant que sa pioche est plantée dans le sol.
var est_plantee: bool = false

var _temps_plantee: float = 0.0
var _recul_normal: float = 1.0
var _equilibre_possible: bool = true
var _secousses_faites: int = 0
var _angle_du_modele: float = 0.0
var _biais_voulu: float = 0.0
var _os_de_la_main: int = -1
var _bec_dans_la_main: Vector3 = Vector3.ZERO
var _fente: MeshInstance3D = null

static var _maillage_de_la_fente: ArrayMesh = null


func _ready() -> void:
	super()
	_recul_normal = facteur_recul
	_angle_du_modele = $Modele/Glb.rotation.y
	_equilibre_possible = peut_etre_etourdi
	_os_de_la_main = _squelette.find_bone(OS_DE_LA_MAIN)
	_bec_dans_la_main = _squelette.get_bone_global_rest(_os_de_la_main).affine_inverse() * BEC_BRAS_EN_CROIX


## Où est le bec de sa pioche, dans le monde.
func bec_de_la_pioche() -> Vector3:
	return _squelette.global_transform * _squelette.get_bone_global_pose(_os_de_la_main) * _bec_dans_la_main


func recevoir_coup(coup: Coup) -> bool:
	if est_plantee and not coup.est_sans_reaction:
		coup.degats = ceili(coup.degats * DEGATS_SUBIS_PLANTE)
	return super(coup)


func _changer_etat(nouvel_etat: Etat) -> void:
	_liberer_la_pioche()
	var biais: float = BIAIS_DU_CORPS if nouvel_etat in [Etat.PREPARATION, Etat.ATTAQUE] else 0.0
	if not is_equal_approx(_biais_voulu, biais):
		_biais_voulu = biais
		create_tween().tween_property($Modele/Glb, "rotation:y", _angle_du_modele + biais, 0.35)
	super(nouvel_etat)


func _agir_en_preparation(delta: float) -> void:
	if is_instance_valid(cible) and _temps_etat < duree_avertissement * PART_OU_IL_VISE:
		_tourner_vers(_a_plat(cible.global_position - global_position), VITESSE_DE_VISEE * delta)
	super(delta)


func _agir_en_attaque(delta: float) -> void:
	if not est_plantee:
		super(delta)
		return
	_temps_plantee += delta
	# Il tire, la pioche résiste : le geste recule un peu et retombe.
	var tour: float = _temps_plantee * SECOUSSES_PAR_SECONDE
	_animation.seek(moment_de_la_touche - AMPLITUDE_D_UNE_SECOUSSE * maxf(0.0, sin(tour * TAU)), true)
	if floori(tour) > _secousses_faites:
		_secousses_faites = floori(tour)
		_soulever_la_poussiere(bec_de_la_pioche(), 5, 0.6)
	if _temps_plantee >= DUREE_PLANTEE:
		# Elle sort d'un coup : il finit son geste et se redresse.
		_liberer_la_pioche()
		_soulever_la_poussiere(bec_de_la_pioche(), 10, 1.0)
		_temps_etat = moment_de_la_touche


## Un couloir étroit, de ses pieds jusqu'au bec de la pioche.
func _frapper() -> void:
	var longueur: float = (bec_de_la_pioche() - global_position).dot(direction_regard()) + MARGE_DEVANT_LE_BEC
	var touches: Array[Node3D] = ZonesTouche.ligne(get_world_3d(), global_position, direction_regard(),
			longueur, DEMI_LARGEUR_DU_COUP, ZonesTouche.MASQUE_HEROS)
	# Un héros en pleine esquive n'est pas touché : la pioche passe à côté.
	var a_touche: bool = false
	for touche: Node3D in touches:
		if touche.get("est_intouchable") != true:
			a_touche = true
	_blesser(touches)
	# Une parade l'a peut-être sonné : son coup n'est pas allé au sol.
	if a_touche or est_etourdi or est_mort:
		return
	_planter_la_pioche()


# Planté, un coup ne le fait pas sursauter : il ne peut pas lâcher.
func _etre_interrompue() -> void:
	if not est_plantee:
		super()


func _planter_la_pioche() -> void:
	est_plantee = true
	_temps_plantee = 0.0
	_secousses_faites = 0
	# Rien ne le déplace : il est tenu par sa pioche.
	facteur_recul = 0.0
	peut_etre_etourdi = false
	# Le geste s'arrête net, pioche au sol (sans rester mêlé au geste d'avant).
	_animation.stop(true)
	_animation.play(&"attaque", 0.0)
	_animation.seek(moment_de_la_touche, true)
	_animation.speed_scale = 0.0
	var bec: Vector3 = _sol_sous(bec_de_la_pioche())
	Sons.jouer("impact_lourd", bec)
	if cible != null and is_instance_valid(cible) and cible.global_position.distance_to(bec) < 9.0:
		Rythme.secouer(SECOUSSE_DE_LA_CAMERA)
	_soulever_la_poussiere(bec, 22, 1.4)
	_fendre_le_sol(bec)


func _liberer_la_pioche() -> void:
	if not est_plantee:
		return
	est_plantee = false
	facteur_recul = _recul_normal
	peut_etre_etourdi = _equilibre_possible
	_animation.speed_scale = 1.0
	if _fente != null:
		var fente: MeshInstance3D = _fente
		_fente = null
		var effacer: Tween = fente.create_tween()
		effacer.tween_interval(1.2)
		effacer.tween_property(fente, "transparency", 1.0, 0.8)
		effacer.tween_callback(fente.queue_free)


func _pointe_de_l_arme() -> Vector3:
	return bec_de_la_pioche() if _os_de_la_main >= 0 else super()


# --- Ce qui se voit -----------------------------------------------------------

func _sol_sous(point: Vector3) -> Vector3:
	var rayon_vers_le_bas := PhysicsRayQueryParameters3D.create(
			Vector3(point.x, global_position.y + 1.2, point.z), Vector3(point.x, global_position.y - 1.0, point.z), 1)
	var reponse: Dictionary = get_world_3d().direct_space_state.intersect_ray(rayon_vers_le_bas)
	return reponse["position"] if not reponse.is_empty() else Vector3(point.x, global_position.y, point.z)


func _soulever_la_poussiere(point: Vector3, nombre: int, force: float) -> void:
	var poussiere := CPUParticles3D.new()
	poussiere.one_shot = true
	poussiere.explosiveness = 0.95
	poussiere.amount = nombre
	poussiere.lifetime = 0.9
	poussiere.direction = Vector3.UP
	poussiere.spread = 65.0
	poussiere.initial_velocity_min = 0.8 * force
	poussiere.initial_velocity_max = 2.6 * force
	poussiere.gravity = Vector3(0.0, -3.0, 0.0)
	poussiere.damping_min = 1.0
	poussiere.damping_max = 2.0
	poussiere.scale_amount_min = 0.35
	poussiere.scale_amount_max = 0.9 * maxf(0.7, force)
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.5
	var matiere := StandardMaterial3D.new()
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	matiere.vertex_color_use_as_albedo = true
	matiere.albedo_texture = Flamme._texture_de_tache()
	quad.material = matiere
	poussiere.mesh = quad
	var fondu := Gradient.new()
	fondu.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fondu.colors = PackedColorArray([Color(COULEUR_POUSSIERE, 0.0), COULEUR_POUSSIERE, Color(COULEUR_POUSSIERE, 0.0)])
	poussiere.color_ramp = fondu
	get_parent().add_child(poussiere)
	poussiere.global_position = point + Vector3.UP * 0.05
	poussiere.emitting = true
	poussiere.finished.connect(poussiere.queue_free)


# Le sol fendu en étoile autour du bec : il reste là un moment.
func _fendre_le_sol(point: Vector3) -> void:
	_fente = MeshInstance3D.new()
	_fente.mesh = _maillage_fendu()
	_fente.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(_fente)
	_fente.global_position = point + Vector3.UP * 0.05
	_fente.rotation.y = randf() * TAU


static func _maillage_fendu() -> ArrayMesh:
	if _maillage_de_la_fente != null:
		return _maillage_de_la_fente
	var hasard := RandomNumberGenerator.new()
	hasard.seed = 7
	var outil := SurfaceTool.new()
	outil.begin(Mesh.PRIMITIVE_TRIANGLES)
	outil.set_normal(Vector3.UP)
	for i: int in 9:
		# Chaque fente part du bec, zigzague et s'amincit.
		var angle: float = TAU * i / 9.0 + hasard.randf_range(-0.25, 0.25)
		var longueur: float = RAYON_DE_LA_FENTE * hasard.randf_range(0.5, 1.0)
		var point: Vector3 = Vector3.ZERO
		var largeur: float = 0.02
		for k: int in 4:
			var suivant: Vector3 = point + Vector3(cos(angle), 0.0, sin(angle)) * longueur / 4.0
			angle += hasard.randf_range(-0.5, 0.5)
			var cote: Vector3 = (suivant - point).cross(Vector3.UP).normalized()
			var plus_fine: float = 0.02 * (1.0 - (k + 1) / 4.0)
			for sommet: Vector3 in [point - cote * largeur, suivant + cote * plus_fine, point + cote * largeur,
					point - cote * largeur, suivant - cote * plus_fine, suivant + cote * plus_fine]:
				outil.add_vertex(sommet)
			point = suivant
			largeur = plus_fine
	_maillage_de_la_fente = outil.commit()
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.012, 0.01, 0.01)
	matiere.roughness = 1.0
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	_maillage_de_la_fente.surface_set_material(0, matiere)
	return _maillage_de_la_fente

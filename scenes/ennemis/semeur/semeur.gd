extends Creature
class_name Semeur
## Semeur : il reste loin et lance des graines. Là où elles tombent, des ronces
## jaillissent (`RonceSemee`) et ferment le passage quelques secondes.
##
## Il ne frappe jamais au corps à corps, mais il coupe la retraite pendant que les
## autres avancent. La réponse du joueur : aller le chercher en premier. À sa mort,
## toutes ses ronces sèchent d'un coup.
##
## Ses graines, trois à chaque fois : une sous les pieds du héros, une là où il
## va, une au hasard tout près. Rester immobile ou courir tout droit, c'est se
## faire prendre ; il faut changer de direction.

## Il veut rester à cette distance de sa cible.
const DISTANCE_MIN: float = 6.5
const DISTANCE_MAX: float = 10.0
## Il guette : rien ne bouge avant que le héros soit aussi près, à peu près à sa
## hauteur. Et il renonce s'il le perd de loin.
const DISTANCE_DE_VEILLE: float = 15.0
const HAUTEUR_DE_VEILLE: float = 4.5
const DISTANCE_D_ABANDON: float = 28.0
const DUREE_ACCULE: float = 1.5
const PAUSE_EN_PLUS: float = 1.4
## Le vol d'une graine, puis l'attente avant que les ronces jaillissent.
const DUREE_DU_VOL: float = 0.6
const HAUTEUR_DU_VOL: float = 2.6
const ANNONCE: float = 0.95
const DUREE_DES_RONCES: float = 6.0
## Il vise là où le héros sera dans tant de secondes.
const ANTICIPATION: float = 0.9
const ECART_AU_HASARD: float = 2.8
const ECART_ENTRE_GRAINES: float = 1.9
const MASQUE_MONDE: int = 1
const OS_DE_LA_MAIN: String = "DEF-hand.R"

## Vrai quand il a vu le héros.
var est_eveille: bool = false

var _seve: ShaderMaterial = null
var _temps_accule: float = 0.0
var _mes_ronces: Array[RonceSemee] = []

static var _dessin_de_graine: SphereMesh = null


func _ready() -> void:
	super()
	_seve = MatieresRonciere.habiller_une_bete(_modele)


func _process(delta: float) -> void:
	super(delta)
	# Sa tête s'illumine pendant qu'il prend ses graines.
	if not est_mort:
		var part: float = clampf(_temps_etat / maxf(0.05, duree_avertissement), 0.0, 1.0) if etat == Etat.PREPARATION else 0.0
		_seve.set_shader_parameter(&"vie", 0.8 + 1.2 * part)


func _agir_en_poursuite(delta: float) -> void:
	var heros: Node3D = get_tree().get_first_node_in_group(&"heros") as Node3D
	if heros == null:
		return
	var ecart: Vector3 = heros.global_position - global_position
	if est_eveille:
		est_eveille = ecart.length() < DISTANCE_D_ABANDON
	else:
		est_eveille = ecart.length() < DISTANCE_DE_VEILLE and absf(ecart.y) < HAUTEUR_DE_VEILLE
	if not est_eveille:
		_jouer(&"repos")
		return
	super(delta)


func _quand_blesse(coup: Coup) -> void:
	est_eveille = true
	super(coup)


func _sorte_d_attaque() -> JetonsDAttaque.Sorte:
	return JetonsDAttaque.Sorte.DISTANCE


func _changer_etat(nouvel_etat: Etat) -> void:
	if etat == Etat.ATTAQUE and nouvel_etat == Etat.POURSUITE:
		_pause_attaque += PAUSE_EN_PLUS
	super(nouvel_etat)


# Comme le Mage : trop près il recule, trop loin il avance.
func _vitesse_de_poursuite(vers_cible: Vector3, distance: float) -> Vector3:
	_temps_accule -= get_physics_process_delta_time()
	if distance < DISTANCE_MIN:
		if is_on_wall() and _temps_accule <= 0.0 and velocity.length() < vitesse * 0.5:
			_temps_accule = DUREE_ACCULE
		if _temps_accule > 0.0 or _est_au_bord(-vers_cible.normalized()):
			return Vector3.ZERO
		return -vers_cible.normalized() * vitesse
	if distance > DISTANCE_MAX:
		return _direction_vers(cible.global_position) * vitesse
	return Vector3.ZERO


# Il ne recule pas dans le vide : on se bat souvent sur une corniche.
func _est_au_bord(sens: Vector3) -> bool:
	return _sol_sous(global_position + sens * 1.2, 1.6) == Vector3.INF


func _frapper() -> void:
	if not is_instance_valid(cible):
		return
	Sons.jouer("semeur_lance", global_position)
	var allure: Vector3 = _a_plat(cible.get("velocity") if cible is CharacterBody3D else Vector3.ZERO)
	var points: Array[Vector3] = [cible.global_position]
	points.append(cible.global_position + allure * ANTICIPATION + _au_hasard(0.6))
	points.append(cible.global_position + _au_hasard(ECART_AU_HASARD))
	var gardes: Array[Vector3] = []
	for point: Vector3 in points:
		var sol: Vector3 = _sol_sous(point + Vector3.UP * 0.6, 5.0)
		if sol == Vector3.INF or gardes.any(func(g: Vector3) -> bool: return g.distance_to(sol) < ECART_ENTRE_GRAINES):
			continue
		gardes.append(sol)
	for i: int in gardes.size():
		_lancer_une_graine(gardes[i], DUREE_DU_VOL + 0.08 * i)


func _au_hasard(rayon_max: float) -> Vector3:
	return Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)) * rayon_max


# Le sol sous ce point, ou INF s'il n'y a que du vide.
func _sol_sous(point: Vector3, profondeur: float) -> Vector3:
	var rayon_vers_le_bas := PhysicsRayQueryParameters3D.create(point, point + Vector3.DOWN * profondeur, MASQUE_MONDE)
	var sol: Dictionary = get_world_3d().direct_space_state.intersect_ray(rayon_vers_le_bas)
	return Vector3.INF if sol.is_empty() else sol["position"]


func _lancer_une_graine(arrivee: Vector3, duree: float) -> void:
	var zone: Node = get_parent()
	var graine := MeshInstance3D.new()
	graine.mesh = _graine()
	graine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone.add_child(graine)
	var depart: Vector3 = _squelette.global_transform * _squelette.get_bone_global_pose(_squelette.find_bone(OS_DE_LA_MAIN)).origin
	graine.global_position = depart
	# Le vol appartient à la graine : elle arrive même si le Semeur vient de mourir.
	var vol: Tween = graine.create_tween()
	vol.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	vol.tween_method(func(t: float) -> void:
			graine.global_position = depart.lerp(arrivee, t) + Vector3.UP * HAUTEUR_DU_VOL * 4.0 * t * (1.0 - t), 0.0, 1.0, duree)
	vol.tween_callback(_planter.bind(zone, arrivee))
	vol.tween_callback(graine.queue_free)


func _planter(zone: Node, place: Vector3) -> void:
	if est_mort:
		return
	_mes_ronces = _mes_ronces.filter(func(r: Variant) -> bool: return is_instance_valid(r))
	_mes_ronces.append(RonceSemee.semer(zone, place, degats, self, nom_du_coup(&"ronces"), ANNONCE, DUREE_DES_RONCES))


func _quand_mort(coup: Coup) -> void:
	for ronce: Variant in _mes_ronces:
		if is_instance_valid(ronce):
			(ronce as RonceSemee).faner()
	var eteindre: Tween = create_tween()
	eteindre.tween_method(func(v: float) -> void: _seve.set_shader_parameter(&"vie", v), 1.0, 0.0, 0.8)
	super(coup)


static func _graine() -> SphereMesh:
	if _dessin_de_graine == null:
		_dessin_de_graine = SphereMesh.new()
		_dessin_de_graine.radius = 0.09
		_dessin_de_graine.height = 0.24
		_dessin_de_graine.radial_segments = 10
		_dessin_de_graine.rings = 6
		var lueur := StandardMaterial3D.new()
		lueur.albedo_color = Color(0.5, 0.2, 0.04)
		lueur.emission_enabled = true
		lueur.emission = Color(1.0, 0.5, 0.12)
		lueur.emission_energy_multiplier = 3.0
		_dessin_de_graine.material = lueur
	return _dessin_de_graine

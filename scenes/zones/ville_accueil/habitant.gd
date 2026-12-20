extends Node3D
class_name Habitant
## Habitant : un villageois qui vit sa vie dans la ville.
##
## Son corps est un modèle de `assets/modeles/villageois/` (fabriqué par
## `scripts_blender/villageois.py`). Il garde le squelette des packs
## Quaternius : on lui donne donc les gestes du pack 1 (marche, attente,
## bavardage, coup d'épée...), comme au héros.
##
## Trois façons de vivre (`facon_de_vivre`) :
##   PROMENADE  il suit un chemin (un `Path3D`), en aller-retour, et s'arrête
##              de temps en temps à un point du chemin pour souffler ou bavarder ;
##   SUR_PLACE  il reste à sa place (marchand derrière son étal) et joue
##              `geste_sur_place`, avec de temps en temps un autre geste ;
##   FORGE      il frappe l'enclume (`enclume`) : étincelles et bruit de marteau.
##
## Il n'a pas de corps solide : le héros passe à travers sans être gêné, et
## les coups ne le touchent pas. Pour rester poli, il s'arrête quand le héros
## est juste devant lui, et se tourne vers lui s'il s'approche.

enum FaconDeVivre { PROMENADE, SUR_PLACE, FORGE }

const PACK_1: PackedScene = preload("res://assets/animations/quaternius/ual1_standard.glb")
## Les gestes du pack 1 (Godot enlève « _Loop » à l'import).
const GESTE_MARCHE: StringName = &"Walk"
const GESTE_ATTENTE: StringName = &"Idle"
const GESTE_BAVARDAGE: StringName = &"Idle_Talking"
const GESTE_FRAPPE: StringName = &"Sword_Attack"
const GESTES_EN_BOUCLE: Array[StringName] = [&"Walk", &"Idle", &"Idle_Talking", &"Walk_Formal"]
## La vitesse (m/s) à laquelle le geste de marche ne glisse pas.
const VITESSE_DU_GESTE_MARCHE: float = 1.3
const FONDU: float = 0.35
const VITESSE_DE_ROTATION: float = 4.0
## Les arrêts en chemin.
const CHANCE_DE_S_ARRETER: float = 0.45
const ARRET_MIN: float = 2.5
const ARRET_MAX: float = 7.0
## La politesse : s'arrêter si le héros est devant, se tourner vers lui.
const DISTANCE_POLIE: float = 1.6
const DISTANCE_DE_CURIOSITE: float = 3.5
## La forge : la frappe arrive à cette fraction du geste ; entre deux coups,
## une courte pause, et de temps en temps une plus longue.
const MOMENT_DE_LA_FRAPPE: float = 0.42
const VITESSE_DU_GESTE_FRAPPE: float = 0.85
const PAUSE_ENTRE_COUPS: Vector2 = Vector2(0.25, 0.7)
const COUPS_AVANT_REPOS: Vector2i = Vector2i(4, 8)
const DUREE_DU_REPOS: Vector2 = Vector2(2.5, 5.0)
const VOLUME_MARTEAU: float = -5.0
const COULEUR_ETINCELLE: Color = Color(1.0, 0.55, 0.15)

@export var modele: PackedScene
@export var facon_de_vivre: FaconDeVivre = FaconDeVivre.PROMENADE
## Le chemin à suivre (PROMENADE).
@export var chemin: Path3D
## Où il commence sur son chemin (0 = au début, 1 = à la fin).
@export_range(0.0, 1.0) var depart: float = 0.0
@export var vitesse: float = 1.2
@export var geste_sur_place: StringName = &"Idle"
## L'endroit de l'enclume (FORGE), pour les étincelles et le bruit.
@export var enclume: Node3D
## Pour varier les silhouettes : 1 = taille du modèle.
@export var taille: float = 1.0

## Les gestes du pack, partagés par tous les habitants (chargés une seule fois).
static var _gestes: AnimationLibrary = null

var _joueur: AnimationPlayer
var _distance: float = 0.0
var _sens: float = 1.0
var _longueur: float = 0.0
var _arrets: Array[float] = []
var _attente: float = 0.0
var _geste_en_cours: StringName = &""
var _coups_restants: int = 0
var _etincelles: GPUParticles3D
var _heros: Node3D
var _regard_force: Variant = null
var _angle_de_repos: float = 0.0


func _ready() -> void:
	scale = Vector3.ONE * taille
	_angle_de_repos = rotation.y
	var corps: Node3D = modele.instantiate() as Node3D
	corps.name = "Corps"
	# Les modèles regardent +Z : on les tourne pour qu'ils regardent -Z, comme tout le jeu.
	corps.rotation.y = PI
	add_child(corps)
	_preparer_les_gestes(corps)
	if facon_de_vivre == FaconDeVivre.PROMENADE and chemin != null:
		_preparer_le_chemin()
	elif facon_de_vivre == FaconDeVivre.FORGE:
		_preparer_la_forge(corps)
		_coups_restants = randi_range(COUPS_AVANT_REPOS.x, COUPS_AVANT_REPOS.y)
	_jouer(geste_sur_place if facon_de_vivre == FaconDeVivre.SUR_PLACE else GESTE_ATTENTE)
	_joueur.seek(randf() * 2.0, true)


func _process(delta: float) -> void:
	if _heros == null:
		_heros = get_tree().get_first_node_in_group(&"heros") as Node3D
	if _regard_force != null:
		_tourner_vers(_regard_force as Vector3, delta)
		_jouer(GESTE_ATTENTE)
		return
	match facon_de_vivre:
		FaconDeVivre.PROMENADE:
			_se_promener(delta)
		FaconDeVivre.SUR_PLACE:
			_rester_sur_place(delta)
		FaconDeVivre.FORGE:
			_forger(delta)


## Arrête tout et regarde vers `point` (le portail qui surgit, par exemple).
func regarder(point: Vector3) -> void:
	_regard_force = point


# --- Les trois façons de vivre ------------------------------------------------

func _se_promener(delta: float) -> void:
	if chemin == null or _longueur <= 0.0:
		_rester_sur_place(delta)
		return
	if _attente > 0.0:
		_attente -= delta
		_jouer(GESTE_BAVARDAGE if _attente > 1.5 and get_instance_id() % 2 == 0 else GESTE_ATTENTE)
		_regarder_le_heros_s_il_est_pres(delta)
		return
	if _heros_juste_devant():
		_jouer(GESTE_ATTENTE)
		_regarder_le_heros_s_il_est_pres(delta)
		return
	var avant: float = _distance
	_distance += vitesse * _sens * delta
	if _distance >= _longueur or _distance <= 0.0:
		_distance = clampf(_distance, 0.0, _longueur)
		_sens = -_sens
		_attente = randf_range(ARRET_MIN, ARRET_MAX)
	else:
		for arret: float in _arrets:
			if (avant - arret) * (_distance - arret) <= 0.0 and randf() < CHANCE_DE_S_ARRETER:
				_attente = randf_range(ARRET_MIN, ARRET_MAX)
	var ici: Vector3 = _point_du_chemin(_distance)
	var plus_loin: Vector3 = _point_du_chemin(clampf(_distance + _sens * 0.6, 0.0, _longueur))
	global_position = ici
	_tourner_vers(plus_loin, delta)
	_jouer(GESTE_MARCHE)
	_joueur.speed_scale = vitesse / VITESSE_DU_GESTE_MARCHE


func _rester_sur_place(delta: float) -> void:
	_joueur.speed_scale = 1.0
	if _heros != null and global_position.distance_to(_heros.global_position) < DISTANCE_DE_CURIOSITE:
		_tourner_vers(_heros.global_position, delta)
	else:
		rotation.y = lerp_angle(rotation.y, _angle_de_repos, minf(1.0, VITESSE_DE_ROTATION * 0.3 * delta))


func _forger(delta: float) -> void:
	if _attente > 0.0:
		_attente -= delta
		if _attente <= 0.0:
			_frapper()
		return
	if _geste_en_cours == GESTE_FRAPPE and not _joueur.is_playing():
		_jouer(GESTE_ATTENTE)
		_coups_restants -= 1
		if _coups_restants <= 0:
			_coups_restants = randi_range(COUPS_AVANT_REPOS.x, COUPS_AVANT_REPOS.y)
			_attente = randf_range(DUREE_DU_REPOS.x, DUREE_DU_REPOS.y)
		else:
			_attente = randf_range(PAUSE_ENTRE_COUPS.x, PAUSE_ENTRE_COUPS.y)
	elif _geste_en_cours != GESTE_FRAPPE:
		_attente = PAUSE_ENTRE_COUPS.y


func _frapper() -> void:
	_geste_en_cours = GESTE_FRAPPE
	_joueur.play(GESTE_FRAPPE, 0.15, VITESSE_DU_GESTE_FRAPPE)
	var duree: float = _joueur.get_animation(GESTE_FRAPPE).length / VITESSE_DU_GESTE_FRAPPE
	get_tree().create_timer(duree * MOMENT_DE_LA_FRAPPE).timeout.connect(_on_marteau_touche)


func _on_marteau_touche() -> void:
	if not is_inside_tree() or enclume == null:
		return
	_etincelles.global_position = enclume.global_position
	_etincelles.restart()
	Sons.jouer("marteau_enclume", enclume.global_position, VOLUME_MARTEAU)


# --- Préparation ----------------------------------------------------------------

func _preparer_les_gestes(corps: Node3D) -> void:
	if _gestes == null:
		var pack: Node = PACK_1.instantiate()
		var joueur_du_pack: AnimationPlayer = pack.find_children("*", "AnimationPlayer", true, false)[0]
		_gestes = joueur_du_pack.get_animation_library(&"").duplicate(true) as AnimationLibrary
		pack.free()
		for nom: StringName in GESTES_EN_BOUCLE:
			if _gestes.has_animation(nom):
				_gestes.get_animation(nom).loop_mode = Animation.LOOP_LINEAR
	var squelette: Skeleton3D = corps.find_children("*", "Skeleton3D", true, false)[0]
	# Les gestes déplacent un os « Root » sous le bassin : on l'ajoute, et on
	# demande à Godot de ne pas le bouger (comme pour le héros).
	if squelette.find_bone(&"Root") < 0:
		var racine: int = squelette.add_bone(&"Root")
		squelette.set_bone_parent(squelette.find_bone(&"Hips"), racine)
	_joueur = AnimationPlayer.new()
	_joueur.name = "Gestes"
	corps.add_child(_joueur)
	_joueur.add_animation_library(&"", _gestes)
	_joueur.root_motion_track = ^"%GeneralSkeleton:Root"


func _preparer_le_chemin() -> void:
	var courbe: Curve3D = chemin.curve
	_longueur = courbe.get_baked_length()
	_distance = depart * _longueur
	for i: int in range(1, courbe.point_count - 1):
		_arrets.append(courbe.get_closest_offset(courbe.get_point_position(i)))
	global_position = _point_du_chemin(_distance)
	look_at(_point_du_chemin(minf(_distance + 0.5, _longueur)), Vector3.UP)


# Le marteau dans la main droite, et les étincelles de l'enclume.
func _preparer_la_forge(corps: Node3D) -> void:
	var squelette: Skeleton3D = corps.find_children("*", "Skeleton3D", true, false)[0]
	var main := BoneAttachment3D.new()
	main.bone_name = &"RightHand"
	squelette.add_child(main)
	var manche := MeshInstance3D.new()
	var forme_manche := CylinderMesh.new()
	forme_manche.top_radius = 0.016
	forme_manche.bottom_radius = 0.018
	forme_manche.height = 0.36
	manche.mesh = forme_manche
	manche.position = Vector3(0.0, 0.12, 0.02)
	var bois := StandardMaterial3D.new()
	bois.albedo_color = Color(0.36, 0.25, 0.15)
	bois.roughness = 0.85
	manche.material_override = bois
	main.add_child(manche)
	var tete := MeshInstance3D.new()
	var forme_tete := BoxMesh.new()
	forme_tete.size = Vector3(0.05, 0.05, 0.14)
	tete.mesh = forme_tete
	tete.position = Vector3(0.0, 0.29, 0.02)
	var fer := StandardMaterial3D.new()
	fer.albedo_color = Color(0.22, 0.22, 0.23)
	fer.metallic = 1.0
	fer.roughness = 0.45
	tete.material_override = fer
	main.add_child(tete)
	_etincelles = _faire_les_etincelles()
	add_child(_etincelles)


func _faire_les_etincelles() -> GPUParticles3D:
	var processus := ParticleProcessMaterial.new()
	processus.direction = Vector3.UP
	processus.spread = 70.0
	processus.initial_velocity_min = 2.0
	processus.initial_velocity_max = 4.5
	processus.gravity = Vector3(0.0, -9.8, 0.0)
	processus.damping_min = 0.5
	processus.damping_max = 1.5
	processus.particle_flag_align_y = true
	processus.scale_min = 0.6
	processus.scale_max = 1.2
	var etincelle := CapsuleMesh.new()
	etincelle.radius = 0.006
	etincelle.height = 0.07
	etincelle.radial_segments = 4
	etincelle.rings = 1
	var lumiere := StandardMaterial3D.new()
	lumiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lumiere.albedo_color = COULEUR_ETINCELLE
	lumiere.emission_enabled = true
	lumiere.emission = COULEUR_ETINCELLE
	lumiere.emission_energy_multiplier = 6.0
	etincelle.material = lumiere
	var etincelles := GPUParticles3D.new()
	etincelles.name = "Etincelles"
	etincelles.top_level = true
	etincelles.one_shot = true
	etincelles.emitting = false
	etincelles.explosiveness = 0.95
	etincelles.amount = 28
	etincelles.lifetime = 0.6
	etincelles.process_material = processus
	etincelles.draw_pass_1 = etincelle
	etincelles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return etincelles


# --- Petits outils -------------------------------------------------------------

func _jouer(geste: StringName) -> void:
	if geste == _geste_en_cours:
		return
	_geste_en_cours = geste
	if not _joueur.has_animation(geste):
		geste = GESTE_ATTENTE
	_joueur.play(geste, FONDU)
	_joueur.speed_scale = 1.0


func _point_du_chemin(distance: float) -> Vector3:
	return chemin.global_transform * chemin.curve.sample_baked(distance, true)


# Tourne doucement le corps vers un point (sur le plan du sol).
func _tourner_vers(point: Vector3, delta: float) -> void:
	var direction: Vector3 = point - global_position
	direction.y = 0.0
	if direction.length() < 0.01:
		return
	var angle_voulu: float = atan2(-direction.x, -direction.z)
	rotation.y = lerp_angle(rotation.y, angle_voulu, minf(1.0, VITESSE_DE_ROTATION * delta))


func _heros_juste_devant() -> bool:
	if _heros == null:
		return false
	var vers_le_heros: Vector3 = _heros.global_position - global_position
	vers_le_heros.y = 0.0
	if vers_le_heros.length() > DISTANCE_POLIE:
		return false
	var devant: Vector3 = -global_transform.basis.z
	return vers_le_heros.normalized().dot(devant) > 0.3


func _regarder_le_heros_s_il_est_pres(delta: float) -> void:
	if _heros == null:
		return
	if global_position.distance_to(_heros.global_position) < DISTANCE_DE_CURIOSITE:
		_tourner_vers(_heros.global_position, delta)

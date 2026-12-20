extends Node3D
class_name Pigeons
## Pigeons : une petite troupe de pigeons sur la place.
##
## Ils marchent par petits bonds, picorent entre les dalles, roucoulent.
## Quand le héros s'approche à moins de `DISTANCE_DE_PEUR`, ils s'envolent
## tous d'un coup (bruit d'ailes), montent en tournant au-dessus des toits,
## puis reviennent se poser un peu plus tard, quand le héros est parti.
##
## Le modèle (`assets/modeles/animaux/pigeon.glb`) regarde +Z : `Corps`, `Corps/Tete`,
## et deux ailes articulées : le bras (`Corps/AileGauche`, qui tourne à
## l'épaule) et la main (`Corps/AileGauche/MainGauche`, qui tourne au
## poignet), de même à droite. Au repos, les ailes sont repliées par la
## rotation de départ du bras (gardée telle quelle) ; en vol, on les ouvre
## (`rotation = (0, 0, ±battement)`) et on passe de l'une à l'autre en douceur.
##
## Le battement est celui d'un vrai oiseau : l'aile s'abaisse grande ouverte
## (elle pousse l'air), puis remonte le poignet plié, la main ramenée en
## arrière et traînant un peu sous le bras (elle glisse dans l'air). Quand
## l'aile s'ouvre ou se replie, le poignet se plie au milieu du geste.

enum Etat { AU_SOL, ENVOL, EN_VOL, POSE }

const MODELE: PackedScene = preload("res://assets/modeles/animaux/pigeon.glb")
const NOMBRE: int = 9
const DISTANCE_DE_PEUR: float = 4.5
## Ils ne reviennent que si le héros est au moins à cette distance.
const DISTANCE_DE_RETOUR: float = 9.0
const DUREE_DE_VOL_MIN: float = 9.0
const HAUTEUR_DE_VOL: float = 14.0
const RAYON_DE_VOL: float = 13.0
const VITESSE_DE_VOL: float = 7.0
const BATTEMENTS_PAR_SECONDE: float = 7.0
## L'épaule monte et descend de ce nombre de radians, autour d'un milieu un
## peu relevé (l'aile monte plus haut qu'elle ne descend).
const AMPLEUR_BATTEMENT: float = 0.95
const MILIEU_DU_BATTEMENT: float = 0.2
## Le poignet : la main se replie vers l'arrière (radians) quand l'aile
## remonte, et traîne derrière le bras (en haut quand l'aile descend, en
## bas quand elle remonte).
const REPLI_DE_LA_MAIN: float = 1.0
const RETARD_DE_LA_MAIN: float = 0.45
## La main un peu repliée quand l'aile est fermée, et beaucoup au milieu
## de l'ouverture.
const MAIN_FERMEE: float = 0.12
const MAIN_PENDANT_L_OUVERTURE: float = 1.1
## En planant (pour se poser), l'aile reste ouverte et bat à peine.
const AMPLEUR_EN_PLANANT: float = 0.12
const VITESSE_AU_SOL: float = 0.35
## Le dessus des pavés de la place (ils dépassent un peu du sol).
const HAUTEUR_DU_SOL: float = 0.055
const VOLUME_ENVOL: float = -2.0
const VOLUME_ROUCOULEMENT: float = -14.0

## Le cercle où ils se posent (autour de ce nœud).
@export var rayon_au_sol: float = 4.0

var _oiseaux: Array[Dictionary] = []
var _etat: Etat = Etat.AU_SOL
var _temps_en_vol: float = 0.0
var _heros: Node3D
var _temps: float = 0.0


func _ready() -> void:
	for i: int in NOMBRE:
		var modele: Node3D = MODELE.instantiate() as Node3D
		add_child(modele)
		var oiseau: Dictionary = {
			"noeud": modele,
			"corps": modele.find_child("Corps", true, false),
			"tete": modele.find_child("Tete", true, false),
			"ailes": [modele.find_child("AileGauche", true, false), modele.find_child("AileDroite", true, false)],
			"mains": [modele.find_child("MainGauche", true, false), modele.find_child("MainDroite", true, false)],
			"plane": false,
			"but": _point_au_sol(),
			"pause": randf_range(0.0, 3.0),
			"phase": randf() * TAU,
			"ouverture": 0.0,
		}
		oiseau["repli"] = [(oiseau["ailes"][0] as Node3D).quaternion, (oiseau["ailes"][1] as Node3D).quaternion]
		modele.position = oiseau["but"]
		modele.rotation.y = randf() * TAU
		modele.scale = Vector3.ONE * randf_range(0.92, 1.08)
		_oiseaux.append(oiseau)


func _process(delta: float) -> void:
	_temps += delta
	if _heros == null:
		_heros = get_tree().get_first_node_in_group(&"heros") as Node3D
	var distance_heros: float = INF
	if _heros != null:
		var ecart: Vector3 = _heros.global_position - global_position
		ecart.y = 0.0
		distance_heros = ecart.length()
	match _etat:
		Etat.AU_SOL:
			if distance_heros < DISTANCE_DE_PEUR + rayon_au_sol * 0.5:
				envoler()
		Etat.ENVOL, Etat.EN_VOL:
			_temps_en_vol += delta
			if _temps_en_vol > DUREE_DE_VOL_MIN and distance_heros > DISTANCE_DE_RETOUR + rayon_au_sol:
				_etat = Etat.POSE
				for oiseau: Dictionary in _oiseaux:
					oiseau["but"] = _point_au_sol()
	var tous_poses: bool = true
	for oiseau: Dictionary in _oiseaux:
		if not _animer(oiseau, delta):
			tous_poses = false
	if _etat == Etat.POSE and tous_poses:
		_etat = Etat.AU_SOL


## Toute la troupe s'envole (le héros approche, la tempête se lève...).
func envoler() -> void:
	if _etat == Etat.ENVOL or _etat == Etat.EN_VOL:
		return
	_etat = Etat.ENVOL
	_temps_en_vol = 0.0
	Sons.jouer("pigeons_envol", global_position + Vector3.UP, VOLUME_ENVOL)


## Ils partent pour de bon (ils ne reviendront pas se poser).
func partir() -> void:
	envoler()
	_temps_en_vol = -INF


# Fait bouger un pigeon ; vrai s'il est posé au sol.
func _animer(oiseau: Dictionary, delta: float) -> bool:
	var noeud: Node3D = oiseau["noeud"]
	var corps: Node3D = oiseau["corps"]
	var tete: Node3D = oiseau["tete"]
	var phase: float = oiseau["phase"]
	var au_sol: bool = false
	var ouverture_voulue: float = 0.0
	if _etat == Etat.AU_SOL or (_etat == Etat.POSE and noeud.position.y < HAUTEUR_DU_SOL + 0.05 and
			noeud.position.distance_to(oiseau["but"]) < 0.05):
		au_sol = true
		noeud.position.y = HAUTEUR_DU_SOL
		# Au sol : quelques pas, un coup de bec, un tour de tête.
		oiseau["pause"] = (oiseau["pause"] as float) - delta
		if oiseau["pause"] > 0.0:
			var bec: float = maxf(0.0, sin(_temps * 7.0 + phase))
			corps.rotation.x = lerp_angle(corps.rotation.x, 0.5 * bec * float(int(phase * 10.0) % 2), delta * 10.0)
			tete.rotation.y = sin(_temps * 1.3 + phase) * 0.5
		else:
			var but: Vector3 = oiseau["but"]
			var ecart: Vector3 = but - noeud.position
			ecart.y = 0.0
			if ecart.length() < 0.05:
				oiseau["but"] = noeud.position + Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * 0.8
				if (oiseau["but"] as Vector3).length() > rayon_au_sol:
					oiseau["but"] = _point_au_sol()
				oiseau["pause"] = randf_range(1.0, 4.0)
				if randf() < 0.15:
					Sons.jouer("pigeon_roucoule", global_position + noeud.position, VOLUME_ROUCOULEMENT)
			else:
				noeud.rotation.y = lerp_angle(noeud.rotation.y, atan2(ecart.x, ecart.z), delta * 8.0)
				noeud.position += ecart.normalized() * minf(VITESSE_AU_SOL * delta, ecart.length())
				# La tête qui avance et recule, comme les vrais pigeons.
				tete.position.z = sin(_temps * 14.0 + phase) * 0.012
				corps.rotation.x = lerp_angle(corps.rotation.x, 0.0, delta * 10.0)
	elif _etat == Etat.POSE:
		# Il redescend vers son point, ailes ouvertes, en planant.
		var but: Vector3 = oiseau["but"]
		var ecart: Vector3 = but - noeud.position
		var vitesse: float = clampf(ecart.length() * 1.2, 0.6, VITESSE_DE_VOL)
		noeud.position += ecart.normalized() * minf(vitesse * delta, ecart.length())
		var plat: Vector3 = Vector3(ecart.x, 0.0, ecart.z)
		if plat.length() > 0.05:
			noeud.rotation.y = lerp_angle(noeud.rotation.y, atan2(plat.x, plat.z), delta * 5.0)
		ouverture_voulue = 1.0 if ecart.length() > 0.1 else 0.0
		corps.rotation.x = lerp_angle(corps.rotation.x, -0.25, delta * 5.0)
	else:
		# En vol : il monte puis tourne en rond au-dessus de la place.
		var angle: float = _temps * VITESSE_DE_VOL / RAYON_DE_VOL + phase
		var rayon: float = RAYON_DE_VOL * (0.8 + 0.25 * sin(phase * 3.0))
		var hauteur: float = HAUTEUR_DE_VOL + 3.0 * sin(phase * 5.0) + sin(_temps * 0.7 + phase)
		var but: Vector3 = Vector3(cos(angle) * rayon, hauteur, sin(angle) * rayon)
		var ecart: Vector3 = but - noeud.position
		var vitesse: float = VITESSE_DE_VOL * (0.6 if _temps_en_vol < 1.0 else 1.0)
		noeud.position += ecart.normalized() * minf(vitesse * delta, ecart.length())
		if Vector2(ecart.x, ecart.z).length() > 0.05:
			noeud.rotation.y = lerp_angle(noeud.rotation.y, atan2(ecart.x, ecart.z), delta * 4.0)
		corps.rotation.x = lerp_angle(corps.rotation.x, -0.15, delta * 5.0)
		ouverture_voulue = 1.0
	# Les ailes : repliées au sol, ouvertes et battantes en vol.
	oiseau["ouverture"] = move_toward(oiseau["ouverture"], ouverture_voulue, delta * 3.5)
	_battre_des_ailes(oiseau)
	return au_sol


# Place le bras et la main de chaque aile (voir le commentaire en haut).
func _battre_des_ailes(oiseau: Dictionary) -> void:
	var ouverture: float = smoothstep(0.0, 1.0, oiseau["ouverture"])
	var phase: float = _temps * TAU * BATTEMENTS_PAR_SECONDE + (oiseau["phase"] as float)
	var ampleur: float = AMPLEUR_EN_PLANANT if oiseau["plane"] else AMPLEUR_BATTEMENT
	# sin monte et descend ; cos > 0 quand l'aile remonte.
	var battement: float = (MILIEU_DU_BATTEMENT + sin(phase) * ampleur) * ouverture
	var remonte: float = cos(phase) * ampleur / AMPLEUR_BATTEMENT
	var repli_main: float = REPLI_DE_LA_MAIN * maxf(remonte, 0.0) * ouverture
	repli_main += lerpf(MAIN_FERMEE, 0.0, ouverture) + MAIN_PENDANT_L_OUVERTURE * sin(PI * ouverture)
	var retard: float = -RETARD_DE_LA_MAIN * remonte * ouverture
	var ailes: Array = oiseau["ailes"]
	var mains: Array = oiseau["mains"]
	var repli: Array = oiseau["repli"]
	for k: int in 2:
		var signe: float = 1.0 if k == 0 else -1.0
		var ouverte: Quaternion = Quaternion.from_euler(Vector3(0.0, 0.0, signe * battement))
		(ailes[k] as Node3D).quaternion = (repli[k] as Quaternion).slerp(ouverte, ouverture)
		# La main tourne autour du haut de l'aile (vers l'arrière) et de
		# l'axe avant (elle traîne derrière le bras).
		(mains[k] as Node3D).rotation = Vector3(0.0, signe * repli_main, signe * retard)


func _point_au_sol() -> Vector3:
	var angle: float = randf() * TAU
	return Vector3(cos(angle), 0.0, sin(angle)) * sqrt(randf()) * rayon_au_sol + Vector3.UP * HAUTEUR_DU_SOL

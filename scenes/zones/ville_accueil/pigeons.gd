extends Node3D
class_name Pigeons
## Pigeons : une petite troupe de pigeons sur la place.
##
## Ils marchent par petits bonds, picorent entre les dalles, roucoulent.
## Quand le héros s'approche à moins de `DISTANCE_DE_PEUR`, ils s'envolent
## tous d'un coup (bruit d'ailes), montent en tournant au-dessus des toits,
## puis reviennent se poser un peu plus tard, quand le héros est parti.
##
## Ils ne traversent rien. Au sol, ils suivent la carte des habitants (voir
## `CheminDAnimal`). Pour s'envoler et se poser, ils passent par deux points :
##   - LA PORTE, juste au-dessus des lanternes, choisie pour que la ligne
##     jusqu'au sol soit libre ;
##   - LE HAUT, au-dessus de la place, plus haut que les toits.
## Ils ne s'éloignent de la place qu'une fois au-dessus des toits.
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
const HAUTEUR_DE_VOL: float = 15.0
const RAYON_DE_VOL: float = 13.0
## Le toit le plus haut autour de la place monte à 11,5 m : au-dessus de cette
## hauteur, la voie est libre.
const HAUTEUR_DES_TOITS: float = 12.5
## Autour du centre de la place, rien ne dépasse 3,3 m jusqu'à cette distance.
const RAYON_DEGAGE: float = 5.0
const HAUTEUR_DE_LA_PORTE: float = 4.2
## Le point de la porte est décalé de cette distance (mètres) : il monte en biais.
const DECALAGE_DE_LA_PORTE: Vector2 = Vector2(0.8, 2.2)
const ESSAIS_POUR_LA_PORTE: int = 10
## La place que prend un pigeon, ailes ouvertes (rayon en mètres).
const RAYON_D_UN_PIGEON: float = 0.35
## À cette distance d'un point de passage, il vise déjà le suivant.
const DISTANCE_DE_PASSAGE: float = 0.4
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
var _sont_places: bool = false               # Posés sur des endroits libres de la carte ?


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
			"chemin": CheminDAnimal.new(),
			"etapes": [] as Array[Vector3],      # En vol, les points par où passer.
			"porte": Vector3.ZERO,
			"pause": randf_range(0.0, 3.0),
			"phase": randf() * TAU,
			"ouverture": 0.0,
		}
		oiseau["repli"] = [(oiseau["ailes"][0] as Node3D).quaternion, (oiseau["ailes"][1] as Node3D).quaternion]
		modele.position = _point_au_sol()
		modele.rotation.y = randf() * TAU
		modele.scale = Vector3.ONE * randf_range(0.92, 1.08)
		_oiseaux.append(oiseau)


func _process(delta: float) -> void:
	_temps += delta
	if not _sont_places and CheminDAnimal.carte_prete():
		_sont_places = true
		for oiseau: Dictionary in _oiseaux:
			var noeud: Node3D = oiseau["noeud"]
			noeud.global_position = CheminDAnimal.point_libre(self, noeud.global_position)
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
					_preparer_l_atterrissage(oiseau)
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
	for oiseau: Dictionary in _oiseaux:
		_preparer_l_envol(oiseau)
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
	var etapes: Array[Vector3] = oiseau["etapes"]
	if _etat == Etat.AU_SOL or (_etat == Etat.POSE and etapes.is_empty()):
		au_sol = true
		noeud.position.y = HAUTEUR_DU_SOL
		# Au sol : quelques pas, un coup de bec, un tour de tête.
		oiseau["pause"] = (oiseau["pause"] as float) - delta
		if oiseau["pause"] > 0.0:
			var bec: float = maxf(0.0, sin(_temps * 7.0 + phase))
			corps.rotation.x = lerp_angle(corps.rotation.x, 0.5 * bec * float(int(phase * 10.0) % 2), delta * 10.0)
			tete.rotation.y = sin(_temps * 1.3 + phase) * 0.5
		else:
			var chemin: CheminDAnimal = oiseau["chemin"]
			var ecart: Vector3 = chemin.ecart(noeud.global_position)
			if ecart == Vector3.ZERO:
				var but: Vector3 = noeud.position + Vector3(randf_range(-1, 1), 0.0, randf_range(-1, 1)) * 0.8
				if but.length() > rayon_au_sol:
					but = _point_au_sol()
				if _sont_places:
					chemin.tracer(self, noeud.global_position, to_global(but))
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
		# Il redescend de point en point, ailes ouvertes, en planant.
		var ecart: Vector3 = etapes[0] - noeud.position
		var vitesse: float = VITESSE_DE_VOL if etapes.size() > 1 else clampf(ecart.length() * 1.2, 0.6, VITESSE_DE_VOL)
		noeud.position += ecart.normalized() * minf(vitesse * delta, ecart.length())
		var plat: Vector3 = Vector3(ecart.x, 0.0, ecart.z)
		if plat.length() > 0.05:
			noeud.rotation.y = lerp_angle(noeud.rotation.y, atan2(plat.x, plat.z), delta * 5.0)
		ouverture_voulue = 1.0 if ecart.length() > 0.1 or etapes.size() > 1 else 0.0
		corps.rotation.x = lerp_angle(corps.rotation.x, -0.25, delta * 5.0)
		if ecart.length() < (DISTANCE_DE_PASSAGE if etapes.size() > 1 else 0.05):
			etapes.remove_at(0)
	else:
		# En vol : il monte puis tourne en rond au-dessus de la place.
		var angle: float = _temps * VITESSE_DE_VOL / RAYON_DE_VOL + phase
		var rayon: float = RAYON_DE_VOL * (0.8 + 0.25 * sin(phase * 3.0))
		var hauteur: float = HAUTEUR_DE_VOL + 2.0 * sin(phase * 5.0) + 0.5 * sin(_temps * 0.7 + phase)
		var but: Vector3 = Vector3(cos(angle) * rayon, hauteur, sin(angle) * rayon)
		if not etapes.is_empty():
			but = etapes[0]
			if noeud.position.distance_to(but) < DISTANCE_DE_PASSAGE:
				etapes.remove_at(0)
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


# --- Les passages libres --------------------------------------------------------

# Il s'envole : par la porte, puis le haut. S'il est déjà en l'air (il allait
# se poser), il reprend le même passage dans l'autre sens.
func _preparer_l_envol(oiseau: Dictionary) -> void:
	var ici: Vector3 = (oiseau["noeud"] as Node3D).position
	var etapes: Array[Vector3] = []
	if ici.y < HAUTEUR_DE_LA_PORTE:
		if ici.y < HAUTEUR_DU_SOL + 0.05:
			oiseau["porte"] = _porte_au_dessus_de(ici)
		etapes.append(oiseau["porte"])
	if ici.y < HAUTEUR_DES_TOITS:
		etapes.append(_haut_vers(oiseau))
	oiseau["etapes"] = etapes


# Il se pose : le haut, la porte, puis son point au sol.
func _preparer_l_atterrissage(oiseau: Dictionary) -> void:
	var sol: Vector3 = _point_au_sol()
	if _sont_places:
		sol = to_local(CheminDAnimal.point_libre(self, to_global(sol)))
	oiseau["porte"] = _porte_au_dessus_de(sol)
	oiseau["chemin"] = CheminDAnimal.new()
	oiseau["etapes"] = [_haut_vers(oiseau), oiseau["porte"], sol] as Array[Vector3]


# Le point au-dessus des toits, du côté où il tourne en ce moment.
func _haut_vers(oiseau: Dictionary) -> Vector3:
	var angle: float = _temps * VITESSE_DE_VOL / RAYON_DE_VOL + (oiseau["phase"] as float)
	return Vector3(cos(angle), 0.0, sin(angle)) * RAYON_DEGAGE * 0.8 + Vector3.UP * (HAUTEUR_DES_TOITS + 0.3)


# Un point au-dessus des lanternes, avec une ligne libre jusqu'à `sol`.
func _porte_au_dessus_de(sol: Vector3) -> Vector3:
	var boule: SphereShape3D = SphereShape3D.new()
	boule.radius = RAYON_D_UN_PIGEON
	var question: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	question.shape = boule
	question.collision_mask = 1
	# Juste au-dessus du sol, pour que la boule ne touche pas les pavés.
	var depart: Vector3 = sol + Vector3.UP * (RAYON_D_UN_PIGEON + 0.1)
	question.transform.origin = to_global(depart)
	var porte: Vector3 = Vector3(sol.x, HAUTEUR_DE_LA_PORTE, sol.z)
	for _essai: int in ESSAIS_POUR_LA_PORTE:
		var angle: float = randf() * TAU
		var decalage: float = randf_range(DECALAGE_DE_LA_PORTE.x, DECALAGE_DE_LA_PORTE.y)
		var essai: Vector3 = porte + Vector3(cos(angle), 0.0, sin(angle)) * decalage
		if Vector2(essai.x, essai.z).length() > RAYON_DEGAGE:
			continue
		question.motion = to_global(essai) - question.transform.origin
		if get_world_3d().direct_space_state.cast_motion(question)[0] >= 1.0:
			return essai
	return porte   # Tout droit vers le haut.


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

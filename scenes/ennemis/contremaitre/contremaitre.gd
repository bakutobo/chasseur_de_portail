extends Boss
class_name Contremaitre
## Contremaitre : le boss de la mine, un géant lent à la masse.
##
## Tout ce qui fait un boss (phases, zones rouges, contre parfait, barre de
## vie) vient de `Boss` (boss.gd). Ce script n'écrit que SES attaques :
##
##   coup_de_masse   il lève sa masse et l'abat sur le sol, loin devant lui ;
##   balayage        elle passe à hauteur de poitrine, de sa gauche à sa droite ;
##   lancer_chaine   de loin, sa chaîne attrape le héros et le ramène à lui. Un
##                   pilier entre les deux l'arrête.
##
## LES PILIERS (voir `PilierFonderie`) sont la clé du combat. Quand sa masse en
## touche un, le pilier casse, les pierres lui tombent dessus et il reste sonné :
## c'est le meilleur moment pour frapper. Il n'y en a que quatre.
##
## SOUS LA MOITIÉ DE SA VIE, il ouvre les coulées de métal (voir `CouleeMetal`) :
## la salle rétrécit, et il frappe plus vite.
##
## Il marche lourdement et ne court jamais : on le distance sans peine, mais sa
## chaîne empêche de le battre de loin.
##
## Ses chiffres (PV, dégâts, vitesse...) sont dans `contremaitre.tscn`.

## Annoncé quand un pilier lui tombe dessus.
signal sonne

## Le bout de sa masse, vu de l'os « Masse » (mesuré sur le modèle).
const TETE_DE_LA_MASSE: Vector3 = Vector3(0.0, 0.12, 1.0)
## Sous la moitié de sa vie, ses gestes sont joués plus vite.
const GESTE_PHASE_2: float = 1.25
## Pendant qu'il lève sa masse, il tourne encore vers le héros, lourdement (en
## radians par seconde). Puis il ne tourne plus : c'est le moment d'esquiver.
const VIRAGE_EN_ARMANT: float = 1.5

## Coup de masse. Les instants du geste, à sa vitesse normale.
const MASSE_FIN_DE_VISEE: float = 1.35
const MASSE_DESCEND: float = 1.6
const MASSE_TOUCHE: float = 1.87
const MASSE_DUREE: float = 3.72
## Où elle frappe devant lui, et jusqu'où le choc blesse.
const MASSE_DEVANT: float = 3.7
const MASSE_RAYON: float = 2.6
const MASSE_DEGATS: float = 1.5
const MASSE_DISTANCE_MAX: float = 6.0
const SECOUSSE_DU_SOL: float = 0.7

## Balayage.
const BALAYAGE_FIN_DE_VISEE: float = 1.3
const BALAYAGE_PART: float = 1.7
const BALAYAGE_TOUCHE: float = 1.88
const BALAYAGE_FINIT: float = 2.02
const BALAYAGE_DUREE: float = 3.9
const BALAYAGE_PORTEE: float = 4.4
const BALAYAGE_OUVERTURE: float = 0.1
const BALAYAGE_DISTANCE_MAX: float = 4.2

## Lancer de chaîne. Il vise, la chaîne part, reste tendue, puis il tire.
const CHAINE_FIN_DE_VISEE: float = 0.9
const CHAINE_PART: float = 1.2
const CHAINE_TIRE: float = 1.85
const CHAINE_DUREE: float = 3.25
const CHAINE_DISTANCE_MIN: float = 5.5
const CHAINE_PORTEE: float = 13.0
const CHAINE_VITESSE: float = 42.0
const CHAINE_RETOUR: float = 24.0
## À quelle hauteur elle file, et jusqu'où de son trajet elle attrape.
const CHAINE_HAUTEUR: float = 1.2
const CHAINE_RAYON: float = 0.75
const CHAINE_DEGATS: float = 0.45
## Le héros attrapé glisse jusqu'ici devant lui, à cette vitesse.
const CHAINE_RAMENE_A: float = 2.8
const CHAINE_VITESSE_DU_HEROS: float = 19.0
## Le temps entre deux chaînes : celui de se mettre à l'abri.
const CHAINE_REPOS: float = 6.0
## Elle est enroulée sur son avant-bras gauche : elle part de son premier maillon.
const OS_DE_LA_CHAINE: String = "Chaine.1.1"

## Le pilier qui lui tombe dessus : la part de sa vie qu'il perd, et le temps
## qu'il reste sonné.
const PART_DE_VIE_D_UN_PILIER: float = 0.06
const DUREE_SONNE: float = 7.1   # tomber, une boucle à genoux, se relever

## Ses gestes qui tournent en boucle (le modèle ne le dit pas).
const GESTES_EN_BOUCLE: Array[StringName] = [&"repos", &"marche", &"genoux"]

## Son rugissement : l'instant où il s'ouvre, crie, et où sa masse frappe le sol.
const CRI: float = 0.52
const CRI_AVANCE_DU_SON: float = 0.12

## Ce que sa salle lui prête (voir `prendre_la_salle`).
var _piliers: Array[PilierFonderie] = []
var _coulees: Array[CouleeMetal] = []
var _os_de_la_masse: int = -1
var _a_ouvert_les_coulees: bool = false
var _os_de_la_chaine: int = -1
var _chaine: ChaineLancee = null
var _cache_de_la_chaine: CacheDeLaChaine = null
var _dernier_coup_de_pres: StringName = &""
var _repos_de_la_chaine: float = CHAINE_REPOS * 0.5


func _ready() -> void:
	_mettre_ses_gestes_en_boucle()
	super()
	_os_de_la_masse = _squelette.find_bone("Masse")
	_os_de_la_chaine = _squelette.find_bone(OS_DE_LA_CHAINE)
	_cache_de_la_chaine = CacheDeLaChaine.new()
	_cache_de_la_chaine.os = _os_de_la_chaine
	_cache_de_la_chaine.active = false
	_squelette.add_child(_cache_de_la_chaine)
	add_child(BruitsDuBoss.new())   # ses pas lourds


## Les piliers qu'il peut casser et les coulées qu'il peut ouvrir.
func prendre_la_salle(piliers: Array[PilierFonderie], coulees: Array[CouleeMetal]) -> void:
	_piliers = piliers
	_coulees = coulees


## Où est la tête de sa masse, dans le monde.
func tete_de_la_masse() -> Vector3:
	return _squelette.global_transform * _squelette.get_bone_global_pose(_os_de_la_masse) * TETE_DE_LA_MASSE


## Le choc de sa masse sur le sol : le bruit, la secousse, la poussière. Répond
## l'endroit touché.
func faire_trembler_le_sol() -> Vector3:
	var choc: Vector3 = global_position + direction_regard() * MASSE_DEVANT
	Sons.jouer("impact_lourd", choc, 4.0)
	Rythme.secouer(SECOUSSE_DU_SOL)
	Apparitions._poussiere(get_parent(), choc, 2.4, 24)
	return choc


func _changer_moment(nouveau: Moment) -> void:
	super(nouveau)
	if nouveau == Moment.RUGISSEMENT:
		_crier()


func _agir(delta: float) -> void:
	super(delta)
	if _repos_de_la_chaine > 0.0:
		_repos_de_la_chaine -= delta
		if _repos_de_la_chaine <= 0.0 and _derniere_attaque == &"lancer_chaine":
			_derniere_attaque = &""   # de loin, il n'a que ça : il peut recommencer
	if phase >= 2 and not _a_ouvert_les_coulees and moment != Moment.MORT:
		_a_ouvert_les_coulees = true
		for coulee: CouleeMetal in _coulees:
			coulee.couler()


func _attaques_possibles(distance: float) -> Array[StringName]:
	var liste: Array[StringName] = []
	if distance <= MASSE_DISTANCE_MAX:
		liste.append(&"coup_de_masse")
	if distance <= BALAYAGE_DISTANCE_MAX:
		liste.append(&"balayage")
	if liste.size() > 1:
		liste.erase(_dernier_coup_de_pres)   # même après une chaîne, il varie
	if distance >= CHAINE_DISTANCE_MIN and distance <= CHAINE_PORTEE and _repos_de_la_chaine <= 0.0:
		liste.append(&"lancer_chaine")
	return liste


# --- Ses attaques ------------------------------------------------------------

func coup_de_masse() -> void:
	var allure: float = _commencer_le_geste(&"coup_de_masse")
	_annoncer_cercle(global_position + direction_regard() * MASSE_DEVANT, MASSE_RAYON, MASSE_TOUCHE / allure)
	if not await _armer(MASSE_FIN_DE_VISEE / allure, MASSE_DESCEND / allure):
		return
	if not await _suivre_la_masse((MASSE_TOUCHE - MASSE_DESCEND) / allure):
		return
	var choc: Vector3 = faire_trembler_le_sol()
	_donner_coup(ZonesTouche.cercle(get_world_3d(), choc, MASSE_RAYON, ZonesTouche.MASQUE_HEROS), MASSE_DEGATS)
	# La masse est plantée dans le sol, puis il la soulève : on peut le frapper.
	await _attendre((MASSE_DUREE - MASSE_TOUCHE) / allure)


func balayage() -> void:
	var allure: float = _commencer_le_geste(&"balayage")
	_annoncer_cone(BALAYAGE_PORTEE, BALAYAGE_OUVERTURE, BALAYAGE_TOUCHE / allure)
	if not await _armer(BALAYAGE_FIN_DE_VISEE / allure, BALAYAGE_PART / allure):
		return
	Sons.jouer("epee", global_position, 4.0)
	if not await _suivre_la_masse((BALAYAGE_TOUCHE - BALAYAGE_PART) / allure):
		return
	_frapper_cone(BALAYAGE_PORTEE, BALAYAGE_OUVERTURE, 1.0)
	if not await _suivre_la_masse((BALAYAGE_FINIT - BALAYAGE_TOUCHE) / allure):
		return
	await _attendre((BALAYAGE_DUREE - BALAYAGE_FINIT) / allure)


func lancer_chaine() -> void:
	_repos_de_la_chaine = CHAINE_REPOS
	var allure: float = _commencer_le_geste(&"lancer_chaine")
	_annoncer_ligne(CHAINE_PORTEE, CHAINE_RAYON, CHAINE_PART / allure)
	if not await _armer(CHAINE_FIN_DE_VISEE / allure, CHAINE_PART / allure):
		return
	Sons.jouer("chaine_lancee", _attache_de_la_chaine(), 3.0)
	_chaine = ChaineLancee.new()
	add_child(_chaine)
	_cache_de_la_chaine.active = true
	var depart: Vector3 = global_position + Vector3.UP * CHAINE_HAUTEUR
	var avant: Vector3 = direction_regard()
	var parcouru: float = 0.6
	var portee: float = _portee_libre(depart, avant)
	var croise: Heros = null
	var prise: Heros = null
	var temps: float = 0.0
	# 1. Elle file droit devant lui, jusqu'au bout, à un mur, ou au héros.
	while parcouru < portee and prise == null:
		if not await _image_suivante():
			return
		var pas: float = CHAINE_VITESSE * get_physics_process_delta_time()
		if croise == null:
			croise = _heros_sur_la_ligne(depart + avant * parcouru, avant, minf(pas, portee - parcouru))
			if croise != null:
				var esquive: bool = croise.est_intouchable
				if _accrocher(croise, avant):
					prise = croise
				elif not esquive:
					portee = parcouru   # son bouclier l'a arrêtée
		parcouru = minf(parcouru + pas, portee)
		temps += get_physics_process_delta_time()
		# Elle part de son bras, plus haut que le héros, et descend vers lui.
		var bout: Vector3 = depart + avant * parcouru
		bout.y = lerpf(_attache_de_la_chaine().y, depart.y, parcouru / portee)
		_chaine.placer(_attache_de_la_chaine(), bout, 0.5)
	if prise == null and portee < CHAINE_PORTEE:
		Sons.jouer("impact_armure", depart + avant * portee)   # elle tape la pierre
	# 2. Tendue, un instant.
	var crochet: Vector3 = depart + avant * parcouru
	while temps < (CHAINE_TIRE - CHAINE_PART) / allure:
		if not await _image_suivante():
			return
		temps += get_physics_process_delta_time()
		if prise != null:
			crochet = prise.global_position + Vector3.UP * CHAINE_HAUTEUR
		_chaine.placer(_attache_de_la_chaine(), crochet, 0.0 if prise != null else 0.8)
	# 3. Il tire : le crochet revient, avec le héros s'il le tient.
	var retour: float = 0.0
	if prise != null:
		var vers: Vector3 = _a_plat(prise.global_position - global_position)
		prise.etre_tire_vers(global_position + vers.normalized() * CHAINE_RAMENE_A,
				maxf(0.15, (vers.length() - CHAINE_RAMENE_A) / CHAINE_VITESSE_DU_HEROS))
	while _a_plat(crochet - global_position).length() > (CHAINE_RAMENE_A + 0.3 if prise != null else 1.0) and retour < 1.0:
		if not await _image_suivante():
			return
		var image: float = get_physics_process_delta_time()
		retour += image
		if prise != null:
			crochet = prise.global_position + Vector3.UP * CHAINE_HAUTEUR
		else:
			crochet = crochet.move_toward(_attache_de_la_chaine(), CHAINE_RETOUR * image)
		_chaine.placer(_attache_de_la_chaine(), crochet, 0.0 if prise != null else 1.0)
	if prise != null:
		prise.etre_tire_vers(prise.global_position, 0.05)   # il s'arrête net, sans glisser plus loin
	_ranger_la_chaine()
	await _attendre(maxf(0.05, (CHAINE_DUREE - CHAINE_PART) / allure - temps - retour))


# --- Réactions (appelées par Ennemi) -----------------------------------------

func _quand_mort(coup: Coup) -> void:
	super(coup)
	for coulee: CouleeMetal in _coulees:
		coulee.refroidir()


# --- Privé -------------------------------------------------------------------

func _interrompre() -> void:
	super()
	_ranger_la_chaine()


func _crier() -> void:
	if await _attendre(CRI - CRI_AVANCE_DU_SON):
		Sons.jouer("contremaitre_rugit", global_position + Vector3.UP * 3.0, 4.0)
	else:
		return
	if await _attendre(CRI_AVANCE_DU_SON):
		Rythme.secouer(SECOUSSE_DU_SOL)
		Apparitions._poussiere(get_parent(), tete_de_la_masse(), 1.0, 7)


func _ranger_la_chaine() -> void:
	if _chaine != null:
		_chaine.queue_free()
		_chaine = null
		_cache_de_la_chaine.active = false


func _attache_de_la_chaine() -> Vector3:
	return _squelette.global_transform * _squelette.get_bone_global_pose(_os_de_la_chaine).origin


# Jusqu'où la chaîne peut filer : un pilier ou un mur l'arrête.
func _portee_libre(depart: Vector3, avant: Vector3) -> float:
	var rayon := PhysicsRayQueryParameters3D.create(depart, depart + avant * CHAINE_PORTEE, 1)
	var choc: Dictionary = get_world_3d().direct_space_state.intersect_ray(rayon)
	return CHAINE_PORTEE if choc.is_empty() else depart.distance_to(choc["position"])


func _heros_sur_la_ligne(ici: Vector3, avant: Vector3, longueur: float) -> Heros:
	for touche: Node3D in ZonesTouche.ligne(get_world_3d(), _au_sol(ici), avant, longueur, CHAINE_RAYON, ZonesTouche.MASQUE_HEROS):
		if touche is Heros:
			return touche as Heros
	return null


# Vrai si la chaîne le tient : une esquive, une parade ou le bouclier le sauvent.
func _accrocher(heros: Heros, avant: Vector3) -> bool:
	var vie: int = heros.points_de_vie
	var coup := Coup.new()
	coup.degats = roundi(degats * CHAINE_DEGATS)
	coup.direction = avant
	coup.attaquant = self
	coup.nom = nom_du_coup(&"lancer_chaine")
	heros.recevoir_coup(coup)
	return heros.points_de_vie < vie and not heros.est_mort


func _au_sol(point: Vector3) -> Vector3:
	return Vector3(point.x, global_position.y, point.z)


# L'éclat qui prévient brille sur ce qui va frapper : sa masse, ou la main qui
# lance la chaîne.
func _pointe_de_l_arme() -> Vector3:
	return _attache_de_la_chaine() if _derniere_attaque == &"lancer_chaine" else tete_de_la_masse()


# Il fait face au héros et lance son geste. Répond la vitesse du geste.
func _commencer_le_geste(nom: StringName) -> float:
	var allure: float = 1.0 if phase == 1 else GESTE_PHASE_2
	if nom != &"lancer_chaine":
		_dernier_coup_de_pres = nom
	_viser_le_heros()
	_rejouer(nom)
	_animation.speed_scale = allure
	return allure


# Il lève sa masse : il suit encore le héros jusqu'à `fin_de_visee`, puis il ne
# tourne plus jusqu'à `depart_du_coup`. Répond faux si l'attaque a été coupée.
func _armer(fin_de_visee: float, depart_du_coup: float) -> bool:
	_est_en_annonce = true
	var temps: float = 0.0
	while temps < fin_de_visee:
		var pas: float = get_physics_process_delta_time()
		if is_instance_valid(cible):
			var vers: Vector3 = _a_plat(cible.global_position - global_position)
			_tourner_avec_sa_zone(rotate_toward(rotation.y, atan2(-vers.x, -vers.z), VIRAGE_EN_ARMANT * pas))
		if not await _image_suivante():
			return false
		temps += pas
	faire_briller_l_arme(TAILLE_DE_L_ECLAT)
	if not await _attendre(depart_du_coup - fin_de_visee):
		return false
	_est_en_annonce = false
	return true


# La zone rouge tourne avec lui : elle montre toujours où il va frapper.
func _tourner_avec_sa_zone(angle: float) -> void:
	var avant: Transform3D = global_transform
	rotation.y = angle
	var tour: Transform3D = global_transform * avant.affine_inverse()
	for zone: ZoneDanger in _zones:
		if is_instance_valid(zone):
			zone.global_transform = tour * zone.global_transform


# Suit la tête de la masse pendant `duree`. Si elle rencontre un pilier, il casse
# et l'attaque s'arrête là. Répond faux si l'attaque ne doit pas continuer.
func _suivre_la_masse(duree: float) -> bool:
	var temps: float = 0.0
	var avant: Vector3 = tete_de_la_masse()
	while temps < duree:
		if not await _image_suivante():
			return false
		temps += get_physics_process_delta_time()
		var ici: Vector3 = tete_de_la_masse()
		for pilier: PilierFonderie in _piliers:
			# Elle va vite : on regarde aussi à mi-chemin entre deux images.
			if pilier.est_touche_par(ici) or pilier.est_touche_par((avant + ici) * 0.5):
				_recevoir_le_pilier(pilier)
				return false
		avant = ici
	return true


func _recevoir_le_pilier(pilier: PilierFonderie) -> void:
	pilier.casser(global_position)
	_demande_a_genoux = DUREE_SONNE
	var pierres := Coup.new()
	pierres.degats = roundi(points_de_vie_max * PART_DE_VIE_D_UN_PILIER)
	pierres.direction = _a_plat(global_position - pilier.global_position).normalized()
	pierres.est_sans_reaction = true
	recevoir_coup(pierres)
	sonne.emit()


func _mettre_ses_gestes_en_boucle() -> void:
	var gestes: AnimationLibrary = _animation.get_animation_library(&"")
	for nom: StringName in GESTES_EN_BOUCLE:
		gestes.get_animation(nom).loop_mode = Animation.LOOP_LINEAR


## Rend invisible la chaîne enroulée sur son bras pendant que l'autre vole.
class CacheDeLaChaine extends SkeletonModifier3D:
	var os: int = -1

	func _process_modification() -> void:
		get_skeleton().set_bone_pose_scale(os, Vector3.ONE * 0.001)

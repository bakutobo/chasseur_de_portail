extends Boss
class_name Jardinier
## Jardinier : le boss de la Roncière, un géant de racines à la faux.
##
## Il soigne son jardin de ronces avec la force qu'il vole à l'arbre. Tout ce qui
## fait un boss (phases, zones rouges, contre parfait, barre de vie) vient de
## `Boss` (boss.gd). Ce script n'écrit que SES attaques :
##
##   grande_fauche   sa faux passe très loin devant lui, de sa droite à sa gauche ;
##   abattre         il s'élance et plante sa lame dans le sol. Elle y reste
##                   coincée un moment : c'est là qu'il faut frapper ;
##   semer           de loin, son bras de racines fait jaillir une ligne de ronces ;
##   moisson         sous la moitié de sa vie : trois fauches en avançant, puis la
##                   lame plantée ;
##   boire           blessé, il s'agenouille et boit la force de l'arbre.
##
## LES RACINES (voir `RacineNourriciere`) sont la clé du combat. Quand il boit, elles
## sortent de terre et il se soigne, à l'abri d'un cercle de ronces. Il ne faut pas
## le frapper, lui : il faut courir en trancher une. Elle ne repoussera pas, et il
## reste sonné un long moment. Il n'y en a que quatre.
##
## Ses chiffres (PV, dégâts, vitesse...) sont dans `jardinier.tscn`.

## Annoncé quand une racine est tranchée pendant qu'il boit.
signal sonne

## Sa taille : la même que dans la scène (`Modele/Glb`).
const TAILLE_DU_MODELE: float = 2.1
## La pointe de sa faux, vue de l'os de sa main (mesurée sur le modèle).
const POINTE_DE_LA_FAUX: Vector3 = Vector3(-0.034, 1.106, 1.028)
const OS_DE_LA_FAUX: String = "DEF-hand.R"
const OS_DES_RACINES: String = "DEF-hand.L"
## L'os qui porte tout le corps : c'est lui qui s'éloigne dans un geste du pack.
const OS_DU_CORPS: String = "root"

## Sous la moitié de sa vie, ses gestes sont joués plus vite.
const GESTE_PHASE_2: float = 1.22
## Pendant qu'il arme, il tourne encore vers le héros (en radians par seconde).
const VIRAGE_EN_ARMANT: float = 1.9
const FONDU_DU_GESTE: float = 0.3

## Grande fauche. Les instants du geste, puis le temps qu'il met à y arriver.
const FAUCHE_ARMEE: float = 0.32
const FAUCHE_TOUCHE: float = 0.46
const FAUCHE_FINIE: float = 0.52
const FAUCHE_PORTEE: float = 5.0
const FAUCHE_OUVERTURE: float = 0.05
const FAUCHE_DISTANCE_MAX: float = 5.2

## Abattre : la fin du geste « moisson ».
const ABATTRE_DEBUT: float = 1.28
const ABATTRE_ARME: float = 1.5
const ABATTRE_TOUCHE: float = 1.62
const ABATTRE_PLANTE: float = 1.95
const ABATTRE_LONGUEUR: float = 6.6
const ABATTRE_DEMI_LARGEUR: float = 1.1
const ABATTRE_DEGATS: float = 1.5
const ABATTRE_DISTANCE_MAX: float = 7.0
## Le temps que sa lame reste plantée.
const DUREE_PLANTEE: float = 1.5
const SECOUSSE_DU_SOL: float = 0.65

## Moisson : [instant armé, instant de la touche, instant fini, temps pour armer].
const MOISSON: Array[Array] = [[0.2, 0.3, 0.42, 0.85], [0.6, 0.72, 0.82, 0.5], [1.05, 1.18, ABATTRE_DEBUT, 0.5]]
const MOISSON_DEGATS: float = 0.8
const MOISSON_PORTEE: float = 4.7

## Semer.
const SEMER_ARME: float = 0.85
const SEMER_DUREE: float = 1.0
const SEMER_DISTANCE_MIN: float = 5.0
const SEMER_PORTEE: float = 17.0
const SEMER_REPOS: float = 4.5
const SEMER_DEGATS: float = 0.75
const RONCES_PAR_LIGNE: int = 6
const PREMIERE_RONCE: float = 3.2
const ENTRE_DEUX_RONCES: float = 2.2
const ANNONCE_DES_RONCES: float = 0.55
const RETARD_DES_RONCES: float = 0.13
const DUREE_DES_RONCES: float = 3.5
## En rage il sème trois lignes, avec cet écart entre elles (en degrés).
const ECART_DES_LIGNES: float = 27.0

## Boire. Ce qu'il regagne chaque seconde, par racine encore entière.
const VIE_BUE_PAR_RACINE: float = 0.0045
const DUREE_BOIRE: float = 9.0
const REPOS_DE_BOIRE: float = 20.0
const BOIT_SOUS: float = 0.78
const DUREE_S_AGENOUILLER: float = 1.0
const DUREE_SE_RELEVER: float = 1.1
const RONCES_DE_GARDE: int = 8
const RAYON_DE_GARDE: float = 3.3
const FORCE_DE_LA_SEVE: float = 2.6
const FORCE_EN_BUVANT: float = 6.5
## Une racine tranchée : la part de sa vie qu'il perd, et le temps qu'il reste sonné.
const PART_DE_VIE_D_UNE_RACINE: float = 0.06
const DUREE_SONNE: float = 6.0

## Ses gestes qui tournent en boucle, dans les deux sens pour le repos.
const GESTE_ALLER_RETOUR: StringName = &"repos"

var _racines: Array[RacineNourriciere] = []
var _os_de_la_faux: int = -1
var _os_des_racines: int = -1
var _seve: ShaderMaterial = null
var _ronces: Array[RonceSemee] = []
var _repos_de_semer: float = SEMER_REPOS * 0.5
var _repos_de_boire: float = 0.0
var _boit: bool = false
var _reste_a_terre: bool = false
var _soin_en_attente: float = 0.0
# Le chemin que son corps fait dans le geste en cours (voir `_sortir_le_trajet`).
var _trajet: Curve = null
var _instant_du_trajet: float = 0.0


func _ready() -> void:
	_animation.get_animation(GESTE_ALLER_RETOUR).loop_mode = Animation.LOOP_PINGPONG
	_sortir_le_trajet(&"moisson")
	super()
	_seve = MatieresRonciere.habiller_une_bete(_modele)
	_seve.set_shader_parameter(&"force", FORCE_DE_LA_SEVE)
	_seve.set_shader_parameter(&"vie", 1.0)
	_os_de_la_faux = _squelette.find_bone(OS_DE_LA_FAUX)
	_os_des_racines = _squelette.find_bone(OS_DES_RACINES)
	add_child(BruitsDuBoss.new())   # ses pas lourds


## Les racines où il boira.
func prendre_le_jardin(racines: Array[RacineNourriciere]) -> void:
	_racines = racines
	for racine: RacineNourriciere in _racines:
		racine.mort.connect(_on_racine_tranchee)


## Où est la pointe de sa faux, dans le monde.
func pointe_de_la_faux() -> Vector3:
	return _squelette.global_transform * _squelette.get_bone_global_pose(_os_de_la_faux) * POINTE_DE_LA_FAUX


func racines_entieres() -> int:
	return _racines.filter(func(r: RacineNourriciere) -> bool: return not r.est_mort).size()


func est_en_train_de_boire() -> bool:
	return _boit


func _agir(delta: float) -> void:
	super(delta)
	_repos_de_semer -= delta
	if not _boit:
		_repos_de_boire -= delta
	if _repos_de_semer <= 0.0 and _derniere_attaque == &"semer":
		_derniere_attaque = &""   # de loin, il n'a que ça : il peut recommencer
	vitesse_voulue += _vitesse_du_trajet(delta)


func _attaques_possibles(distance: float) -> Array[StringName]:
	if _repos_de_boire <= 0.0 and racines_entieres() > 0 and points_de_vie < points_de_vie_max * BOIT_SOUS:
		_derniere_attaque = &""
		return [&"boire"]
	var liste: Array[StringName] = []
	if distance <= FAUCHE_DISTANCE_MAX:
		liste.append(&"grande_fauche")
		if phase >= 2:
			# Deux fois dans le chapeau : en rage, c'est elle qu'on doit voir le plus.
			liste.append_array([&"moisson", &"moisson"])
	if distance <= ABATTRE_DISTANCE_MAX:
		liste.append(&"abattre")
	if distance >= SEMER_DISTANCE_MIN and distance <= SEMER_PORTEE and _repos_de_semer <= 0.0:
		liste.append(&"semer")
	return liste


# --- Ses attaques ------------------------------------------------------------

func grande_fauche() -> void:
	_commencer(&"grande_fauche")
	_annoncer_cone(FAUCHE_PORTEE, FAUCHE_OUVERTURE, _duree(1.05 + 0.18))
	if not await _armer(FAUCHE_ARMEE, 1.05):
		return
	Sons.jouer("epee", global_position, 5.0)
	if not await _aller_a(FAUCHE_TOUCHE, 0.18):
		return
	_frapper_cone(FAUCHE_PORTEE, FAUCHE_OUVERTURE, 1.0)
	if not await _aller_a(FAUCHE_FINIE, 0.08):
		return
	if not await _aller_a(0.78, 0.6):
		return
	await _aller_a(1.25, 0.85)


func abattre() -> void:
	_commencer(&"moisson", ABATTRE_DEBUT)
	_annoncer_ligne(ABATTRE_LONGUEUR, ABATTRE_DEMI_LARGEUR, _duree(1.05 + 0.15))
	if await _armer(ABATTRE_ARME, 1.05):
		await _planter_la_lame()


func moisson() -> void:
	_commencer(&"moisson")
	for fauche: Array in MOISSON:
		_annoncer_cone(MOISSON_PORTEE, FAUCHE_OUVERTURE, _duree(fauche[3] + 0.12))
		if not await _armer(fauche[0], fauche[3]):
			return
		Sons.jouer("epee", global_position, 4.0)
		if not await _aller_a(fauche[1], 0.12):
			return
		_frapper_cone(MOISSON_PORTEE, FAUCHE_OUVERTURE, MOISSON_DEGATS)
		if not await _aller_a(fauche[2], 0.14):
			return
	_annoncer_ligne(ABATTRE_LONGUEUR, ABATTRE_DEMI_LARGEUR, _duree(0.6 + 0.15))
	if await _armer(ABATTRE_ARME, 0.6):
		await _planter_la_lame()


# La lame tombe devant lui et se plante. Il doit l'arracher : on peut le frapper.
func _planter_la_lame() -> void:
	var depart: Vector3 = global_position
	var avant: Vector3 = direction_regard()
	if not await _aller_a(ABATTRE_TOUCHE, 0.15):
		return
	var choc: Vector3 = _au_sol(pointe_de_la_faux())
	_donner_coup(ZonesTouche.ligne(get_world_3d(), depart, avant, ABATTRE_LONGUEUR, ABATTRE_DEMI_LARGEUR,
			ZonesTouche.MASQUE_HEROS), ABATTRE_DEGATS)
	Sons.jouer("impact_lourd", choc, 3.0)
	Rythme.secouer(SECOUSSE_DU_SOL)
	EclatsDeTerre.lancer(get_parent(), choc, 1.7)
	if not await _aller_a(ABATTRE_PLANTE, DUREE_PLANTEE):
		return
	EclatsDeTerre.lancer(get_parent(), _au_sol(pointe_de_la_faux()), 0.8)
	await _aller_a(2.9, 1.2)


func semer() -> void:
	_repos_de_semer = SEMER_REPOS
	_commencer(&"semer_vise")
	if not await _armer(0.5, SEMER_ARME):
		return
	_rejouer(&"semer", 0.08)
	Sons.jouer("semeur_lance", main_de_racines(), 3.0)
	var lignes: Array = [0.0] if phase == 1 else [-ECART_DES_LIGNES, 0.0, ECART_DES_LIGNES]
	for ecart: float in lignes:
		var sens: Vector3 = direction_regard().rotated(Vector3.UP, deg_to_rad(ecart))
		for i: int in RONCES_PAR_LIGNE:
			_semer_une_ronce(global_position + sens * (PREMIERE_RONCE + ENTRE_DEUX_RONCES * i),
					ANNONCE_DES_RONCES + RETARD_DES_RONCES * i, DUREE_DES_RONCES, SEMER_DEGATS)
	await _attendre(SEMER_DUREE / _allure())


func boire() -> void:
	_repos_de_boire = REPOS_DE_BOIRE
	_boit = true
	_soin_en_attente = 0.0
	_commencer(&"genoux_chute")
	Sons.jouer("jardinier_boit", global_position, 2.0)
	if not await _aller_a(0.96, DUREE_S_AGENOUILLER):
		return
	_rejouer(&"genoux", FONDU_DU_GESTE)
	EclatsDeTerre.lancer(get_parent(), _au_sol(main_de_racines()), 1.0)
	for i: int in RONCES_DE_GARDE:
		_semer_une_ronce(global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / RONCES_DE_GARDE) * RAYON_DE_GARDE,
				0.7, DUREE_BOIRE, SEMER_DEGATS)
	for racine: RacineNourriciere in _racines:
		racine.sortir(global_position)
	_allumer_la_seve(FORCE_EN_BUVANT, 1.0)
	var reste: float = DUREE_BOIRE
	while reste > 0.0:
		if not await _image_suivante():
			return
		var image: float = get_physics_process_delta_time()
		reste -= image
		_se_soigner(points_de_vie_max * VIE_BUE_PAR_RACINE * racines_entieres() * image)
	_finir_de_boire()
	_commencer(&"genoux_lever")
	await _aller_a(0.9, DUREE_SE_RELEVER)


# --- Réactions ---------------------------------------------------------------

# Tant que la terre le nourrit, rien ne le fait plier : il faut couper une racine.
func _remplir_la_jauge(poids: float) -> void:
	if not _boit:
		super(poids)


func _on_racine_tranchee() -> void:
	if not _boit or est_mort:
		return
	_reste_a_terre = true
	_demande_a_genoux = DUREE_SONNE
	var douleur := Coup.new()
	douleur.degats = roundi(points_de_vie_max * PART_DE_VIE_D_UNE_RACINE)
	douleur.est_sans_reaction = true
	recevoir_coup(douleur)
	Sons.jouer("jardinier_rugit", global_position + Vector3.UP * 3.0, 3.0)
	sonne.emit()


func _changer_moment(nouveau: Moment) -> void:
	super(nouveau)
	if nouveau == Moment.A_GENOUX and _reste_a_terre:
		_reste_a_terre = false
		_rester_a_terre.call_deferred()
	elif nouveau == Moment.RUGISSEMENT:
		_entrer_en_rage()


# Il était déjà à genoux : il n'a pas à y retomber.
func _rester_a_terre() -> void:
	if moment == Moment.A_GENOUX:
		_animation.clear_queue()
		_rejouer(&"genoux")


# La rage : il lève sa faux, et des ronces jaillissent tout autour de lui.
func _entrer_en_rage() -> void:
	Sons.jouer("jardinier_rugit", global_position + Vector3.UP * 3.0, 4.0)
	EclatsDeTerre.lancer(get_parent(), global_position, 2.0)
	_allumer_la_seve(FORCE_DE_LA_SEVE * 1.6, 0.8)
	for i: int in RONCES_DE_GARDE:
		_semer_une_ronce(global_position + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / RONCES_DE_GARDE) * RAYON_DE_GARDE,
				0.9, 2.5, SEMER_DEGATS)


func _quand_mort(coup: Coup) -> void:
	super(coup)
	faner_son_jardin()
	create_tween().tween_property(_seve, "shader_parameter/vie", 0.0, 3.0)


## Tout ce qu'il a semé sèche d'un coup.
func faner_son_jardin() -> void:
	for ronce: RonceSemee in _ronces:
		if is_instance_valid(ronce):
			ronce.faner()
	_ronces.clear()


func _interrompre() -> void:
	super()
	_trajet = null
	if _boit:
		_finir_de_boire()
		faner_son_jardin()


func _finir_de_boire() -> void:
	_boit = false
	for racine: RacineNourriciere in _racines:
		racine.rentrer()
	_allumer_la_seve(FORCE_DE_LA_SEVE if phase == 1 else FORCE_DE_LA_SEVE * 1.6, 0.6)


# --- Outils --------------------------------------------------------------------

func main_de_racines() -> Vector3:
	return _squelette.global_transform * _squelette.get_bone_global_pose(_os_des_racines).origin


# L'éclat qui prévient brille sur ce qui va frapper.
func _pointe_de_l_arme() -> Vector3:
	return main_de_racines() if _derniere_attaque == &"semer" else pointe_de_la_faux()


func _allure() -> float:
	return 1.0 if phase == 1 else GESTE_PHASE_2


func _duree(secondes: float) -> float:
	return secondes / _allure()


# Il fait face au héros et lance un geste, depuis l'instant `debut`.
func _commencer(nom: StringName, debut: float = 0.0) -> void:
	_viser_le_heros()
	_rejouer(nom, FONDU_DU_GESTE)
	if debut > 0.0:
		_animation.seek(debut)
	var geste: Animation = _animation.get_animation(nom)
	_trajet = geste.get_meta(&"trajet") if geste.has_meta(&"trajet") else null
	_instant_du_trajet = debut


# Le geste avance jusqu'à `instant` en `duree` secondes : lent pour armer, vif pour
# frapper. Répond faux si l'attaque a été coupée.
func _aller_a(instant: float, duree: float) -> bool:
	var secondes: float = _duree(duree)
	_animation.speed_scale = maxf(0.0, instant - _animation.current_animation_position) / secondes
	return await _attendre(secondes)


# Comme `_aller_a`, en suivant encore le héros des yeux pendant les trois premiers
# quarts. Puis il ne tourne plus : c'est le moment d'esquiver.
func _armer(instant: float, duree: float) -> bool:
	var secondes: float = _duree(duree)
	_est_en_annonce = true
	_animation.speed_scale = maxf(0.0, instant - _animation.current_animation_position) / secondes
	var temps: float = 0.0
	while temps < secondes * 0.75:
		var pas: float = get_physics_process_delta_time()
		if is_instance_valid(cible):
			var vers: Vector3 = _a_plat(cible.global_position - global_position)
			_tourner_avec_sa_zone(rotate_toward(rotation.y, atan2(-vers.x, -vers.z), VIRAGE_EN_ARMANT * _allure() * pas))
		if not await _image_suivante():
			return false
		temps += pas
	faire_briller_l_arme(TAILLE_DE_L_ECLAT)
	if not await _attendre(maxf(0.01, secondes - temps)):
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


func _semer_une_ronce(place: Vector3, annonce: float, duree: float, part: float) -> void:
	var sol: Vector3 = _point_praticable(place)
	if _a_plat(sol - place).length() > 1.0:
		return   # Hors du jardin, ou au-dessus du vide.
	_ronces = _ronces.filter(func(r: Variant) -> bool: return is_instance_valid(r))
	_ronces.append(RonceSemee.semer(get_parent(), _au_sol(place), roundi(degats * part), self, nom_du_coup(&"semer"), annonce, duree, 1.05))


func _au_sol(point: Vector3) -> Vector3:
	return Vector3(point.x, global_position.y, point.z)


func _se_soigner(points: float) -> void:
	_soin_en_attente += points
	var entiers: int = floori(_soin_en_attente)
	if entiers <= 0:
		return
	_soin_en_attente -= entiers
	points_de_vie = mini(points_de_vie + entiers, points_de_vie_max)
	Evenements.boss_vie_changee.emit(points_de_vie, points_de_vie_max, phase)


func _allumer_la_seve(force: float, duree: float) -> void:
	create_tween().tween_property(_seve, "shader_parameter/force", force, duree)


# Dans le geste du pack, son corps s'éloigne de son point de départ. On retire ce
# chemin du geste et on le garde à part : c'est le boss lui-même qui avancera
# d'autant (`_vitesse_du_trajet`). Ses pieds ne glissent pas, et on le touche là
# où on le voit. Fait une seule fois : le geste est partagé.
func _sortir_le_trajet(nom: StringName) -> void:
	var geste: Animation = _animation.get_animation(nom)
	if geste.has_meta(&"trajet"):
		return
	var squelette: Skeleton3D = _modele.find_children("*", "Skeleton3D", true, false)[0]
	var os: int = squelette.find_bone(OS_DU_CORPS)
	var piste: int = -1
	for i: int in geste.get_track_count():
		if geste.track_get_type(i) == Animation.TYPE_POSITION_3D and String(geste.track_get_path(i)).ends_with(":" + OS_DU_CORPS):
			piste = i
	if piste < 0:
		return
	var parent: int = squelette.get_bone_parent(os)
	var repere: Transform3D = squelette.get_bone_global_rest(parent) if parent >= 0 else Transform3D.IDENTITY
	var trajet := Curve.new()
	trajet.max_domain = geste.length
	trajet.max_value = 10.0
	trajet.min_value = -10.0
	var depart: float = (repere * (geste.track_get_key_value(piste, 0) as Vector3)).z
	for cle: int in geste.track_get_key_count(piste):
		var place: Vector3 = repere * (geste.track_get_key_value(piste, cle) as Vector3)
		trajet.add_point(Vector2(geste.track_get_key_time(piste, cle), place.z - depart), 0.0, 0.0, Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR)
		place.z = depart
		geste.track_set_key_value(piste, cle, repere.affine_inverse() * place)
	geste.set_meta(&"trajet", trajet)


func _vitesse_du_trajet(delta: float) -> Vector3:
	if _trajet == null or moment != Moment.ATTAQUE or delta <= 0.0:
		return Vector3.ZERO
	var instant: float = _animation.current_animation_position
	var avance: float = (_trajet.sample(instant) - _trajet.sample(_instant_du_trajet)) * TAILLE_DU_MODELE
	_instant_du_trajet = instant
	return direction_regard() * avance / delta

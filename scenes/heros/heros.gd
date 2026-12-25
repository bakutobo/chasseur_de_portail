extends CharacterBody3D
class_name Heros
## Heros : le chasseur que le joueur dirige.
##
## Ce script s'occupe du corps : marcher, sprinter, sauter, esquiver, tourner
## la caméra (souris ou manette) et encaisser un coup. Les coups que le héros
## DONNE (combos, contre, armes) sont dans le nœud enfant `Modele/Combat`
## (`combat_heros.gd`).
##
## Le héros a des points de vie (100 au départ, comme dans la V33). À 0, il
## tombe : pendant `DELAI_RENAISSANCE` il ne peut plus rien faire, puis il se
## relève avec toute sa vie. C'est provisoire : plus tard, l'écran de défaite
## prendra la place de cette renaissance.
##
## Les chiffres viennent du cahier des charges de la V33 : marche 7, sprint 12,
## esquive de 0,28 s avec 0,33 s d'intouchable et 0,75 s de recharge.
## Depuis, l'esquive a été rallongée pour suivre la vraie longueur des gestes.
##
## Quand un ennemi est ciblé (voir le nœud enfant `Ciblage`, `ciblage.gd`), la
## caméra ne suit plus la souris : elle se place toute seule pour garder le
## héros et sa cible à l'écran.
##
## Le héros ne tourne jamais lui-même : seul le nœud Modele pivote vers
## la direction du mouvement. Comme ça, la caméra et le corps (collision)
## restent stables. Pour savoir où le héros regarde : `direction_regard()`.

## Annoncé quand l'esquive commence (plus tard : sons, effets).
signal esquive_commencee

## L'anneau vert qui court au sol quand on boit une potion.
const COULEUR_POTION: Color = Color(0.55, 1.0, 0.6)
## Vitesses en unités par seconde (1 unité = 1 mètre).
## Ce sont des vitesses humaines : une course tranquille, un sprint, une roulade.
const VITESSE_MARCHE: float = 4.8
const VITESSE_SPRINT: float = 7.4

## Vitesse de changement de vitesse (plus grand = démarre et freine plus sec).
const ACCELERATION_SOL: float = 30.0
const ACCELERATION_AIR: float = 8.0

## Saut : vitesse de départ vers le haut et gravité (saut d'environ 1,4 m).
const VITESSE_SAUT: float = 6.2
const GRAVITE: float = 20.0
## Petite tolérance : on peut sauter un instant après avoir quitté le bord,
## et on peut appuyer un instant avant de toucher le sol.
const DELAI_BORD: float = 0.1
const DELAI_ANTICIPATION: float = 0.12

## Esquive (en secondes). La distance est dans `animation_heros.gd` : le héros
## avance exactement comme son geste.
const DUREE_ESQUIVE: float = 0.7
const DUREE_INTOUCHABLE: float = 0.45
const RECHARGE_ESQUIVE: float = 0.95
## Le pas d'esquive (sur le côté ou en arrière, face à l'ennemi ciblé) est plus
## court et plus vif que la roulade.
const DUREE_PAS_D_ESQUIVE: float = 0.42
const DUREE_INTOUCHABLE_DU_PAS: float = 0.35
const RECHARGE_PAS_D_ESQUIVE: float = 0.65
## Les gestes ont été faits pour 3,6 m et 2,2 m : on allonge un peu.
const ALLONGE_ROULADE: float = 1.08
const ALLONGE_PAS: float = 1.15
## Face à l'ennemi ciblé, on roule si on va plutôt vers lui (0,5 = à moins de 60°).
const ROULADE_VERS_L_AVANT: float = 0.5

## Potion (en secondes depuis le début du geste) : la vie remonte à la première
## gorgée. Avant ce moment, une esquive ou un coup reçu arrête le geste, et la
## potion est gardée. Après la dernière gorgée, le héros peut refrapper.
const DUREE_POTION: float = 2.3
const POTION_MOMENT_DU_SOIN: float = 1.0
const POTION_PEUT_FRAPPER: float = 1.5
## Il marche lentement pendant qu'il boit.
const VITESSE_EN_BUVANT: float = 0.4
## Une potion demandée pendant un coup ou une esquive est bue juste après.
const DELAI_MEMOIRE_POTION: float = 0.6
## Sur le clavier, Maj sert aux deux : un appui court esquive, un appui
## maintenu plus longtemps que ça fait sprinter.
const DELAI_SPRINT: float = 0.18

## Caméra.
const SENSIBILITE_SOURIS: float = 0.0025
const VITESSE_CAMERA_MANETTE: float = 3.0
const ANGLE_CAMERA_MIN: float = deg_to_rad(-75.0)
const ANGLE_CAMERA_MAX: float = deg_to_rad(30.0)
const ANGLE_CAMERA_DEPART: float = deg_to_rad(-15.0)

## Pendant le ciblage : la vitesse à laquelle la caméra se tourne vers la
## cible, de combien elle regarde par-dessus l'épaule (le héros est décalé
## sur le côté pour ne pas cacher la cible), et son inclinaison de base.
const VITESSE_CAMERA_CIBLAGE: float = 7.0
const DECALAGE_CAMERA_CIBLAGE: float = 0.7
const VITESSE_DECALAGE_CIBLAGE: float = 3.0
const ANGLE_CAMERA_CIBLAGE: float = deg_to_rad(-14.0)
const PENTE_CAMERA_CIBLAGE: float = deg_to_rad(8.0)

## Le modèle tourne vers sa direction. Les gestes (courir, frapper, esquiver...)
## sont dans les animations : voir `animation_heros.gd`.
const VITESSE_ROTATION_MODELE: float = 9.0
## Pendant une esquive, il se place bien plus vite.
const VITESSE_ROTATION_ESQUIVE: float = 24.0

## Quand le héros prend un coup (cahier des charges : intouchable 0,8 s).
const DUREE_INTOUCHABLE_BLESSE: float = 0.8
const SECOUSSE_BLESSE: float = 0.6
## Les réactions aux coups reçus, selon leur force :
##   - coup léger : un sursaut de la poitrine ;
##   - coup moyen (à partir de DEGATS_COUP_SEC) : la tête part en arrière ;
##   - coup lourd (à partir de DEGATS_COUP_LOURD, ou imparable) : le héros
##     est jeté au sol, puis se relève. Il ne peut rien faire pendant
##     DUREE_SONNE, mais personne ne peut le frapper tant qu'il est à terre.
const DEGATS_COUP_SEC: int = 15
const DEGATS_COUP_LOURD: int = 25
const DUREE_SONNE: float = 1.9
const INTOUCHABLE_APRES_ETRE_SONNE: float = 0.3
const SECOUSSE_COUP_LOURD: float = 1.0
## Le bouclier arrête un coup s'il vient assez de face (1 = pile en face).
const FACE_DU_BOUCLIER: float = 0.2
## La parade ne marche que contre un coup qui arrive DE FACE : à moins de
## 80° de l'endroit où le héros regarde (0,17 = cos 80°). Un coup dans le dos
## ou sur le flanc le touche, même en garde.
const FACE_DE_LA_PARADE: float = 0.17
## Le choc sur le bouclier fait reculer moitié moins qu'un coup reçu.
const RECUL_SUR_LE_BOUCLIER: float = 0.5
## Quand le bras cède (voir `FatigueBouclier`) : la part du coup qui passe quand
## même (sans elle, attendre derrière le bouclier ne coûterait rien). Il recule au moins de ça, tout se
## fige un instant, puis il ne peut que marcher lentement avant de se reprendre.
const PART_QUI_PASSE: float = 0.5
const RECUL_BRAS_QUI_CEDE: float = 7.0
const ARRET_BRAS_QUI_CEDE: float = 0.12
const VITESSE_BRAS_A_BOUT: float = 0.4

## Vie (cahier des charges : « PV max 100 »).
const POINTS_DE_VIE_DEPART: int = 100
## Pour les outils d'essai (`renait_tout_seul`) : il se relève après ce temps.
const DELAI_RENAISSANCE: float = 2.5
const RALENTI_MORT: float = 0.8
const INTOUCHABLE_APRES_RENAISSANCE: float = 1.5
## Sa couche de collision (couche 2 : le héros), et combien d'images il en sort
## quand il change de zone.
const COUCHE_DU_HEROS: int = 1 << 1
const IMAGES_CACHE_DES_SEUILS: int = 3
const INTOUCHABLE_APRES_TELEPORTATION: float = 0.35
## Le héros n'avance pas pendant un coup si une créature est à moins de ça.
const DISTANCE_SANS_AVANCER: float = 0.9
## Le recul d'un coup reçu s'éteint à cette vitesse.
const FREINAGE_RECUL: float = 30.0
## Il ne prend pas cette vitesse d'un coup : il parcourt une part du recul (mesurée).
const PART_DU_RECUL_PARCOURUE: float = 0.6
const VITESSE_CLIGNOTEMENT: float = 12.0
## Le bruit des pas : un pas tous les tant de mètres (en marche, en sprint).
const LONGUEUR_D_UN_PAS: float = 1.3
const LONGUEUR_D_UN_PAS_EN_SPRINT: float = 1.9
const VOLUME_DES_PAS: float = -8.0
## Esquive parfaite : ralenti, et une seule fois par seconde.
const RALENTI_ESQUIVE_PARFAITE: float = 0.5
const RECHARGE_ESQUIVE_PARFAITE: float = 1.0
const ZOOM_ESQUIVE_PARFAITE: float = 0.4

## Effets de caméra : le zoom resserre le champ de vision de tant de degrés.
const CHAMP_DE_VISION: float = 70.0
const ZOOM_MAX_DEGRES: float = 7.0
## L'anneau de garde grossit un peu au début de la garde.
const GROSSISSEMENT_BOUCLIER: float = 0.8
## Quand il vise à l'arc : la caméra se rapproche, passe par-dessus l'épaule
## droite et resserre l'image, encore un peu plus quand l'arc est bandé.
const DISTANCE_CAMERA_ARC: float = 2.7
const DECALAGE_CAMERA_ARC: float = 0.65
const ZOOM_ARC_DEGRES: float = 8.0
const ZOOM_ARC_BANDE_DEGRES: float = 6.0
const VITESSE_ROTATION_ARC: float = 14.0
## Arc en main, sur un ennemi ciblé : la caméra met d'abord le viseur sur lui.
const DUREE_POUR_CADRER_A_L_ARC: float = 0.35
const VITESSE_POUR_CADRER_A_L_ARC: float = 14.0

## Multiplie la marche et le sprint (statistique Vitesse, monture : plus tard).
@export var multiplicateur_vitesse: float = 1.0
## Multiplie les dégâts reçus (le Rempart du Fruit du Serment les réduit de moitié).
var multiplicateur_degats_recus: float = 1.0
## Multiplie la longueur de l'esquive (le Fruit du Seuil la rallonge).
var multiplicateur_esquive: float = 1.0
## Distance entre la caméra et le héros.
@export var distance_camera: float = 5.0:
	set(valeur):
		distance_camera = valeur
		if is_node_ready():
			_bras_camera.spring_length = valeur

## Pour les outils d'essai : vrai, il se relève tout seul là où il est tombé, sans
## l'écran de défaite (`EcranDefaite`).
static var renait_tout_seul: bool = false

## Les points de vie maximum du héros.
@export var points_de_vie_max: int = POINTS_DE_VIE_DEPART

## Les points de vie en ce moment.
var points_de_vie: int = POINTS_DE_VIE_DEPART
## Vrai entre la chute (0 PV) et la renaissance : le héros ne répond plus.
var est_mort: bool = false
## Vrai pendant l'esquive : rien ne peut blesser le héros (étape du combat).
var est_intouchable: bool = false
## Vrai pendant que le héros esquive (déplacement imposé).
var est_en_esquive: bool = false
## Vrai quand le héros court.
var est_en_sprint: bool = false
## Vrai pendant une cinématique (le portail de la ville l'aspire...) : le héros
## ne lit plus les commandes, ne tombe plus, et c'est la cinématique qui le
## déplace en changeant sa position. Voir `commencer_cinematique()`.
var est_en_cinematique: bool = false

var _angle_horizontal: float = 0.0
var _angle_vertical: float = ANGLE_CAMERA_DEPART
# La visée à l'arc sur un ennemi ciblé (voir `_suivre_en_visant`).
var _ennemi_vise: Ennemi = null
var _temps_de_cadrage: float = 0.0
var _angles_vers_la_cible: Vector2 = Vector2.ZERO
var _direction_esquive: Vector3 = Vector3.ZERO
var _temps_esquive: float = 0.0
var _geste_esquive: StringName = &""
var _duree_esquive: float = 0.0
# Où on en est de la potion (moins que 0 : il ne boit pas).
var _temps_potion: float = -1.0
var _temps_depuis_demande_potion: float = 999.0
var _temps_intouchable: float = 0.0
var _temps_recharge: float = 0.0
var _temps_depuis_sol: float = 0.0
var _temps_depuis_demande_saut: float = 999.0
var _esquive_demandee: bool = false
var _est_appui_clavier_court: bool = false
var _duree_appui_clavier: float = 0.0
var _angle_modele: float = 0.0
var _temps_blesse: float = 0.0
var _temps_esquive_parfaite_possible: float = 0.0
var _recharge_esquive_parfaite: float = 0.0
var _recul: Vector3 = Vector3.ZERO
var _decalage_ciblage: float = 0.0
var _temps_sonne: float = 0.0
var _distance_depuis_le_pas: float = 0.0
# Tiré par une liane (Fruit de Ronce) : la vitesse, et le temps qu'il reste.
var _vitesse_traction: Vector3 = Vector3.ZERO
var _temps_traction: float = 0.0

@onready var _modele: Node3D = $Modele
@onready var _visuel: Node3D = $Modele/Visuel
@onready var _combat: CombatHeros = $Modele/Combat
@onready var _arc: ArcHeros = $Modele/Arc
@onready var _ciblage: Ciblage = $Ciblage
@onready var _pouvoirs: PouvoirsHeros = $Pouvoirs
@onready var _animation: AnimationHeros = $Modele/Animation
@onready var _bouclier: MeshInstance3D = $Bouclier
@onready var _pivot_camera: Node3D = $PivotCamera
@onready var _bras_camera: SpringArm3D = $PivotCamera/BrasCamera
@onready var _camera: Camera3D = $PivotCamera/BrasCamera/Camera
# Les modèles des armes. Chacun porte le nom de son arme (« Epee »...).
@onready var _modeles_armes: Array[Node3D] = [
	$Modele/Visuel/Armes/MainGauche/Poings,
	$Modele/Visuel/Armes/MainDroite/Poings,
]


func _ready() -> void:
	_bras_camera.spring_length = distance_camera
	# La caméra ne doit pas rester coincée dans le corps du héros.
	_bras_camera.add_excluded_object(get_rid())
	# Elle bute aussi sur la vraie forme des bâtiments (voir `SolDesPieds`) :
	# sinon elle entrait dans les étages des maisons, qu'on voyait alors sans murs.
	_bras_camera.collision_mask |= SolDesPieds.COUCHE_CAMERA
	Evenements.zone_changee.connect(_on_zone_changee)
	_combat.attaque_commencee.connect(_on_combat_attaque_commencee)
	_combat.arme_changee.connect(_on_combat_arme_changee)
	_on_combat_arme_changee(_combat.arme)
	_reprendre_orientation()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	points_de_vie = points_de_vie_max
	# On annonce la vie de départ une fois que tout le jeu est prêt à écouter.
	Evenements.heros_vie_changee.emit.call_deferred(points_de_vie, points_de_vie_max)


func _input(evenement: InputEvent) -> void:
	if evenement is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_tourner_camera(-evenement.relative.x * SENSIBILITE_SOURIS, -evenement.relative.y * SENSIBILITE_SOURIS)
	elif evenement.is_action_pressed("ui_cancel"):
		# Échap rend la souris (pour fermer la fenêtre, par exemple).
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif evenement is InputEventMouseButton and evenement.pressed \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if evenement.is_action_pressed("esquiver") and not evenement.is_echo():
		if evenement is InputEventKey:
			# Maj : on ne sait pas encore si c'est une esquive ou un sprint.
			_est_appui_clavier_court = true
			_duree_appui_clavier = 0.0
		else:
			_esquive_demandee = true  # Manette : un bouton à part, tout de suite.
	elif evenement.is_action_released("esquiver") and evenement is InputEventKey:
		if _est_appui_clavier_court:
			_esquive_demandee = true
		_est_appui_clavier_court = false

	if evenement.is_action_pressed("sauter"):
		_temps_depuis_demande_saut = 0.0

	# C (ou bas de la croix) : boire une potion, achetée chez l'armurier.
	if evenement.is_action_pressed("boire_potion") and not est_en_cinematique:
		_temps_depuis_demande_potion = 0.0


func _process(delta: float) -> void:
	# Pendant le ciblage, la caméra regarde par-dessus l'épaule du héros.
	_decalage_ciblage = move_toward(_decalage_ciblage,
			DECALAGE_CAMERA_CIBLAGE if _ciblage.cible != null else 0.0,
			VITESSE_DECALAGE_CIBLAGE * delta)
	# Les effets de rythme (voir l'autoload Rythme) : tremblement et zoom.
	var part_arc: float = smoothstep(0.0, 1.0, _arc.visee)
	_bras_camera.spring_length = lerpf(distance_camera, DISTANCE_CAMERA_ARC, part_arc)
	_camera.h_offset = Rythme.decalage_camera.x + lerpf(_decalage_ciblage, DECALAGE_CAMERA_ARC, part_arc)
	_camera.v_offset = Rythme.decalage_camera.y
	_camera.fov = CHAMP_DE_VISION - Rythme.zoom * ZOOM_MAX_DEGRES \
			- (ZOOM_ARC_DEGRES + ZOOM_ARC_BANDE_DEGRES * _arc.tension) * part_arc

	# Plus d'anneau coloré pendant la garde : c'est le geste de parade qui la montre.
	_bouclier.visible = false

	# Blessé : le héros clignote tant qu'il est intouchable.
	var temps: float = Time.get_ticks_msec() / 1000.0
	_visuel.visible = _temps_blesse <= 0.0 or sin(temps * TAU * VITESSE_CLIGNOTEMENT) > 0.0


func _physics_process(delta: float) -> void:
	if est_en_cinematique:
		_mettre_a_jour_camera()
		return
	# Arrêt sur image d'un coup (voir `GelDeCoup`) : il ne bouge plus, ses
	# chronos s'arrêtent, mais la caméra suit toujours la souris.
	if GelDeCoup.est_fige(self):
		_mettre_a_jour_camera()
		return
	_mettre_a_jour_chronos(delta)
	_tourner_camera_manette(delta)
	_suivre_la_cible(delta)
	var est_sonne: bool = _temps_sonne > 0.0
	var a_le_bras_a_bout: bool = _combat.fatigue_bouclier.est_ouvert
	_combat.peut_attaquer = not est_en_esquive and not est_mort and not est_sonne \
			and not a_le_bras_a_bout \
			and (_temps_potion < 0.0 or _temps_potion >= POTION_PEUT_FRAPPER) \
			and not _animation.est_en_percee()

	# Tombé ou sonné, le héros ne lit plus aucune commande.
	var direction: Vector3 = Vector3.ZERO if (est_mort or est_sonne) else _lire_direction()

	if _esquive_demandee and (est_mort or est_sonne):
		_esquive_demandee = false
	# Une esquive demandée pendant une percée part dès que l'élan est fini, et
	# juste après que le bras a cédé, dès qu'il a repris ses appuis.
	if _esquive_demandee and not _animation.est_en_percee() and _combat.fatigue_bouclier.peut_esquiver:
		_esquive_demandee = false
		_essayer_esquiver(direction)

	_s_occuper_de_la_potion(delta)

	if _temps_traction > 0.0:
		_temps_traction -= delta
		velocity.x = _vitesse_traction.x
		velocity.z = _vitesse_traction.z
	elif est_en_esquive:
		var vitesse_esquive: float = _vitesse_de_l_esquive(delta)
		velocity.x = _direction_esquive.x * vitesse_esquive
		velocity.z = _direction_esquive.z * vitesse_esquive
	else:
		_deplacer_au_sol(direction, delta)

	_appliquer_gravite_et_saut(delta)
	move_and_slide()
	_faire_le_bruit_des_pas(delta)
	# Le pas en avant d'un coup (ou la traversée de la dague) : le combat le
	# demande, le héros l'exécute. Les murs l'arrêtent, pas les créatures.
	var deplacement_combat: Vector3 = _combat.prendre_deplacement()
	# L'avancée du geste en cours (un coup d'épée fait un pas en avant).
	deplacement_combat += _avancee_du_geste() + _combat.prendre_pas()
	if not deplacement_combat.is_zero_approx():
		move_and_collide(deplacement_combat)
	_mettre_a_jour_modele(direction, delta)
	_mettre_a_jour_camera()


# Un bruit de pas chaque fois que le héros a parcouru la longueur d'un pas.
func _faire_le_bruit_des_pas(delta: float) -> void:
	if not is_on_floor() or est_en_esquive or _temps_sonne > 0.0:
		return
	_distance_depuis_le_pas += Vector2(velocity.x, velocity.z).length() * delta
	var longueur: float = LONGUEUR_D_UN_PAS_EN_SPRINT if est_en_sprint else LONGUEUR_D_UN_PAS
	if _distance_depuis_le_pas >= longueur:
		_distance_depuis_le_pas = 0.0
		Sons.jouer("pas", null, VOLUME_DES_PAS)


## La direction dans laquelle le héros regarde (vers l'avant du modèle).
func direction_regard() -> Vector3:
	return -_modele.global_basis.z


## Vrai si le héros peut lancer quelque chose (ni tombé, ni sonné, ni en esquive,
## ni le bras à bout).
func peut_agir() -> bool:
	return not est_mort and not est_en_esquive and _temps_sonne <= 0.0 \
			and not _combat.fatigue_bouclier.est_ouvert


## La caméra du joueur, derrière le héros.
func camera() -> Camera3D:
	return _camera


## Là où il va s'arrêter s'il est en train de reculer sous un coup (sans compter les murs).
func arret_prevu() -> Vector3:
	return global_position + _recul * _recul.length() / (2.0 * FREINAGE_RECUL) * PART_DU_RECUL_PARCOURUE


## L'ennemi que le héros cible, ou `null`.
func cible_verrouillee() -> Ennemi:
	return _ciblage.cible


## Le milieu du corps de l'ennemi ciblé (à n'appeler que s'il y en a un).
func point_de_la_cible() -> Vector3:
	return _ciblage.point_vise()


## Le nœud qui donne les coups du héros (c'est lui, « l'attaquant » des fiches de coup).
func combat() -> CombatHeros:
	return _combat


## Le nœud qui garde le pouvoir du fruit mangé.
func pouvoirs() -> PouvoirsHeros:
	return _pouvoirs


## Le héros mange un fruit de pouvoir.
func manger_un_fruit(nom: String) -> void:
	_arreter_la_potion()
	_pouvoirs.manger(nom)
	_combat.annuler_attaque()
	_animation.jouer_manger()


## Le geste de la main quand il lance un pouvoir.
func jouer_le_geste_du_sort() -> void:
	_arreter_la_potion()
	_combat.annuler_attaque()
	_animation.jouer_sort()


## Le héros arme une percée, tourné vers `direction` : il plie les jambes sur
## place, puis tend l'épée droit devant pendant `duree_elan` secondes. L'élan
## lui-même est lancé ensuite, avec `etre_tire_vers` (voir `fruit_braise.gd`).
func armer_une_percee(direction: Vector3, duree_elan: float) -> void:
	etre_tire_vers(global_position, AnimationHeros.DUREE_POUR_ARMER_LA_PERCEE)
	_angle_modele = atan2(-direction.x, -direction.z)
	_modele.rotation.y = _angle_modele
	_animation.jouer_percee(duree_elan)


## Pose le héros ailleurs d'un seul coup (Pas du seuil), tourné vers `regard`.
## Rien ne peut le toucher pendant un court instant.
func teleporter(position_d_arrivee: Vector3, regard: Vector3) -> void:
	global_position = position_d_arrivee
	velocity = Vector3.ZERO
	_recul = Vector3.ZERO
	if not regard.is_zero_approx():
		_angle_modele = atan2(-regard.x, -regard.z)
		_modele.rotation.y = _angle_modele
		if _ciblage.cible == null:
			_angle_horizontal = _angle_modele
	est_intouchable = true
	_temps_intouchable = maxf(_temps_intouchable, INTOUCHABLE_APRES_TELEPORTATION)


## Le héros est tiré jusqu'à `point` en `duree` secondes (la liane du Fruit
## de Ronce, accrochée à une bête trop lourde pour bouger). Rien ne le touche
## pendant le trajet.
func etre_tire_vers(point: Vector3, duree: float) -> void:
	_arreter_la_potion()
	var trajet: Vector3 = point - global_position
	trajet.y = 0.0
	_vitesse_traction = trajet / duree
	_temps_traction = duree
	_combat.annuler_attaque()
	est_intouchable = true
	_temps_intouchable = maxf(_temps_intouchable, duree + 0.1)
	if not trajet.is_zero_approx():
		_angle_modele = atan2(-trajet.x, -trajet.z)
		_modele.rotation.y = _angle_modele


## Une cinématique prend la main : le héros s'arrête, rien ne le touche, il
## ne lit plus les commandes. La cinématique le déplace elle-même
## (`global_position`), tourne son corps (`tourner_le_corps`) et la caméra
## (`regarder_vers`). `emporte` : il n'a plus pied, bras et jambes ballants.
func commencer_cinematique(emporte: bool = false) -> void:
	immobiliser()
	est_en_cinematique = true
	est_intouchable = true
	if emporte:
		_animation.jouer_emporte()
	else:
		_animation.jouer_immobile()   # il s'arrête net : plus de course sur place


## Pendant la cinématique : il résiste, penché en avant, à ce qui le tire.
func resister() -> void:
	_animation.jouer_resiste()


## Le héros perd pied pendant la cinématique (le portail le soulève).
func etre_emporte() -> void:
	_animation.jouer_emporte()


## Le héros reprend la main. Il retombe normalement s'il est en l'air.
func finir_cinematique() -> void:
	est_en_cinematique = false
	est_intouchable = false
	velocity = Vector3.ZERO
	_modele.rotation = Vector3(0.0, _angle_modele, 0.0)
	_animation.reprendre()


## Pendant une cinématique : tourne le corps du héros (en radians, autour
## des axes X, Y, Z), par exemple pour le faire tournoyer.
func tourner_le_corps(rotation_du_corps: Vector3) -> void:
	_modele.rotation = rotation_du_corps
	_angle_modele = rotation_du_corps.y


## Pendant une cinématique : la caméra se tourne vers `point`. `part` : de
## combien elle s'en rapproche à cette image (1 = d'un coup).
func regarder_vers(point: Vector3, part: float) -> void:
	var vers_point: Vector3 = point - _pivot_camera.global_position
	if Vector2(vers_point.x, vers_point.z).length() < 0.3:
		return
	_angle_horizontal = lerp_angle(_angle_horizontal, atan2(-vers_point.x, -vers_point.z), part)


## Un coup arrive sur le héros. Trois cas, dans cet ordre :
##   1. il est en garde et le coup vient de face : c'est un contre, l'attaquant le paie ;
##   2. il est intouchable (esquive, ou déjà blessé il y a un instant) : rien ;
##   3. son bouclier est levé et le coup vient de face : le bouclier l'arrête ;
##   4. sinon, il est blessé.
## Répond vrai si ce coup a fait tomber le héros à 0 PV.
func recevoir_coup(coup: Coup) -> bool:
	if est_mort:
		return false
	if _combat.est_en_garde and not coup.est_imparable and _vient_de_face(coup, FACE_DE_LA_PARADE):
		_combat.reussir_contre(coup)
		return false
	if est_intouchable:
		if _temps_esquive_parfaite_possible > 0.0 and _recharge_esquive_parfaite <= 0.0:
			_reussir_esquive_parfaite()
		return false
	if _combat.leve_le_bouclier and not coup.est_imparable and _vient_de_face(coup, FACE_DU_BOUCLIER):
		return _arreter_au_bouclier(coup)

	coup.a_contourne_le_bouclier = _combat.leve_le_bouclier and not coup.est_imparable
	coup.est_venu_bras_a_bout = _combat.fatigue_bouclier.est_ouvert and not coup.est_imparable
	if multiplicateur_degats_recus != 1.0:
		coup.degats = maxi(1, roundi(coup.degats * multiplicateur_degats_recus))
	est_intouchable = true
	_temps_intouchable = DUREE_INTOUCHABLE_BLESSE
	_temps_blesse = DUREE_INTOUCHABLE_BLESSE
	_combat.annuler_attaque()
	_arreter_la_potion()
	if coup.degats >= DEGATS_COUP_LOURD or coup.est_imparable:
		# Un coup lourd : il fait face à celui qui frappe et part à la renverse.
		# C'est le geste qui le fait reculer, pas une glissade.
		_temps_sonne = DUREE_SONNE
		_temps_intouchable = DUREE_SONNE + INTOUCHABLE_APRES_ETRE_SONNE
		_temps_blesse = 0.0  # Il ne clignote pas : on doit le voir tomber.
		_recul = Vector3.ZERO
		if not coup.direction.is_zero_approx():
			_angle_modele = atan2(coup.direction.x, coup.direction.z)
			_modele.rotation.y = _angle_modele
		Rythme.secouer(SECOUSSE_COUP_LOURD)
		_animation.jouer_projete()
	else:
		_recul = coup.direction * coup.force_recul
		Rythme.secouer(SECOUSSE_BLESSE)
		_animation.jouer_touche(coup.degats >= DEGATS_COUP_SEC)
		_animation.encaisser(coup.direction, 1.4 if coup.degats >= DEGATS_COUP_SEC else 1.0)
	return _perdre_de_la_vie(coup)


# Le bouclier encaisse : pas de blessure, mais le choc fait reculer et fatigue le
# bras. S'il cède, une partie de ce coup-là passe, puis le héros reste ouvert.
# Répond vrai s'il en tombe.
func _arreter_au_bouclier(coup: Coup) -> bool:
	_recul = coup.direction * coup.force_recul * RECUL_SUR_LE_BOUCLIER
	var fatigue: FatigueBouclier = _combat.fatigue_bouclier
	if not _combat.bouclier_impose and fatigue.arreter_un_coup(coup.degats):
		_recul = coup.direction * maxf(coup.force_recul, RECUL_BRAS_QUI_CEDE)
		_arreter_la_potion()
		_combat.annuler_attaque()
		Rythme.secouer(SECOUSSE_BLESSE)
		Sons.jouer("bouclier_cede")
		_animation.jouer_bras_qui_cede()
		_animation.encaisser(coup.direction, 1.4)
		GelDeCoup.figer([self, coup.attaquant] if coup.attaquant is Ennemi else [self], ARRET_BRAS_QUI_CEDE)
		coup.degats = maxi(1, roundi(coup.degats * multiplicateur_degats_recus * PART_QUI_PASSE))
		coup.est_venu_bras_a_bout = true
		return _perdre_de_la_vie(coup)
	Rythme.secouer(SECOUSSE_BLESSE * 0.5)
	Sons.jouer("bouclier_fatigue" if fatigue.est_presque_a_bout else "bouclier")
	_animation.jouer_choc_sur_le_bouclier(coup.degats / float(DEGATS_COUP_SEC))
	_animation.encaisser(coup.direction, 0.6 * minf(1.0, coup.degats / float(DEGATS_COUP_SEC)))
	return false


# Répond vrai s'il en tombe.
func _perdre_de_la_vie(coup: Coup) -> bool:
	points_de_vie = maxi(0, points_de_vie - coup.degats)
	Evenements.heros_vie_changee.emit(points_de_vie, points_de_vie_max)
	Evenements.heros_blesse.emit(coup)
	if points_de_vie == 0:
		_tomber()
		return true
	return false


## Rend des points de vie (potion, pomme, niveau gagné...), sans dépasser le maximum.
func soigner(quantite: int) -> void:
	if est_mort:
		return
	points_de_vie = mini(points_de_vie_max, points_de_vie + quantite)
	Evenements.heros_vie_changee.emit(points_de_vie, points_de_vie_max)


## Arrête tout mouvement (changement de zone, cinématique...).
func immobiliser() -> void:
	_arreter_la_potion()
	velocity = Vector3.ZERO
	_recul = Vector3.ZERO
	_combat.annuler_attaque()
	_combat.fatigue_bouclier.oublier()
	est_en_esquive = false
	est_intouchable = false
	_temps_esquive = 0.0
	_temps_intouchable = 0.0
	_temps_sonne = 0.0
	_animation.jouer_repos()


# --- Chute et renaissance --------------------------------------------------

func _tomber() -> void:
	_arreter_la_potion()
	est_mort = true
	est_intouchable = true
	_combat.annuler_attaque()
	_temps_blesse = 0.0  # Il ne clignote plus : on doit le voir tomber.
	Rythme.ralentir(RALENTI_MORT)
	_animation.jouer_ko()
	Evenements.heros_mort.emit()
	if renait_tout_seul:
		# `true` en dernier : ce chrono ignore le ralenti, il dure 2,5 vraies secondes.
		get_tree().create_timer(DELAI_RENAISSANCE, true, false, true).timeout.connect(renaitre)


## Il revient avec toute sa vie. `est_debout` : tout de suite debout (il recommence
## à la porte d'une salle) ; sinon, il se relève là où il est tombé.
func renaitre(est_debout: bool = false) -> void:
	est_mort = false
	points_de_vie = points_de_vie_max
	if est_debout:
		_animation.reprendre()
		immobiliser()
		_oublier_les_demandes()
	else:
		_animation.jouer_releve()
	_temps_intouchable = INTOUCHABLE_APRES_RENAISSANCE
	est_intouchable = true
	Evenements.heros_vie_changee.emit(points_de_vie, points_de_vie_max)
	Evenements.heros_renait.emit()


# Un appui donné pendant sa chute ne doit rien faire une fois debout : Espace
# passe le ralenti, et c'est aussi la touche du saut.
func _oublier_les_demandes() -> void:
	_temps_depuis_demande_saut = 999.0
	_temps_depuis_demande_potion = 999.0
	_esquive_demandee = false
	_est_appui_clavier_court = false


# --- Déplacement -----------------------------------------------------------

# La direction voulue sur le sol, par rapport à la caméra (Z = avant, etc.).
func _lire_direction() -> Vector3:
	var commande: Vector2 = Input.get_vector(
			"bouger_gauche", "bouger_droite", "bouger_avant", "bouger_arriere")
	var tourne: Basis = Basis(Vector3.UP, _angle_horizontal)
	return tourne * Vector3(commande.x, 0.0, commande.y)


func _deplacer_au_sol(direction: Vector3, delta: float) -> void:
	var a_le_bras_a_bout: bool = _combat.fatigue_bouclier.est_ouvert
	est_en_sprint = _veut_sprinter() and not direction.is_zero_approx() \
			and not _arc.vise and not est_en_train_de_boire() and not a_le_bras_a_bout
	var vitesse: float = VITESSE_SPRINT if est_en_sprint else VITESSE_MARCHE
	# Le héros ralentit pendant un coup (45 %) et pendant la garde (30 %).
	vitesse *= multiplicateur_vitesse * _combat.facteur_vitesse()
	if est_en_train_de_boire():
		vitesse *= VITESSE_EN_BUVANT
	if a_le_bras_a_bout:
		vitesse *= VITESSE_BRAS_A_BOUT

	var acceleration: float = ACCELERATION_SOL if is_on_floor() else ACCELERATION_AIR
	# Le recul d'un coup reçu s'ajoute, puis s'éteint peu à peu.
	var cible: Vector3 = direction * vitesse + _recul
	_recul = _recul.move_toward(Vector3.ZERO, FREINAGE_RECUL * delta)
	velocity.x = move_toward(velocity.x, cible.x, acceleration * delta)
	velocity.z = move_toward(velocity.z, cible.z, acceleration * delta)


func _veut_sprinter() -> bool:
	if not Input.is_action_pressed("sprinter"):
		return false
	# Pas de sprint tant qu'on hésite avec une esquive au clavier.
	return not _est_appui_clavier_court


func _appliquer_gravite_et_saut(delta: float) -> void:
	if is_on_floor():
		_temps_depuis_sol = 0.0
		if velocity.y < 0.0:
			velocity.y = 0.0
	else:
		_temps_depuis_sol += delta
		velocity.y -= GRAVITE * delta

	var peut_sauter: bool = _temps_depuis_sol <= DELAI_BORD
	var a_demande: bool = _temps_depuis_demande_saut <= DELAI_ANTICIPATION
	if peut_sauter and a_demande and not est_en_esquive and not est_mort:
		velocity.y = VITESSE_SAUT
		_arreter_la_potion()
		_temps_depuis_sol = DELAI_BORD + 1.0  # Pas de double saut.
		_temps_depuis_demande_saut = 999.0

	# Lâcher le bouton tôt = saut plus court.
	if velocity.y > 0.0 and not Input.is_action_pressed("sauter"):
		velocity.y -= GRAVITE * 0.8 * delta


# --- Esquive ---------------------------------------------------------------

func _essayer_esquiver(direction: Vector3) -> void:
	if _temps_recharge > 0.0 or est_en_esquive:
		return
	# Dans la direction du déplacement, sinon droit devant.
	_direction_esquive = direction if not direction.is_zero_approx() else direction_regard()
	_direction_esquive.y = 0.0
	_direction_esquive = _direction_esquive.normalized()
	_geste_esquive = _choisir_l_esquive()
	var est_une_roulade: bool = _geste_esquive == AnimationHeros.ROULADE
	est_en_esquive = true
	est_intouchable = true
	_arreter_la_potion()
	_combat.annuler_attaque()  # L'esquive annule le coup en cours.
	_duree_esquive = DUREE_ESQUIVE if est_une_roulade else DUREE_PAS_D_ESQUIVE
	_temps_esquive = _duree_esquive
	var duree_intouchable: float = DUREE_INTOUCHABLE if est_une_roulade else DUREE_INTOUCHABLE_DU_PAS
	_temps_intouchable = maxf(_temps_intouchable, duree_intouchable)
	_temps_esquive_parfaite_possible = duree_intouchable
	_temps_recharge = RECHARGE_ESQUIVE if est_une_roulade else RECHARGE_PAS_D_ESQUIVE
	_animation.jouer_esquive(_geste_esquive, _duree_esquive)
	Sons.jouer("esquive")
	esquive_commencee.emit()


# Sans cible, ou vers la cible : une roulade. Sinon, un pas sur le côté ou en
# arrière, sans quitter l'ennemi des yeux.
func _choisir_l_esquive() -> StringName:
	if _ciblage.cible == null:
		return AnimationHeros.ROULADE
	var vers_cible: Vector3 = _ciblage.point_vise() - global_position
	vers_cible.y = 0.0
	if vers_cible.is_zero_approx():
		return AnimationHeros.ROULADE
	vers_cible = vers_cible.normalized()
	var vers_l_avant: float = _direction_esquive.dot(vers_cible)
	if vers_l_avant > ROULADE_VERS_L_AVANT:
		return AnimationHeros.ROULADE
	var vers_la_droite: float = _direction_esquive.dot(vers_cible.cross(Vector3.UP))
	if absf(vers_la_droite) < -vers_l_avant:
		return AnimationHeros.PAS_ARRIERE
	return AnimationHeros.PAS_DROITE if vers_la_droite > 0.0 else AnimationHeros.PAS_GAUCHE


# Le héros avance comme son geste : vite au milieu, presque plus à la fin.
func _vitesse_de_l_esquive(delta: float) -> float:
	var fait: float = _duree_esquive - _temps_esquive
	var allonge: float = ALLONGE_ROULADE if _geste_esquive == AnimationHeros.ROULADE else ALLONGE_PAS
	return AnimationHeros.avance_de_l_esquive(_geste_esquive, fait - delta, fait) / delta \
			* allonge * multiplicateur_esquive


# --- Potion ----------------------------------------------------------------

## Vrai du moment où il sort la fiole jusqu'à la dernière gorgée.
func est_en_train_de_boire() -> bool:
	return _temps_potion >= 0.0 and _temps_potion < POTION_PEUT_FRAPPER


## Vrai tant qu'il tient la fiole : sa main gauche est prise.
func a_la_fiole_en_main() -> bool:
	return _temps_potion >= 0.0 and _temps_potion < AnimationHeros.POTION_FIOLE_RANGEE


func _s_occuper_de_la_potion(delta: float) -> void:
	_temps_depuis_demande_potion += delta
	if _temps_potion < 0.0:
		var est_libre: bool = peut_agir() and is_on_floor() and not _combat.est_en_attaque \
				and not _combat.leve_le_bouclier and not _arc.vise
		if _temps_depuis_demande_potion <= DELAI_MEMOIRE_POTION and est_libre \
				and Partie.peut_boire_une_potion():
			_temps_depuis_demande_potion = 999.0
			_temps_potion = 0.0
			_animation.jouer_potion()
		return
	# Lever le bouclier ou refrapper coupe la fin du geste.
	if _combat.leve_le_bouclier or _combat.est_en_attaque:
		_arreter_la_potion()
		return
	var avant: float = _temps_potion
	_temps_potion += delta
	if avant < POTION_MOMENT_DU_SOIN and _temps_potion >= POTION_MOMENT_DU_SOIN \
			and Partie.boire_une_potion():
		Sons.jouer("potion")
		OndeAuSol.lancer(get_parent(), global_position, COULEUR_POTION, 2.4, 0.7)
	if _temps_potion >= DUREE_POTION:
		_temps_potion = -1.0


# Il s'arrête de boire. Avant la première gorgée, la potion n'est pas perdue.
func _arreter_la_potion() -> void:
	_temps_depuis_demande_potion = 999.0
	if _temps_potion < 0.0:
		return
	_temps_potion = -1.0
	_animation.arreter_la_potion()


func _mettre_a_jour_chronos(delta: float) -> void:
	_temps_depuis_demande_saut += delta
	_temps_recharge = maxf(0.0, _temps_recharge - delta)
	_temps_blesse = maxf(0.0, _temps_blesse - delta)
	_temps_sonne = maxf(0.0, _temps_sonne - delta)
	_temps_esquive_parfaite_possible = maxf(0.0, _temps_esquive_parfaite_possible - delta)
	_recharge_esquive_parfaite = maxf(0.0, _recharge_esquive_parfaite - delta)

	if _est_appui_clavier_court:
		_duree_appui_clavier += delta
		if _duree_appui_clavier >= DELAI_SPRINT:
			_est_appui_clavier_court = false  # Appui long : c'est un sprint.

	if _temps_esquive > 0.0:
		_temps_esquive -= delta
		if _temps_esquive <= 0.0:
			est_en_esquive = false
	if _temps_intouchable > 0.0:
		_temps_intouchable -= delta
		if _temps_intouchable <= 0.0:
			est_intouchable = false


# Le pas que le geste en cours fait faire au héros. On ne marche pas dans une
# créature : si elle est juste devant, le héros reste sur place.
func _avancee_du_geste() -> Vector3:
	var avancee: Vector3 = _animation.prendre_deplacement()
	if avancee.is_zero_approx():
		return Vector3.ZERO
	if _temps_sonne > 0.0:
		return avancee  # Il part à la renverse : rien devant ne le retient.
	var genants: Array[Node3D] = ZonesTouche.cercle(get_world_3d(),
			global_position + avancee, DISTANCE_SANS_AVANCER, ZonesTouche.MASQUE_ENNEMIS)
	return Vector3.ZERO if not genants.is_empty() else avancee


# --- Modèle et caméra ------------------------------------------------------

func _mettre_a_jour_modele(direction: Vector3, delta: float) -> void:
	var regard: Vector3 = direction
	if est_en_esquive:
		# Un pas d'esquive garde l'ennemi en face ; une roulade part droit devant.
		regard = _direction_esquive if _geste_esquive == AnimationHeros.ROULADE else Vector3.ZERO
	# À l'arrêt, le héros fait face à l'ennemi qu'il cible.
	if regard.is_zero_approx() and _ciblage.cible != null and not est_mort and _temps_sonne <= 0.0:
		regard = _ciblage.point_vise() - global_position
		regard.y = 0.0
	# S'il vise à l'arc, il fait face à ce qu'il vise, même en marchant.
	var vitesse_rotation: float = VITESSE_ROTATION_ESQUIVE if est_en_esquive else VITESSE_ROTATION_MODELE
	if _arc.vise:
		regard = _arc.direction_de_visee()
		vitesse_rotation = VITESSE_ROTATION_ARC
	# Pendant un coup ou une percée, le héros garde la direction de sa frappe.
	if not regard.is_zero_approx() and not _combat.est_en_attaque and not _animation.est_en_percee():
		var angle_voulu: float = atan2(-regard.x, -regard.z)
		_angle_modele = lerp_angle(_angle_modele, angle_voulu, minf(1.0, vitesse_rotation * delta))
		_modele.rotation.y = _angle_modele

	# Les animations : le héros dit ce qu'il fait, l'arbre d'animation choisit le geste.
	_animation.montrer_la_fatigue(_combat.fatigue_bouclier)
	_animation.mettre_a_jour(Vector2(velocity.x, velocity.z).length(), is_on_floor(),
			est_en_sprint, _combat.leve_le_bouclier, _combat.arme.nom == CombatHeros.NOM_DE_L_EPEE)


func _tourner_camera(delta_horizontal: float, delta_vertical: float) -> void:
	if _ciblage.cible != null and not _arc.vise:
		return  # Pendant le ciblage, c'est la cible qui commande la caméra.
	_angle_horizontal = wrapf(_angle_horizontal + delta_horizontal, -PI, PI)
	_angle_vertical = clampf(_angle_vertical + delta_vertical, ANGLE_CAMERA_MIN, ANGLE_CAMERA_MAX)


func _tourner_camera_manette(delta: float) -> void:
	var commande: Vector2 = Input.get_vector(
			"regarder_gauche", "regarder_droite", "regarder_bas", "regarder_haut")
	if commande.is_zero_approx():
		return
	_tourner_camera(-commande.x * VITESSE_CAMERA_MANETTE * delta, commande.y * VITESSE_CAMERA_MANETTE * delta)


# Pendant le ciblage : la caméra se tourne peu à peu vers la cible, et le
# combat sait vers qui envoyer les coups.
func _suivre_la_cible(delta: float) -> void:
	_combat.cible_verrouillee = _ciblage.cible
	if _ciblage.cible == null or not _arc.vise:
		_ennemi_vise = null
	if _ciblage.cible == null:
		return
	if _arc.vise:
		_suivre_en_visant(delta)
		return
	var vers_cible: Vector3 = _ciblage.point_vise() - _pivot_camera.global_position
	var a_plat: float = Vector2(vers_cible.x, vers_cible.z).length()
	if a_plat < 0.3:
		return  # Collé à la cible : on ne tourne pas dans tous les sens.
	var part: float = minf(1.0, VITESSE_CAMERA_CIBLAGE * delta)
	_angle_horizontal = lerp_angle(_angle_horizontal, atan2(-vers_cible.x, -vers_cible.z), part)
	# Une cible plus haute ou plus basse que le héros : la caméra penche un peu.
	# (Seulement un peu : tout près de la cible, elle ne doit pas plonger.)
	var angle_voulu: float = ANGLE_CAMERA_CIBLAGE \
			+ clampf(atan2(vers_cible.y, a_plat) * 0.4, -PENTE_CAMERA_CIBLAGE, PENTE_CAMERA_CIBLAGE)
	_angle_vertical = lerpf(_angle_vertical,
			clampf(angle_voulu, ANGLE_CAMERA_MIN, ANGLE_CAMERA_MAX), part)


# À l'arc, sur un ennemi ciblé : la caméra met le viseur sur lui, puis elle
# tourne en même temps que lui. Le joueur garde la main : il monte le viseur
# pour la chute de la flèche, et le met devant l'ennemi s'il court.
func _suivre_en_visant(delta: float) -> void:
	var point: Vector3 = _ciblage.point_vise()
	var vers: Vector3 = point - _pivot_camera.global_position
	var a_plat: float = Vector2(vers.x, vers.z).length()
	if a_plat < 0.3:
		return
	var angles := Vector2(atan2(-vers.x, -vers.z), atan2(vers.y, a_plat))
	if _ennemi_vise != _ciblage.cible:
		_ennemi_vise = _ciblage.cible
		_temps_de_cadrage = DUREE_POUR_CADRER_A_L_ARC
		_angles_vers_la_cible = angles
	var tourne: Vector2 = Vector2(wrapf(angles.x - _angles_vers_la_cible.x, -PI, PI),
			angles.y - _angles_vers_la_cible.y)
	_angles_vers_la_cible = angles
	if _temps_de_cadrage > 0.0:
		_temps_de_cadrage -= delta
		# L'écart entre le milieu de l'écran et la cible, vu de la caméra.
		var milieu: Vector2 = get_viewport().get_visible_rect().size * 0.5
		var vu: Vector3 = _camera.global_basis.inverse() * (point - _camera.project_ray_origin(milieu))
		if vu.z < 0.0:
			tourne += Vector2(-atan2(vu.x, -vu.z), atan2(vu.y, -vu.z)) \
					* minf(1.0, VITESSE_POUR_CADRER_A_L_ARC * delta)
	_tourner_camera(tourne.x, tourne.y)


func _mettre_a_jour_camera() -> void:
	_pivot_camera.global_rotation = Vector3(_angle_vertical, _angle_horizontal, 0.0)


# --- Combat ----------------------------------------------------------------

# Un coup part : le héros se tourne d'un seul coup vers sa cible.
func _on_combat_attaque_commencee(direction: Vector3) -> void:
	_angle_modele = atan2(-direction.x, -direction.z)
	_modele.rotation.y = _angle_modele
	_animation.jouer_attaque(_combat.coup_en_cours(), _combat.longueur_du_pas())
	Sons.jouer("poing" if _combat.arme.nom == "Poings" else "epee")


# On montre seulement le modèle de l'arme en main.
func _on_combat_arme_changee(arme: Arme) -> void:
	# L'épée, elle, est montrée par `animation_heros.gd` : elle passe du
	# fourreau à la main pendant le geste.
	for modele_arme: Node3D in _modeles_armes:
		modele_arme.visible = modele_arme.name == arme.nom


# Esquiver pile au moment où un coup arrive : le temps ralentit.
func _reussir_esquive_parfaite() -> void:
	_recharge_esquive_parfaite = RECHARGE_ESQUIVE_PARFAITE
	Rythme.ralentir(RALENTI_ESQUIVE_PARFAITE)
	Rythme.zoomer(ZOOM_ESQUIVE_PARFAITE)
	Evenements.esquive_parfaite.emit()


# --- Changement de zone ----------------------------------------------------

func _on_zone_changee(_zone: Node3D) -> void:
	# La scène principale pose le héros sur DepartHeros juste après cette
	# annonce : on attend la fin de l'image pour lire sa nouvelle orientation.
	_reprendre_orientation.call_deferred()
	_se_cacher_des_seuils()


# Pendant l'image où la zone change, la physique croit encore le héros à son
# ancienne place : un héros tombé au milieu d'une salle la refermerait aussitôt.
# Les zones invisibles (seuils, portails) ne le voient donc qu'un instant plus tard.
func _se_cacher_des_seuils() -> void:
	collision_layer = 0
	for i: int in IMAGES_CACHE_DES_SEUILS:
		await get_tree().physics_frame
	collision_layer = COUCHE_DU_HEROS


# Le point de départ dit où le héros regarde : la caméra se place derrière.
func _reprendre_orientation() -> void:
	immobiliser()
	_angle_horizontal = global_rotation.y
	_angle_modele = global_rotation.y
	global_basis = Basis.IDENTITY
	_modele.rotation.y = _angle_modele
	_angle_vertical = ANGLE_CAMERA_DEPART


# Vrai si le coup arrive par-devant (`seuil` : 0 = toute la moitié avant,
# plus grand = plus étroit). Un coup sans direction compte comme de face.
func _vient_de_face(coup: Coup, seuil: float) -> bool:
	if coup.direction.is_zero_approx():
		return true
	return direction_regard().dot(coup.direction) < -seuil

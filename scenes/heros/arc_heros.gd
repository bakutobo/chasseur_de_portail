extends Node3D
class_name ArcHeros
## ArcHeros : le tir à l'arc du héros.
##
## Ce nœud est accroché sous `Heros/Modele`, à côté de `Combat`. `Combat` sait
## quelle arme est en main ; quand c'est l'arc, c'est ce nœud qui tire.
##
## Comment se passe UN tir :
##   1. ENCOCHE : le joueur appuie sur `attaquer`. Le héros se met de profil,
##      prend une flèche au carquois et la pose sur la corde ;
##   2. BANDE : tant que le bouton reste enfoncé, il tire la corde (`tension`
##      monte de 0 à 1). La caméra se rapproche, le héros marche lentement ;
##   3. le joueur relâche : la flèche part. Plus l'arc est bandé, plus elle va
##      vite, loin, et plus elle fait mal ;
##   4. RELACHE : la corde vibre, puis il peut tirer de nouveau.
## Un clic rapide tire quand même, dès que la corde est un peu tendue.
## Esquiver, lever le bouclier ou être touché annule le tir (`annuler`).
##
## VISER : la flèche part vers le viseur, puis elle retombe. Rien ne corrige le
## tir : le joueur vise au-dessus de l'ennemi, et devant lui s'il bouge. Une
## courbe en couleur montre le chemin de la flèche et l'endroit où elle arrive
## (`courbe_prevue`, `ui/viseur_arc/`).
##
## LE BON MOMENT : lâcher juste quand l'arc arrive à fond, c'est un tir parfait
## (plus de dégâts). Garder l'arc bandé trop longtemps fait trembler le bras.
##
## La pose du corps est dans `geste_de_l_arc.gd`, la flèche dans `fleche.gd`,
## et le nombre de flèches dans `Partie`.

enum Etat { REPOS, ENCOCHE, BANDE, RELACHE }

const MODELE_ARC: PackedScene = preload("res://assets/modeles/arc/arc.glb")
const MODELE_FLECHE: PackedScene = preload("res://assets/modeles/arc/fleche.glb")
const MODELE_CARQUOIS: PackedScene = preload("res://assets/modeles/arc/carquois.glb")
const SCENE_IMPACT: PackedScene = preload("res://scenes/effets/impact/impact.tscn")
## Le nom de l'arme dans `armes.gd`.
const NOM_DE_L_ARC: String = "Arc"

# --- Les réglages du tir ---
const DUREE_SORTIR: float = 0.7
## Pour laisser la place au bouclier, il le range bien plus vite.
const DUREE_RANGER: float = 0.4
const DUREE_ENCOCHER: float = 0.45
const DUREE_BANDER: float = 0.75
const DUREE_RELACHER: float = 0.35
## Un clic rapide : la flèche part dès que la corde est tendue à ce point.
const TENSION_MINIMALE: float = 0.25
## Au-dessus, le coup compte : la créature sursaute. En dessous, elle continue.
const TENSION_QUI_FAIT_REAGIR: float = 0.5
## En mètres par seconde. Moins vite = une courbe plus haute (voir aussi
## `Fleche.GRAVITE`).
const VITESSE_FAIBLE: float = 14.0
const VITESSE_FORTE: float = 32.0
const DEGATS_FAIBLES: float = 1.0
const DEGATS_FORTS: float = 5.0
## Une flèche dans la tête fait ce multiple de dégâts (et pas de hasard).
const MULTIPLICATEUR_TETE: float = 2.5
## Le tir parfait : le temps pour lâcher, et ce qu'il fait gagner.
const DUREE_DU_MOMENT_PARFAIT: float = 0.22
const MULTIPLICATEUR_PARFAIT: float = 1.3
## Arc bandé à fond, le bras tient ce temps sans trembler, puis il tremble de
## plus en plus pendant ce temps-là.
const DUREE_SANS_FATIGUE: float = 2.0
const DUREE_POUR_TREMBLER: float = 2.5
const TREMBLEMENT_MAX: float = deg_to_rad(2.2)
const FORCE_RECUL: float = 3.0
const ARRET_IMAGE: float = 0.05
const ARRET_IMAGE_TETE: float = 0.1
const PORTEE_DU_REGARD: float = 60.0
## Un ennemi compte comme visé s'il est à moins de cet angle du viseur.
const ECART_POUR_VISER_UN_ENNEMI: float = deg_to_rad(6.0)
## La courbe dessinée à l'écran : où elle commence, et l'espace entre deux
## de ses points (en mètres).
const DEBUT_DE_LA_COURBE: float = 0.4
const ESPACE_DES_POINTS: float = 0.2
const HAUTEUR_DE_L_ARC: float = 1.5
## Pour une courbe fluide : la vitesse à laquelle la visée suit les
## changements (l'arc qui bouge avec la respiration, l'ennemi visé qui change).
const DOUCEUR_DE_L_ARC: float = 9.0
const DOUCEUR_DE_LA_DISTANCE: float = 12.0
const PRIORITE_APRES_LA_CAMERA: int = 100
## Une créature aussi près, devant lui : il tire sur elle sans viser. (De si
## près, la caméra regarde par-dessus elle.)
const DISTANCE_A_BOUT_PORTANT: float = 2.4
const OUVERTURE_A_BOUT_PORTANT: float = 0.6
const HAUTEUR_DE_LA_POITRINE: float = 1.2
## Pendant qu'il vise : la part de sa vitesse de marche (4,8 m/s).
const VITESSE_EN_VISANT: float = 0.42

# --- Les gestes ---
const VITESSE_POUR_VISER: float = 5.0
const VITESSE_POUR_BAISSER: float = 3.0
const VITESSE_MAIN_DROITE: float = 7.0
const VITESSE_MAIN_DROITE_QUI_REDESCEND: float = 3.5
## Deux tirs de suite : le temps que met la main pour quitter la joue.
const DUREE_CHANGER_DE_GESTE: float = 0.22
const VITESSE_DES_JAMBES: float = 7.0
const VITESSE_D_OUVERTURE: float = 5.0
## La main prend la flèche au carquois à ce moment du geste d'encocher.
const MOMENT_FLECHE_PRISE: float = 0.3
## Les jambes suivent la marche, mais pas plus loin que ça de côté : au-delà,
## le héros marche à reculons.
const MILIEU_DES_JAMBES: float = deg_to_rad(-55.0)
const HAUTEUR_DE_TIR_MAX: float = deg_to_rad(55.0)
## La corde vibre après le tir.
const VIBRATIONS_PAR_SECONDE: float = 16.0
const FORCE_VIBRATION: float = 0.05
const ETINCELLES: int = 4
## Le balancement du carquois (voir `_balancer_le_carquois`).
const LONGUEUR_DU_PENDULE: float = 1.6
const RAIDEUR_DU_CARQUOIS: float = 85.0
const FREIN_DU_CARQUOIS: float = 7.0
const POUSSEE_MAX: float = 40.0
const BALANCEMENT_MAX: float = 0.30
const VITESSE_DE_TELEPORTATION: float = 40.0

var etat: Etat = Etat.REPOS
var tension: float = 0.0
## Vrai tant que le héros est occupé à tirer (caméra, vitesse, direction).
var vise: bool:
	get:
		return etat != Etat.REPOS
## La part de la visée déjà faite, de 0 à 1 (pour la caméra).
var visee: float:
	get:
		return _geste.visee if _geste != null else 0.0

var _geste: GesteDeLArc = null
var _temps: float = 0.0
var _bouton_enfonce: bool = false
var _tir_demande: bool = false
var _vibration: float = 0.0
var _visee_etait_montree: bool = false
# La visée, stabilisée (voir `_stabiliser_la_visee`).
var _est_stabilisee: bool = false
var _depart_depuis_le_heros: Vector3 = Vector3.ZERO
var _distance_visee: float = PORTEE_DU_REGARD

var _arc: Node3D = null
var _maillage_arc: MeshInstance3D = null
var _fleche: Node3D = null
var _carquois: Node3D = null
var _fleches_du_carquois: Node3D = null
var _place_du_carquois: Vector3 = Vector3.ZERO
var _vitesse_du_carquois: Vector3 = Vector3.ZERO
var _elan_du_carquois: Vector2 = Vector2.ZERO

@onready var _heros: Heros = owner as Heros
@onready var _combat: CombatHeros = $"../Combat"
@onready var _animation: AnimationHeros = $"../Animation"
@onready var _armes: Node3D = $"../Visuel/Armes"


func _ready() -> void:
	process_priority = PRIORITE_APRES_LA_CAMERA
	_geste = _animation.geste_de_l_arc
	_arc = MODELE_ARC.instantiate()
	_fleche = MODELE_FLECHE.instantiate()
	_carquois = MODELE_CARQUOIS.instantiate()
	for objet: Node3D in [_arc, _fleche, _carquois]:
		objet.visible = false
	_armes.add_child(_arc)
	_armes.add_child(_fleche)
	_armes.add_child(_carquois)
	_maillage_arc = _arc.find_children("*", "MeshInstance3D", true, false)[0]
	_fleches_du_carquois = _carquois.find_child("Fleches", true, false)
	# L'arc et la flèche suivent les mains, une fois tout le corps en place.
	_geste.get_skeleton().skeleton_updated.connect(_placer_les_modeles)
	Evenements.fleches_changees.connect(_on_fleches_changees)


func _input(evenement: InputEvent) -> void:
	# Un clic qui sert à reprendre la souris ne doit pas tirer.
	if evenement is InputEventMouseButton and evenement.is_pressed() \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if evenement.is_action_pressed("attaquer"):
		_bouton_enfonce = true
		_tir_demande = true
		if _arc_en_main() and Partie.fleches == 0:
			Sons.jouer("refus")
	elif evenement.is_action_released("attaquer"):
		_bouton_enfonce = false


# La courbe est refaite à chaque image, une fois la caméra en place : sinon elle
# avancerait par petits à-coups.
func _process(delta: float) -> void:
	_stabiliser_la_visee(delta)
	_annoncer_la_visee()


func _physics_process(delta: float) -> void:
	if GelDeCoup.est_fige(owner):
		return
	_sortir_ou_ranger(delta)
	if vise and not _peut_tirer():
		annuler()
	_temps += delta
	match etat:
		Etat.REPOS:
			if _tir_demande and _peut_tirer() and _geste.sortie >= 1.0:
				_commencer()
		Etat.ENCOCHE:
			if _temps >= DUREE_ENCOCHER:
				_changer_d_etat(Etat.BANDE)
				Sons.jouer("arc_bander", null, -4.0)
		Etat.BANDE:
			tension = minf(1.0, _temps / DUREE_BANDER)
			if not _bouton_enfonce and tension >= TENSION_MINIMALE:
				_tirer()
		Etat.RELACHE:
			if _temps >= DUREE_RELACHER:
				if (_bouton_enfonce or _tir_demande) and Partie.fleches > 0:
					_commencer()
				else:
					_changer_d_etat(Etat.REPOS)
	# Un clic donné quand il ne peut pas tirer est vite oublié.
	if not _bouton_enfonce and etat == Etat.REPOS:
		_tir_demande = false
	_animer(delta)


## Arrête le tir en cours (esquive, bouclier, coup reçu, autre arme).
func annuler() -> void:
	if etat == Etat.REPOS:
		return
	_changer_d_etat(Etat.REPOS)
	tension = 0.0
	# Il faut appuyer de nouveau pour recommencer.
	_bouton_enfonce = false
	_tir_demande = false


## Vers où le héros doit se tourner pendant qu'il vise (à plat).
func direction_de_visee() -> Vector3:
	var vers: Vector3 = _point_vise() - _heros.global_position
	vers.y = 0.0
	return vers.normalized() if vers.length() > 0.5 else _heros.direction_regard()


# --- Les étapes du tir -------------------------------------------------------

func _arc_en_main() -> bool:
	return _combat.arme != null and _combat.arme.nom == NOM_DE_L_ARC


func _peut_tirer() -> bool:
	return _arc_en_main() and _heros.peut_agir() and not _heros.est_en_cinematique \
			and not _heros.est_en_train_de_boire() \
			and not _combat.leve_le_bouclier and (Partie.fleches > 0 or etat == Etat.RELACHE)


func _commencer() -> void:
	_tir_demande = false
	tension = 0.0
	_changer_d_etat(Etat.ENCOCHE)


func _changer_d_etat(nouvel_etat: Etat) -> void:
	if nouvel_etat == Etat.ENCOCHE and _geste.main_droite > 0.0:
		_geste.repartir_de_la_main()
	etat = nouvel_etat
	_temps = 0.0


func _tirer() -> void:
	var force: float = tension
	var parfait: bool = est_au_moment_parfait()
	var bonus: float = _combat.bonus_prochain_geste * (MULTIPLICATEUR_PARFAIT if parfait else 1.0)
	var depart: Vector3 = _depart_du_tir()
	var direction: Vector3 = _direction_vers(depart, _point_vise())
	var fleche := Fleche.new()
	var monde: Node = Partie.zone_actuelle if Partie.zone_actuelle != null else _heros.get_parent()
	monde.add_child(fleche)
	fleche.creature_touchee.connect(_on_creature_touchee.bind(force, bonus))
	_combat.bonus_prochain_geste = 1.0
	Partie.utiliser_une_fleche()
	# On contrôle depuis l'épaule : une créature collée au héros est touchée aussi.
	var epaule: Vector3 = _heros.global_position + Vector3.UP * (depart.y - _heros.global_position.y)
	fleche.lancer(depart - direction * GesteDeLArc.CORDE_AU_REPOS, direction * vitesse_de_la_fleche(force), _heros, epaule)
	Sons.jouer("arc_tir", null, lerpf(-6.0, 0.0, force))
	if parfait:
		Evenements.tir_parfait.emit()
	_vibration = force
	tension = 0.0
	_changer_d_etat(Etat.RELACHE)


# D'où part la flèche : là où elle est posée contre l'arc. C'est la place
# stabilisée, la même pour la courbe et pour le vrai tir.
func _depart_du_tir() -> Vector3:
	if not _est_stabilisee:
		return _place_de_la_fleche()
	return _heros.global_position + _sens_de_la_camera() * _depart_depuis_le_heros


func _place_de_la_fleche() -> Vector3:
	var arc: Transform3D = _arc.global_transform
	return arc.origin + arc.basis.y.normalized() * GesteDeLArc.FLECHE_SUR_L_ARC.y


func _sens_de_la_camera() -> Basis:
	return Basis(Vector3.UP, _heros.camera().global_rotation.y)


# L'arc bouge un peu avec le corps, et la distance visée saute quand le viseur
# passe d'un ennemi à un mur. On adoucit les deux, sans toucher à la direction :
# la courbe suit la souris tout de suite, mais elle ne tremblote plus.
func _stabiliser_la_visee(delta: float) -> void:
	if not vise:
		_est_stabilisee = false
		return
	var depart: Vector3 = _sens_de_la_camera().inverse() * (_place_de_la_fleche() - _heros.global_position)
	var distance: float = _distance_au_bout_du_viseur()
	if not _est_stabilisee:
		_est_stabilisee = true
		_depart_depuis_le_heros = depart
		_distance_visee = distance
		return
	_depart_depuis_le_heros = _depart_depuis_le_heros.lerp(depart, 1.0 - exp(-DOUCEUR_DE_L_ARC * delta))
	_distance_visee = lerpf(_distance_visee, distance, 1.0 - exp(-DOUCEUR_DE_LA_DISTANCE * delta))


func _direction_vers(depart: Vector3, but: Vector3) -> Vector3:
	var vers: Vector3 = but - depart
	return vers.normalized() if vers.length() > 0.5 else _heros.direction_regard()


# --- La visée ----------------------------------------------------------------

## De combien une flèche est tombée après `distance` mètres (en mètres).
## Elle met temps = distance / vitesse, et tombe de gravité × temps² / 2.
static func chute(distance: float, force: float) -> float:
	var temps: float = distance / vitesse_de_la_fleche(force)
	return Fleche.GRAVITE * temps * temps * 0.5


static func vitesse_de_la_fleche(force: float) -> float:
	return lerpf(VITESSE_FAIBLE, VITESSE_FORTE, force)


## Vrai juste au moment où l'arc arrive à fond : c'est là qu'il faut lâcher.
func est_au_moment_parfait() -> bool:
	return etat == Etat.BANDE and tension >= 1.0 and _temps <= DUREE_BANDER + DUREE_DU_MOMENT_PARFAIT


## De combien le bras tremble (en radians) : zéro, puis de plus en plus.
func tremblement() -> float:
	if etat != Etat.BANDE:
		return 0.0
	var fatigue: float = (_temps - DUREE_BANDER - DUREE_SANS_FATIGUE) / DUREE_POUR_TREMBLER
	return TREMBLEMENT_MAX * clampf(fatigue, 0.0, 1.0)


# Le trait qui part de la caméra et passe par le viseur : { depart, regard }.
# Quand le bras tremble, le viseur bouge, et la flèche part avec lui.
func _trait_du_viseur(camera: Camera3D) -> Dictionary:
	var milieu: Vector2 = get_viewport().get_visible_rect().size * 0.5
	var regard: Vector3 = camera.project_ray_normal(milieu)
	var force: float = tremblement()
	if force > 0.0:
		var cote: float = (sin(_temps * 5.1) + 0.5 * sin(_temps * 11.3)) / 1.5
		var haut: float = (sin(_temps * 6.7) + 0.5 * sin(_temps * 13.1)) / 1.5
		regard = regard.rotated(camera.global_basis.y.normalized(), force * cote)
		regard = regard.rotated(camera.global_basis.x.normalized(), force * haut)
	return {"depart": camera.project_ray_origin(milieu), "regard": regard}


# Le point vers lequel la flèche part. Elle part TOUT DROIT vers lui, puis elle
# retombe : c'est au joueur de viser plus haut.
#
# La caméra est à droite du héros. Pour que la flèche ne passe pas à côté, il
# faut savoir à quelle distance est la cible : c'est celle de l'ennemi qui est
# dans la direction du viseur (même si on vise au-dessus de lui).
func _point_vise() -> Vector3:
	var trait_du_viseur: Dictionary = _trait_du_viseur(_heros.camera())
	var regard: Vector3 = trait_du_viseur["regard"]
	var a_plat: Vector3 = Vector3(regard.x, 0.0, regard.z).normalized()
	var devant: Array[Node3D] = ZonesTouche.cone(get_world_3d(), _heros.global_position, a_plat,
			DISTANCE_A_BOUT_PORTANT, OUVERTURE_A_BOUT_PORTANT, ZonesTouche.MASQUE_ENNEMIS)
	if not devant.is_empty():
		return devant[0].global_position + Vector3.UP * HAUTEUR_DE_LA_POITRINE
	var distance: float = _distance_visee if _est_stabilisee else _distance_au_bout_du_viseur()
	return trait_du_viseur["depart"] + regard * distance


# La distance de ce que le joueur vise, le long du trait du viseur.
func _distance_au_bout_du_viseur() -> float:
	var trait_du_viseur: Dictionary = _trait_du_viseur(_heros.camera())
	var depart: Vector3 = trait_du_viseur["depart"]
	var regard: Vector3 = trait_du_viseur["regard"]
	var a_plat: Vector3 = Vector3(regard.x, 0.0, regard.z).normalized()
	var distance: float = _distance_de_l_ennemi_vise(depart, a_plat) \
			/ maxf(0.2, Vector2(regard.x, regard.z).length())
	# Ce qui est entre la caméra et le héros ne compte pas.
	var recul: float = maxf(0.0, (_heros.global_position + Vector3.UP * 1.4 - depart).dot(regard))
	var question := PhysicsRayQueryParameters3D.create(depart + regard * (recul + 0.4),
			depart + regard * PORTEE_DU_REGARD, Fleche.masque(), [_heros.get_rid()])
	var reponse: Dictionary = get_world_3d().direct_space_state.intersect_ray(question)
	if not reponse.is_empty():
		distance = minf(distance, depart.distance_to(reponse["position"]))
	return distance


# À quelle distance (à plat) est l'ennemi que le joueur vise. On ne regarde que
# la direction : il peut viser bien au-dessus de sa tête.
func _distance_de_l_ennemi_vise(depart: Vector3, a_plat: Vector3) -> float:
	var distance: float = PORTEE_DU_REGARD
	var meilleur_ecart: float = ECART_POUR_VISER_UN_ENNEMI
	for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
		var ennemi: Ennemi = noeud as Ennemi
		if ennemi == null or ennemi.est_mort:
			continue
		var vers: Vector3 = ennemi.global_position - depart
		vers.y = 0.0
		var ecart: float = a_plat.angle_to(vers)
		if ecart < meilleur_ecart and vers.length() < PORTEE_DU_REGARD:
			meilleur_ecart = ecart
			distance = vers.length()
	return distance


func _on_creature_touchee(ennemi: Ennemi, os: String, point: Vector3, direction: Vector3,
		force: float, bonus: float) -> void:
	if ennemi.est_mort:
		return
	var a_la_tete: bool = os.to_lower().contains("head")
	var degats: float = (lerpf(DEGATS_FAIBLES, DEGATS_FORTS, force) + _combat.force - 1) * bonus
	if a_la_tete:
		degats *= MULTIPLICATEUR_TETE
	var fiche := Coup.new()
	fiche.degats = maxi(1, roundi(degats))
	fiche.direction = Vector3(direction.x, 0.0, direction.z).normalized()
	fiche.force_recul = FORCE_RECUL * force
	fiche.est_critique = a_la_tete
	fiche.est_une_fleche = true
	fiche.est_sans_reaction = force < TENSION_QUI_FAIT_REAGIR and not a_la_tete
	fiche.attaquant = _combat
	ennemi.recevoir_coup(fiche)
	Sons.jouer("fleche_armure" if ennemi is Boss or ennemi is GardeMaudite else "fleche_chair", point)
	var impact: Impact = SCENE_IMPACT.instantiate()
	add_child(impact)
	impact.global_position = point
	impact.lancer(CombatHeros.COULEUR_ETINCELLES, ETINCELLES, false)
	if not fiche.est_sans_reaction:
		# Seule la créature se fige : le héros est loin, il continue.
		GelDeCoup.figer([ennemi], ARRET_IMAGE_TETE if a_la_tete else ARRET_IMAGE)
	Evenements.coup_porte.emit(fiche, ennemi)


# --- La pose et les modèles --------------------------------------------------

# L'arc va du dos à la main, ou l'inverse. Il laisse la place au bouclier, et à
# la fiole : le héros boit de la main gauche.
func _sortir_ou_ranger(delta: float) -> void:
	var le_veut: bool = _arc_en_main() and not _combat.leve_le_bouclier and not _heros.est_mort \
			and not _combat.fatigue_bouclier.est_ouvert and not _heros.a_la_fiole_en_main()
	if le_veut and _geste.sortie == 0.0:
		Sons.jouer("arc_sortir")
	_geste.sortie = move_toward(_geste.sortie, 1.0 if le_veut else 0.0,
			delta / (DUREE_SORTIR if le_veut else DUREE_RANGER))


func _animer(delta: float) -> void:
	_geste.visee = move_toward(_geste.visee, 1.0 if vise else 0.0,
			delta * (VITESSE_POUR_VISER if vise else VITESSE_POUR_BAISSER))
	_geste.main_droite = move_toward(_geste.main_droite, 1.0 if vise else 0.0,
			delta * (VITESSE_MAIN_DROITE if vise else VITESSE_MAIN_DROITE_QUI_REDESCEND))
	match etat:
		Etat.ENCOCHE:
			_geste.lacher = 0.0
			_geste.a_la_corde = clampf((_temps / DUREE_ENCOCHER - MOMENT_FLECHE_PRISE)
					/ (1.0 - MOMENT_FLECHE_PRISE), 0.0, 1.0)
		Etat.BANDE:
			_geste.a_la_corde = 1.0
		Etat.RELACHE:
			_geste.lacher = minf(1.0, _temps / (DUREE_RELACHER * 0.3))
	# On tire vite au début, puis de plus en plus dur, comme un vrai arc.
	_geste.tension = sin(tension * PI * 0.5) if etat == Etat.BANDE \
			else (1.0 if etat == Etat.RELACHE else 0.0)
	if etat != Etat.REPOS:
		_geste.tension_de_la_main = _geste.tension
	_geste.ancienne_main = move_toward(_geste.ancienne_main, 0.0, delta / DUREE_CHANGER_DE_GESTE)
	# Le buste s'ouvre en même temps que la corde recule.
	_geste.ouverture = move_toward(_geste.ouverture, _geste.tension, VITESSE_D_OUVERTURE * delta)
	if vise:
		var arc: Vector3 = _heros.global_position + Vector3.UP * HAUTEUR_DE_L_ARC
		var vers: Vector3 = _direction_vers(arc, _point_vise())
		var angle: float = clampf(asin(clampf(vers.y, -1.0, 1.0)), -HAUTEUR_DE_TIR_MAX, HAUTEUR_DE_TIR_MAX)
		_geste.hauteur_de_tir = lerpf(_geste.hauteur_de_tir, angle, minf(1.0, 14.0 * delta))
	_tourner_les_jambes(delta)
	_vibration = move_toward(_vibration, 0.0, delta / DUREE_RELACHER)
	# Le choc monte d'un coup, puis s'éteint en douceur.
	_geste.secousse = 0.0 if _vibration <= 0.0 else minf(1.0, (1.0 - _vibration) * 5.0) * _vibration
	_geste.fatigue = tremblement() / TREMBLEMENT_MAX
	_balancer_le_carquois(delta)


# Le carquois pend à la ceinture comme un pendule : quand le héros accélère, il
# reste un peu en arrière, puis il revient à sa place en se balançant.
func _balancer_le_carquois(delta: float) -> void:
	var place: Vector3 = _carquois.global_position
	var vitesse: Vector3 = (place - _place_du_carquois) / delta
	var pousse: Vector3 = (_vitesse_du_carquois - vitesse) / delta
	_place_du_carquois = place
	_vitesse_du_carquois = vitesse
	if vitesse.length() > VITESSE_DE_TELEPORTATION:
		_elan_du_carquois = Vector2.ZERO
		return
	pousse = _geste.get_skeleton().global_basis.orthonormalized().inverse() * pousse.limit_length(POUSSEE_MAX)
	var force := Vector2(-pousse.z, pousse.x) / LONGUEUR_DU_PENDULE
	var angle: Vector2 = _geste.balancement_du_carquois
	_elan_du_carquois += (force - angle * RAIDEUR_DU_CARQUOIS - _elan_du_carquois * FREIN_DU_CARQUOIS) * delta
	angle += _elan_du_carquois * delta
	# De côté, la jambe l'arrête : il ne peut que s'écarter du corps.
	_geste.balancement_du_carquois = Vector2(clampf(angle.x, -BALANCEMENT_MAX, BALANCEMENT_MAX),
			clampf(angle.y, -BALANCEMENT_MAX, 0.02))


# En visant, le buste reste vers la cible : ce sont les jambes qui vont où le
# joueur marche. Vers l'arrière, il marche à reculons.
func _tourner_les_jambes(delta: float) -> void:
	var vitesse: Vector3 = _heros.velocity
	vitesse.y = 0.0
	var avance: bool = vitesse.length() > 0.3
	var angle: float = GesteDeLArc.ANGLE_DES_JAMBES_A_L_ARRET
	var a_reculons: bool = false
	if avance:
		var locale: Vector3 = global_basis.inverse() * vitesse
		# Le modèle regarde vers -Z, le squelette vers +Z : on retourne.
		angle = atan2(-locale.x, -locale.z)
		var ecart: float = wrapf(angle - MILIEU_DES_JAMBES, -PI, PI)
		a_reculons = absf(ecart) > PI * 0.5
		if a_reculons:
			ecart = wrapf(ecart + PI, -PI, PI)
		angle = MILIEU_DES_JAMBES + ecart
	_animation.marche_a_reculons = a_reculons and vise
	var part: float = minf(1.0, VITESSE_DES_JAMBES * delta)
	_geste.angle_des_jambes = lerpf(_geste.angle_des_jambes, angle, part)
	_geste.marche = lerpf(_geste.marche, 1.0 if avance else 0.0, part)


func _placer_les_modeles() -> void:
	var a_l_arc: bool = Partie.possede_l_arc
	_arc.visible = a_l_arc
	_carquois.visible = a_l_arc
	if not a_l_arc:
		_fleche.visible = false
		return
	var squelette: Transform3D = _geste.get_skeleton().global_transform
	_arc.global_transform = squelette * _geste.pose_de_l_arc
	_fleche.global_transform = squelette * _geste.pose_de_la_fleche
	_carquois.global_transform = squelette * _geste.pose_du_carquois()
	_fleche.visible = etat == Etat.BANDE \
			or (etat == Etat.ENCOCHE and _temps >= DUREE_ENCOCHER * MOMENT_FLECHE_PRISE)
	# La corde : tirée par la main, ou qui vibre juste après le tir.
	var corde: float = _geste.tension if etat == Etat.BANDE else 0.0
	if _vibration > 0.0:
		corde = sin(_vibration * TAU * VIBRATIONS_PAR_SECONDE * DUREE_RELACHER) * FORCE_VIBRATION * _vibration
	_maillage_arc.set_blend_shape_value(0, corde)


func _on_fleches_changees(nombre: int, _maximum: int) -> void:
	_fleches_du_carquois.visible = nombre > 0


# Le viseur de l'interface écoute (voir `ui/viseur_arc/`).
func _annoncer_la_visee() -> void:
	var courbe: Dictionary = courbe_prevue()
	var points: PackedVector3Array = courbe["points"]
	if points.is_empty() and not _visee_etait_montree:
		return
	_visee_etait_montree = not points.is_empty()
	var camera: Camera3D = _heros.camera()
	var arrivee: Vector2 = Vector2.INF
	if courbe["touche"] != null and not camera.is_position_behind(points[-1]):
		arrivee = camera.unproject_position(points[-1])
	Evenements.visee_a_l_arc.emit(_courbe_a_l_ecran(camera, points), arrivee,
			courbe["touche"] is Ennemi, est_au_moment_parfait())


## La courbe que la flèche suivrait si on lâchait maintenant (voir `Fleche.prevoir`).
## Vide tant que l'arc n'est pas assez bandé pour tirer.
func courbe_prevue() -> Dictionary:
	if etat != Etat.BANDE or tension < TENSION_MINIMALE:
		return {"points": PackedVector3Array(), "touche": null}
	var depart: Vector3 = _depart_du_tir()
	var direction: Vector3 = _direction_vers(depart, _point_vise())
	var epaule: Vector3 = _heros.global_position + Vector3.UP * (depart.y - _heros.global_position.y)
	return Fleche.prevoir(get_world_3d(), depart - direction * GesteDeLArc.CORDE_AU_REPOS,
			direction * vitesse_de_la_fleche(tension), epaule, [_heros.get_rid()])


# La même courbe, sur l'écran : un point tous les `ESPACE_DES_POINTS` mètres.
func _courbe_a_l_ecran(camera: Camera3D, points: PackedVector3Array) -> PackedVector2Array:
	var places := PackedVector2Array()
	var chemin: float = 0.0
	var prochain: float = DEBUT_DE_LA_COURBE
	for i: int in range(1, points.size()):
		var morceau: float = points[i].distance_to(points[i - 1])
		while prochain <= chemin + morceau and morceau > 0.0:
			var point: Vector3 = points[i - 1].lerp(points[i], (prochain - chemin) / morceau)
			if not camera.is_position_behind(point):
				places.append(camera.unproject_position(point))
			prochain += ESPACE_DES_POINTS
		chemin += morceau
	return places

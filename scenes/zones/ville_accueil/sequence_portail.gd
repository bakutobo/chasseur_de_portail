extends Node3D
class_name SequencePortail
## SequencePortail : « le portail surgit ». Le premier voyage du héros.
##
## Quand le héros entre sur la place des portails (`Declencheur`), ou au bout
## de `DELAI_DECLENCHEMENT_AUTO` secondes passées en ville, tout se déroule
## tout seul, en 7 secondes environ :
##   1. le vent se lève (feuilles et poussière), la musique se coupe, le ciel et
##      le soleil se refroidissent (la zone écoute `tempete_levee`), la terre
##      tremble ;
##   2. l'air se fissure au-dessus de la place, puis le portail bleu jaillit
##      (`Portail.surgir()`) ;
##   3. il aspire : la poussière, les feuilles, les bouts de tissu et les petits
##      objets volent vers lui ; le héros perd le contrôle, glisse, est soulevé
##      et tournoie, la caméra recule et tremble ;
##   4. éclair blanc-bleu, et l'on arrive dans `ZONE_D_ARRIVEE` en tombant d'un
##      portail qui se referme (voir `voile_portail.gd`).
##
## Elle ne se joue qu'une fois par partie (`Partie.portail_de_la_ville_a_surgi`).
## Quand on revient en ville, un portail bleu calme reste ouvert dans l'arche
## (un `PortailZone` vers `ZONE_D_ARRIVEE`) pour repartir quand on veut.
##
## Le déroulé est écrit comme une recette, dans `declencher()` : on peut
## changer l'ordre ou les durées sans toucher au reste.
##
## La séquence est posée au milieu de la place : son origine est le pied de
## l'arche, et le portail s'ouvre dans l'arche.

## Annoncé quand le vent se lève : le ciel doit tourner à l'orage en `duree` s.
signal tempete_levee(duree: float)

const ZONE_D_ARRIVEE: String = "res://scenes/zones/chateau/chateau.tscn"
## Au bout de tant de secondes en ville, le portail surgit même si le héros
## n'est pas allé sur la place. 0 = jamais.
const DELAI_DECLENCHEMENT_AUTO: float = 60.0
## Le portail calme qui reste dans l'arche quand on revient en ville.
const PORTAIL_ZONE: PackedScene = preload("res://scenes/zones/portail_zone/portail_zone.tscn")
const TITRE_DU_PORTAIL_CALME: String = "Château abandonné"
## Le titre flotte à tant de mètres au-dessus du haut de la fente.
const ECART_DU_TITRE: float = 0.8
## Le portail calme ne réagit qu'après tant de secondes (voir `_laisser_un_portail_calme`).
const DELAI_AVANT_LE_PORTAIL_CALME: float = 1.0

## Les étapes, en secondes.
const DUREE_DU_VENT: float = 1.8                 # Avant que l'air se fissure.
const DELAI_DU_GRONDEMENT: float = 0.7
const DUREE_DE_L_ORAGE: float = 3.2              # Le ciel qui s'assombrit.
const DUREE_DE_LA_GLISSADE: float = 1.4          # Le héros glisse vers l'arche.
const DUREE_DE_L_ENVOL: float = 1.6              # Il est soulevé jusqu'à la fente.
const DUREE_DE_L_ECLAIR: float = 0.2

## Le déclencheur ne compte que si le héros est vraiment sur la place
## (au chargement de la zone, le héros est encore à son ancienne place un
## court instant).
const RAYON_DE_LA_PLACE: float = 7.5
## Le héros glisse d'abord jusque devant l'arche (côté porte), à tant de
## mètres : comme ça, il ne traverse jamais un pilier.
const RECUL_DEVANT_L_ARCHE: float = 3.6
## Pendant la glissade, il se penche en avant : il résiste.
const PENCHE_EN_AVANT: float = 0.15
## Pendant l'envol, il tournoie (tours par seconde) et bascule.
const TOURS_PAR_SECONDE: float = 1.3
const BASCULE: float = 1.1
## La caméra recule jusqu'à tant de mètres du héros.
const RECUL_CAMERA: float = 9.5
const VITESSE_CAMERA: float = 4.0
## La terre tremble de plus en plus fort (voir `Rythme.secouer`).
const TREMBLEMENT_DU_VENT: float = 0.12
const TREMBLEMENT_DE_L_OUVERTURE: float = 0.3
const TREMBLEMENT_DE_L_ASPIRATION: float = 0.5
const TREMBLEMENT_DE_L_ENVOL: float = 0.8
## L'aimant qui tire la poussière et les feuilles vers le portail.
const FORCE_DE_L_AIMANT: float = 16.0
## Les petits objets qui s'envolent : combien, et à quelle distance de l'arche.
const NOMBRE_D_OBJETS_LEGERS: int = 34
const DISTANCE_MIN_DES_OBJETS: float = 7.6
const DISTANCE_MAX_DES_OBJETS: float = 13.0
const RETARD_MAX_DES_OBJETS: float = 1.4
const DUREE_MIN_DU_VOL: float = 0.8
const DUREE_MAX_DU_VOL: float = 1.6
## Les couleurs des petits objets (celles de la ville : tissus passés, bois, fruits).
const COULEURS_DES_OBJETS: Array[Color] = [
	Color("7a1f1f"), Color("a68a54"), Color("5a6e80"), Color("d2c4a6"), Color("5a4330"),
	Color("8a3a2a"), Color("6a7a3a"), Color("c9a24e"),
]

enum Etape { ATTENTE, TEMPETE, GLISSADE, ENVOL, PASSAGE, DEJA_PASSEE }

var _etape: Etape = Etape.ATTENTE
var _temps_en_ville: float = 0.0
var _temps_de_l_etape: float = 0.0
var _tremblement: float = 0.0
var _heros: Heros = null
var _distance_camera_normale: float = 5.0
var _depart_glissade: Vector3 = Vector3.ZERO
var _devant_l_arche: Vector3 = Vector3.ZERO
var _objets_legers: Array[Node3D] = []

@onready var _declencheur: Area3D = $Declencheur
@onready var _portail: Portail = $Portail
@onready var _vent: GPUParticles3D = $Vent
@onready var _poussiere: GPUParticles3D = $Poussiere
@onready var _aimant: GPUParticlesAttractorSphere3D = $Portail/Aimant


func _ready() -> void:
	_declencheur.body_entered.connect(_on_declencheur_body_entered)
	_aimant.strength = 0.0
	if Partie.portail_de_la_ville_a_surgi:
		_laisser_un_portail_calme()
		return
	_poser_les_objets_legers()


func _physics_process(delta: float) -> void:
	if _etape == Etape.DEJA_PASSEE:
		return
	if _etape == Etape.ATTENTE:
		if DELAI_DECLENCHEMENT_AUTO > 0.0:
			_temps_en_ville += delta
			if _temps_en_ville >= DELAI_DECLENCHEMENT_AUTO:
				declencher()
		return
	_temps_de_l_etape += delta
	Rythme.secouer(_tremblement)
	match _etape:
		Etape.GLISSADE:
			_faire_glisser_le_heros()
		Etape.ENVOL:
			_faire_s_envoler_le_heros()


## Lance la séquence (une seule fois). Elle se déroule ensuite toute seule.
func declencher() -> void:
	if _etape != Etape.ATTENTE:
		return
	_heros = get_tree().get_first_node_in_group(&"heros") as Heros
	if _heros == null:
		return
	_distance_camera_normale = _heros.distance_camera
	Partie.portail_de_la_ville_a_surgi = true
	_changer_d_etape(Etape.TEMPETE)
	_tremblement = TREMBLEMENT_DU_VENT
	tempete_levee.emit(DUREE_DE_L_ORAGE)
	Sons.jouer_musique("")
	Sons.jouer("vent")
	_vent.emitting = true
	_poussiere.emitting = true

	# La recette : chaque ligne attend, puis fait quelque chose.
	var recette: Tween = create_tween()
	recette.tween_interval(DELAI_DU_GRONDEMENT)
	recette.tween_callback(Sons.jouer.bind("grondement"))
	recette.tween_interval(DUREE_DU_VENT - DELAI_DU_GRONDEMENT)
	recette.tween_callback(_ouvrir_le_portail)
	recette.tween_interval(Portail.DUREE_FISSURES + Portail.DUREE_TRAIT)
	recette.tween_callback(_commencer_l_aspiration)
	recette.tween_interval(DUREE_DE_LA_GLISSADE)
	recette.tween_callback(_soulever_le_heros)
	recette.tween_interval(DUREE_DE_L_ENVOL)
	recette.tween_callback(_passer_le_portail)


# --- Les étapes --------------------------------------------------------------

func _ouvrir_le_portail() -> void:
	_tremblement = TREMBLEMENT_DE_L_OUVERTURE
	_portail.surgir()


func _commencer_l_aspiration() -> void:
	_changer_d_etape(Etape.GLISSADE)
	_tremblement = TREMBLEMENT_DE_L_ASPIRATION
	_portail.aspirer(1.0)
	Sons.jouer("aspiration")
	create_tween().tween_property(_aimant, "strength", FORCE_DE_L_AIMANT, 1.0)
	_heros.commencer_cinematique()
	_heros.resister()
	_depart_glissade = _heros.global_position
	_devant_l_arche = global_position + global_basis.z * RECUL_DEVANT_L_ARCHE
	_devant_l_arche.y = _depart_glissade.y
	create_tween().tween_property(_heros, "distance_camera", RECUL_CAMERA,
			DUREE_DE_LA_GLISSADE + DUREE_DE_L_ENVOL).set_trans(Tween.TRANS_SINE)
	for objet: Node3D in _objets_legers:
		_envoyer_vers_le_portail(objet)


func _soulever_le_heros() -> void:
	_changer_d_etape(Etape.ENVOL)
	_tremblement = TREMBLEMENT_DE_L_ENVOL
	_heros.etre_emporte()
	Rythme.zoomer(0.4)


func _passer_le_portail() -> void:
	_changer_d_etape(Etape.PASSAGE)
	_portail.pulser()
	var voile: VoilePortail = VoilePortail.new()
	get_tree().root.add_child(voile)
	voile.traverser(ZONE_D_ARRIVEE, _portail.couleur, DUREE_DE_L_ECLAIR, _distance_camera_normale)


# On revient en ville : pas de tempête. Un portail bleu calme reste ouvert
# dans l'arche ; le héros y entre quand il veut repartir.
func _laisser_un_portail_calme() -> void:
	_changer_d_etape(Etape.DEJA_PASSEE)
	_declencheur.set_deferred(&"monitoring", false)
	var sortie: PortailZone = PORTAIL_ZONE.instantiate() as PortailZone
	sortie.zone = ZONE_D_ARRIVEE
	sortie.titre = TITRE_DU_PORTAIL_CALME
	add_child(sortie)
	# Le portail ne s'éveille qu'un instant plus tard : le héros n'est pas
	# encore posé sur son point de départ quand la zone se charge, et il ne
	# doit pas repartir au château avant même d'être arrivé.
	var zone_de_detection: Area3D = sortie.get_node("Detection") as Area3D
	zone_de_detection.monitoring = false
	# Un Tween s'arrête avec le portail, si le héros quitte la ville avant.
	var eveil: Tween = sortie.create_tween()
	eveil.tween_interval(DELAI_AVANT_LE_PORTAIL_CALME)
	eveil.tween_callback(zone_de_detection.set_deferred.bind(&"monitoring", true))
	sortie.position = _portail.position
	var visuel: Portail = sortie.get_node("Visuel") as Portail
	visuel.rayon = _portail.rayon
	visuel.force_lumiere = _portail.force_lumiere
	visuel.portee_lumiere = _portail.portee_lumiere
	var etiquette: Label3D = sortie.get_node("Etiquette") as Label3D
	etiquette.position.y = _portail.rayon * Portail.HAUTEUR_PAR_RAYON * 2.0 + ECART_DU_TITRE
	var detection: CollisionShape3D = sortie.get_node("Detection/Collision") as CollisionShape3D
	detection.position.y = _portail.rayon * Portail.HAUTEUR_PAR_RAYON


# --- Le héros emporté -------------------------------------------------------

# Il glisse sur le sol jusque devant l'arche, de plus en plus vite, penché en
# avant comme contre le vent, le dos tourné au portail.
func _faire_glisser_le_heros() -> void:
	var part: float = clampf(_temps_de_l_etape / DUREE_DE_LA_GLISSADE, 0.0, 1.0)
	var avance: float = part * part
	_heros.global_position = _depart_glissade.lerp(_devant_l_arche, avance)
	var dos_au_portail: Vector3 = _heros.global_position - _centre_de_la_fente()
	var angle: float = atan2(-dos_au_portail.x, -dos_au_portail.z)
	_heros.tourner_le_corps(Vector3(-PENCHE_EN_AVANT * part, angle, 0.0))
	_heros.regarder_vers(_centre_de_la_fente(), minf(1.0, VITESSE_CAMERA * get_physics_process_delta_time()))


# Il quitte le sol et monte en courbe jusqu'au milieu de la fente, en tournoyant.
func _faire_s_envoler_le_heros() -> void:
	var part: float = clampf(_temps_de_l_etape / DUREE_DE_L_ENVOL, 0.0, 1.0)
	var u: float = part * part * (3.0 - 2.0 * part) * 0.7 + part * part * 0.3
	var arrivee: Vector3 = _centre_de_la_fente() - Vector3(0.0, 0.9, 0.0)   # Ses pieds, pas sa tête.
	var controle: Vector3 = _devant_l_arche.lerp(arrivee, 0.2) + Vector3(0.0, arrivee.y - _devant_l_arche.y, 0.0)
	_heros.global_position = _devant_l_arche * (1.0 - u) * (1.0 - u) + controle * 2.0 * (1.0 - u) * u \
			+ arrivee * u * u
	var tours: float = TOURS_PAR_SECONDE * TAU * _temps_de_l_etape * (0.4 + part)
	_heros.tourner_le_corps(Vector3(-BASCULE * part, tours, sin(_temps_de_l_etape * 9.0) * 0.25 * part))
	_heros.regarder_vers(_centre_de_la_fente(), minf(1.0, VITESSE_CAMERA * get_physics_process_delta_time()))


func _centre_de_la_fente() -> Vector3:
	return _portail.global_position + Vector3(0.0, _portail.rayon * Portail.HAUTEUR_PAR_RAYON, 0.0)


func _changer_d_etape(etape: Etape) -> void:
	_etape = etape
	_temps_de_l_etape = 0.0


# --- Les petits objets ------------------------------------------------------

# Des bouts de tissu, des pommes, des paniers, des seaux, des touffes de
# paille traînent autour de la place. Quand le portail aspire, ils s'envolent.
func _poser_les_objets_legers() -> void:
	var hasard: RandomNumberGenerator = RandomNumberGenerator.new()
	hasard.seed = 7
	for i: int in NOMBRE_D_OBJETS_LEGERS:
		var angle: float = hasard.randf() * TAU
		# Pas sur la grand-rue, côté porte : le héros y passe.
		if absf(angle - PI / 2.0) < 0.3:
			angle += 0.6
		var distance: float = hasard.randf_range(DISTANCE_MIN_DES_OBJETS, DISTANCE_MAX_DES_OBJETS)
		var objet: MeshInstance3D = MeshInstance3D.new()
		objet.mesh = _forme_d_objet(i % 6, hasard)
		var matiere: StandardMaterial3D = StandardMaterial3D.new()
		matiere.albedo_color = COULEURS_DES_OBJETS[hasard.randi() % COULEURS_DES_OBJETS.size()]
		matiere.roughness = 0.9
		matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
		objet.material_override = matiere
		add_child(objet)
		var hauteur: float = (objet.mesh.get_aabb().size.y) / 2.0
		objet.position = Vector3(cos(angle) * distance, hauteur + 0.04, sin(angle) * distance)
		objet.rotation = Vector3(0.0, hasard.randf() * TAU, 0.0)
		_objets_legers.append(objet)


func _forme_d_objet(sorte: int, hasard: RandomNumberGenerator) -> Mesh:
	match sorte:
		0, 1:   # Un bout de tissu, à plat.
			var tissu: BoxMesh = BoxMesh.new()
			tissu.size = Vector3(hasard.randf_range(0.3, 0.6), 0.01, hasard.randf_range(0.25, 0.5))
			return tissu
		2:      # Une pomme.
			var pomme: SphereMesh = SphereMesh.new()
			pomme.radius = 0.06
			pomme.height = 0.12
			return pomme
		3:      # Un petit panier.
			var panier: CylinderMesh = CylinderMesh.new()
			panier.top_radius = 0.2
			panier.bottom_radius = 0.15
			panier.height = 0.2
			return panier
		4:      # Une touffe de paille, un sac vide.
			var sac: SphereMesh = SphereMesh.new()
			sac.radius = 0.2
			sac.height = 0.18
			return sac
		_:      # Un seau, une écuelle.
			var seau: CylinderMesh = CylinderMesh.new()
			seau.top_radius = 0.14
			seau.bottom_radius = 0.11
			seau.height = 0.24
			return seau


# L'objet attend un peu, se soulève, puis file en courbe dans la fente en
# tournant sur lui-même, et rapetisse en y entrant.
func _envoyer_vers_le_portail(objet: Node3D) -> void:
	var retard: float = randf() * RETARD_MAX_DES_OBJETS
	var duree: float = randf_range(DUREE_MIN_DU_VOL, DUREE_MAX_DU_VOL)
	var depart: Vector3 = objet.global_position
	var arrivee: Vector3 = _centre_de_la_fente() + Vector3(randf_range(-0.4, 0.4), randf_range(-1.0, 1.0), 0.0)
	var controle: Vector3 = depart.lerp(arrivee, 0.35) + Vector3(0.0, randf_range(1.0, 3.0), 0.0)
	var vrille: Vector3 = Vector3(randf_range(-12.0, 12.0), randf_range(-12.0, 12.0), randf_range(-12.0, 12.0))
	var vol: Tween = create_tween()
	vol.tween_interval(retard)
	vol.tween_method(_placer_en_vol.bind(objet, depart, controle, arrivee, vrille), 0.0, 1.0, duree) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	vol.tween_callback(objet.hide)


func _placer_en_vol(part: float, objet: Node3D, depart: Vector3, controle: Vector3, arrivee: Vector3,
		vrille: Vector3) -> void:
	objet.global_position = depart * (1.0 - part) * (1.0 - part) + controle * 2.0 * (1.0 - part) * part \
			+ arrivee * part * part
	objet.rotation = vrille * part
	objet.scale = Vector3.ONE * clampf((1.0 - part) * 4.0, 0.05, 1.0)


func _on_declencheur_body_entered(corps: Node3D) -> void:
	var heros: Heros = corps as Heros
	if heros == null:
		return
	var sur_la_place: Vector3 = heros.global_position - global_position
	sur_la_place.y = 0.0
	if sur_la_place.length() <= RAYON_DE_LA_PLACE:
		declencher()

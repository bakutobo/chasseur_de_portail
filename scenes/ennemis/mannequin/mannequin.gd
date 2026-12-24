extends Ennemi
class_name Mannequin
## Mannequin : un sac de frappe pour essayer les armes.
##
## Il hérite d'`Ennemi` : il sait déjà perdre des PV, reculer, être sonné et
## décoller. Ce script ajoute seulement ce qui se voit et ce qui lui est propre :
##   - il clignote en blanc et penche quand il est touché ;
##   - il affiche ses points de vie au-dessus de sa tête ;
##   - en dessous, il compte les dégâts de la « série » en cours : le dernier
##     coup, le total, et les dégâts par seconde (DPS). C'est l'outil pour
##     comparer deux armes : on frappe 5 secondes avec l'une, puis avec l'autre ;
##   - à 0 PV il tombe, puis se relève tout neuf ;
##   - il revient à sa place quand on le laisse tranquille ;
##   - si `frappe` est coché, il donne un coup de temps en temps : il devient
##     rouge pendant 0,6 seconde, puis frappe. C'est le moment de contrer
##     ou d'esquiver.
##
## Son nez rouge montre où est son visage : pratique pour essayer le coup
## dans le dos de la dague.

## Réactions quand il est touché.
const DUREE_FLASH: float = 0.12
## À quel point le voile blanc (touché) ou rouge (il va frapper) cache le mannequin.
const FORCE_DU_VOILE: float = 0.7
const ANGLE_PENCHE: float = 0.45
const DUREE_PENCHE: float = 0.35
const ECRASEMENT: Vector3 = Vector3(1.18, 0.85, 1.18)
## Quand il est sonné, il tangue.
const ANGLE_TANGAGE: float = 0.12
const VITESSE_TANGAGE: float = 18.0

## Quand il tombe à 0 PV.
const DUREE_CHUTE: float = 0.3
const DELAI_AVANT_RELEVE: float = 2.0

## Les statistiques : une série se termine après ce temps sans coup (vraies secondes).
const DELAI_FIN_SERIE: float = 3.0
## Pour le DPS, une série dure au moins ce temps (sinon un seul coup donnerait un DPS énorme).
const DUREE_MIN_SERIE: float = 1.0

## Retour à sa place.
const DELAI_AVANT_RETOUR: float = 2.5
const VITESSE_RETOUR: float = 3.0
const DISTANCE_ARRIVEE: float = 0.1

## Son coup (seulement si `frappe` est coché).
const DISTANCE_REVEIL: float = 7.0
const PAUSE_ENTRE_FRAPPES: float = 2.2
const DUREE_PREPARATION: float = 0.6
const PORTEE_FRAPPE: float = 2.4
const DEGATS_FRAPPE: int = 5
const RECUL_FRAPPE: float = 6.0
const VITESSE_ROTATION: float = 6.0
## Il lève les bras avant de frapper.
const HAUTEUR_BRAS: float = 1.5
const LEVEE_BRAS: float = 0.4
const COULEUR_ALERTE: Color = Color("ff3020")
const DEBUT_ANNEAU: float = 0.8

const SCENE_TRACE: PackedScene = preload("res://scenes/effets/trace_coup/trace_coup.tscn")

## Coché : le mannequin frappe le héros de temps en temps.
@export var frappe: bool = false

var _depart: Transform3D = Transform3D.IDENTITY
var _temps_depuis_coup: float = 999.0
var _temps_flash: float = 0.0
var _temps_avant_frappe: float = PAUSE_ENTRE_FRAPPES
var _temps_preparation: float = 0.0
var _temps_avant_releve: float = 0.0
var _animation: Tween = null
# La série en cours. On compte en vraies secondes (`Time.get_ticks_msec`) :
# l'arrêt sur image fige le temps du jeu, mais pas l'horloge de l'ordinateur.
var _dernier_degats: int = 0
var _degats_serie: int = 0
var _coups_serie: int = 0
var _debut_serie_ms: int = 0
var _dernier_coup_ms: int = 0

@onready var _visuel: Node3D = $Visuel
@onready var _corps: Node3D = $Visuel/Corps
@onready var _bras: Node3D = $Visuel/Bras
@onready var _etiquette: Label3D = $Etiquette
@onready var _statistiques: Label3D = $Statistiques
# La matière est « locale à la scène » : chaque mannequin a la sienne,
# donc un seul clignote à la fois.
# Un voile de couleur posé par-dessus le mannequin : blanc quand il est
# touché, rouge quand il prépare un coup, invisible le reste du temps.
@onready var _voile: StandardMaterial3D = _creer_le_voile()


func _ready() -> void:
	super()  # Fait d'abord le `_ready` d'Ennemi (remplit les points de vie).
	_depart = global_transform
	_statistiques.text = ""
	_mettre_a_jour_etiquette()


func _process(delta: float) -> void:
	_temps_flash = maxf(0.0, _temps_flash - delta)

	# La lumière du mannequin : blanc quand il est touché, rouge quand il va frapper.
	var alerte: float = 0.0
	if _temps_preparation > 0.0:
		alerte = 1.0 - _temps_preparation / DUREE_PREPARATION
	_bras.position.y = HAUTEUR_BRAS + LEVEE_BRAS * alerte
	if _temps_flash > 0.0:
		_voile.albedo_color = Color(1.0, 1.0, 1.0, FORCE_DU_VOILE)
	else:
		_voile.albedo_color = Color(COULEUR_ALERTE, alerte * FORCE_DU_VOILE)

	# Sonné : il tangue de gauche à droite.
	if est_etourdi and not est_mort:
		_corps.rotation.z = sin(Time.get_ticks_msec() / 1000.0 * VITESSE_TANGAGE) * ANGLE_TANGAGE
	else:
		_corps.rotation.z = 0.0
	_mettre_a_jour_etiquette()


# Fabrique le voile et le pose sur toutes les pièces du mannequin.
func _creer_le_voile() -> StandardMaterial3D:
	var voile := StandardMaterial3D.new()
	voile.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	voile.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	voile.albedo_color = Color(1.0, 1.0, 1.0, 0.0)
	for piece: Node in $Visuel.find_children("*", "MeshInstance3D", true, false):
		(piece as MeshInstance3D).material_overlay = voile
	return voile


# --- Ce que le mannequin fait à chaque image (appelé par Ennemi) -----------

func _agir(delta: float) -> void:
	_temps_depuis_coup += delta
	vitesse_voulue = Vector3.ZERO

	if est_mort:
		_temps_avant_releve -= delta
		if _temps_avant_releve <= 0.0:
			_se_relever()
		return

	if est_etourdi:
		_temps_preparation = 0.0  # Un mannequin sonné oublie son attaque.
		return

	if frappe:
		_preparer_ou_frapper(delta)
	if _temps_depuis_coup > DELAI_AVANT_RETOUR and _temps_preparation <= 0.0:
		_revenir_a_sa_place()


func _quand_blesse(coup: Coup) -> void:
	_compter_degats(coup.degats)
	_temps_depuis_coup = 0.0
	_temps_flash = DUREE_FLASH
	_pencher(coup.direction, ANGLE_PENCHE, DUREE_PENCHE)


func _quand_mort(coup: Coup) -> void:
	_temps_avant_releve = DELAI_AVANT_RELEVE
	_temps_preparation = 0.0
	_pencher(coup.direction, PI / 2.0, DUREE_CHUTE, false)


# --- Réactions -------------------------------------------------------------

# Penche le mannequin dans le sens du coup. `puis_revenir` : il se redresse.
func _pencher(direction: Vector3, angle: float, duree: float, puis_revenir: bool = true) -> void:
	# On traduit la direction du monde dans le repère du mannequin.
	var direction_locale: Vector3 = global_basis.inverse() * direction
	var penche: Vector3 = Vector3(direction_locale.z, 0.0, -direction_locale.x) * angle

	if _animation != null:
		_animation.kill()
	_animation = create_tween()
	if puis_revenir:
		_visuel.rotation = penche
		_visuel.scale = ECRASEMENT
		# TRANS_ELASTIC : il revient en oscillant, comme un ressort.
		_animation.set_parallel().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		_animation.tween_property(_visuel, "rotation", Vector3.ZERO, duree)
		_animation.tween_property(_visuel, "scale", Vector3.ONE, duree)
	else:
		_animation.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		_animation.tween_property(_visuel, "rotation", penche, duree)


func _se_relever() -> void:
	est_mort = false
	points_de_vie = points_de_vie_max
	_temps_avant_frappe = PAUSE_ENTRE_FRAPPES
	global_transform = _depart
	velocity = Vector3.ZERO
	_recul = Vector3.ZERO
	if _animation != null:
		_animation.kill()
	_visuel.rotation = Vector3.ZERO
	_visuel.scale = Vector3.ONE


func _revenir_a_sa_place() -> void:
	var vers_depart: Vector3 = _depart.origin - global_position
	vers_depart.y = 0.0
	if vers_depart.length() > DISTANCE_ARRIVEE:
		vitesse_voulue = vers_depart.normalized() * VITESSE_RETOUR
	elif not frappe:
		global_basis = _depart.basis


# Ajoute un coup à la série. Si le dernier coup date, c'est une nouvelle série.
func _compter_degats(degats: int) -> void:
	var maintenant: int = Time.get_ticks_msec()
	if maintenant - _dernier_coup_ms > DELAI_FIN_SERIE * 1000.0:
		_degats_serie = 0
		_coups_serie = 0
		_debut_serie_ms = maintenant
	_dernier_coup_ms = maintenant
	_dernier_degats = degats
	_degats_serie += degats
	_coups_serie += 1
	_mettre_a_jour_statistiques()


func _mettre_a_jour_statistiques() -> void:
	var duree: float = maxf(DUREE_MIN_SERIE, (_dernier_coup_ms - _debut_serie_ms) / 1000.0)
	var dps: float = _degats_serie / duree
	_statistiques.text = "dernier coup : %d\nsérie : %d dégâts en %d coups\nDPS : %.1f" % [
			_dernier_degats, _degats_serie, _coups_serie, dps]


func _mettre_a_jour_etiquette() -> void:
	var texte: String = "%d / %d" % [points_de_vie, points_de_vie_max]
	if est_mort:
		texte = "K.O."
	elif est_etourdi:
		texte += "\nsonné"
	_etiquette.text = texte


# --- Le coup du mannequin --------------------------------------------------

func _preparer_ou_frapper(delta: float) -> void:
	var heros: Node3D = get_tree().get_first_node_in_group("heros")
	if heros == null:
		return
	var vers_heros: Vector3 = heros.global_position - global_position
	vers_heros.y = 0.0

	# Pendant la préparation, il ne tourne plus : on peut passer dans son dos.
	if _temps_preparation > 0.0:
		_temps_preparation -= delta
		if _temps_preparation <= 0.0:
			_frapper()
		return

	if vers_heros.length() > DISTANCE_REVEIL:
		_temps_avant_frappe = PAUSE_ENTRE_FRAPPES
		return

	# Il se tourne vers le héros.
	var angle_voulu: float = atan2(-vers_heros.x, -vers_heros.z)
	rotation.y = lerp_angle(rotation.y, angle_voulu, minf(1.0, VITESSE_ROTATION * delta))

	_temps_avant_frappe -= delta
	if _temps_avant_frappe <= 0.0 and vers_heros.length() <= PORTEE_FRAPPE:
		_temps_avant_frappe = PAUSE_ENTRE_FRAPPES
		_temps_preparation = DUREE_PREPARATION


func _frapper() -> void:
	var trace: TraceCoup = SCENE_TRACE.instantiate()
	add_child(trace)
	trace.global_transform = Transform3D(Basis.IDENTITY, global_position)
	trace.montrer_cone(PORTEE_FRAPPE, -1.0, COULEUR_ALERTE, DEBUT_ANNEAU)

	for cible: Node3D in ZonesTouche.cercle(
			get_world_3d(), global_position, PORTEE_FRAPPE, ZonesTouche.MASQUE_HEROS):
		if not cible.has_method("recevoir_coup"):
			continue
		var coup: Coup = Coup.new()
		coup.degats = DEGATS_FRAPPE
		coup.direction = (cible.global_position - global_position).slide(Vector3.UP).normalized()
		coup.force_recul = RECUL_FRAPPE
		coup.attaquant = self
		coup.nom = &"Mannequin"
		cible.recevoir_coup(coup)

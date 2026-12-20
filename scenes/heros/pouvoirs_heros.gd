extends Node
class_name PouvoirsHeros
## PouvoirsHeros : le pouvoir que le héros tient du fruit qu'il a mangé.
##
## Le héros ne porte qu'UN pouvoir à la fois : manger un autre fruit remplace
## le précédent. La touche `pouvoir` (R au clavier, RB à la manette) le
## déclenche, puis il faut attendre sa recharge.
##
## Les trois fruits (inventés pour ce jeu) :
##   - le Fruit du Seuil : « Pas du seuil ». Le héros passe par un petit
##     portail et ressort dans le dos de l'ennemi qu'il cible (sans cible :
##     quelques mètres droit devant).
##   - le Fruit d'Écho : « Écho ». Pendant quelques secondes, chaque coup du
##     héros est répété un instant plus tard, à moitié de sa force.
##   - le Fruit de Ronce : « Cercle de ronces ». Des épines sortent du sol tout
##     autour du héros : elles blessent et clouent sur place les ennemis proches.
##
## Pour ajouter un fruit : une ligne dans FRUITS, une fonction `_lancer_...`,
## une ligne dans `utiliser()`, et un modèle dans `assets/modeles/objets/`.

const SCENE_PORTAIL: PackedScene = preload("res://scenes/effets/portail/portail.tscn")

## La carte d'identité de chaque fruit. `recharge` : secondes entre deux usages.
const FRUITS: Dictionary = {
	"seuil": {"nom": "Fruit du Seuil", "pouvoir": "Pas du seuil", "recharge": 5.0,
			"couleur": Color(0.25, 0.6, 1.0)},
	"echo": {"nom": "Fruit d'Écho", "pouvoir": "Écho", "recharge": 16.0,
			"couleur": Color(0.85, 0.75, 1.0)},
	"ronce": {"nom": "Fruit de Ronce", "pouvoir": "Cercle de ronces", "recharge": 9.0,
			"couleur": Color(0.55, 1.0, 0.25)},
}
## La couche `monde` (murs, sol) : le Pas du seuil ne traverse pas les murs.
const MASQUE_MONDE: int = 1

## Pas du seuil.
const SEUIL_PORTEE: float = 7.0
const SEUIL_DISTANCE_DANS_LE_DOS: float = 1.8
const SEUIL_MARGE_DU_MUR: float = 0.7
const SEUIL_RAYON_DU_PORTAIL: float = 1.1
const SEUIL_DUREE_DU_PORTAIL: float = 0.4

## Écho.
const ECHO_DUREE: float = 7.0
const ECHO_RETARD: float = 0.22
const ECHO_PART_DES_DEGATS: float = 0.5
const ECHO_LUEUR: float = 1.6

## Cercle de ronces.
const RONCES_RAYON: float = 4.5
const RONCES_DEGATS: int = 2
const RONCES_ETOURDISSEMENT: float = 1.8
const RONCES_RECUL: float = 2.0
const RONCES_NOMBRE: int = 16
const RONCES_DUREE: float = 1.6
const RONCES_SECOUSSE: float = 0.5

## Le fruit mangé : "seuil", "echo", "ronce", ou "" (aucun).
var fruit: String = ""

var _recharge: float = 0.0
var _temps_echo: float = 0.0
var _est_un_echo: bool = false   # Vrai pendant qu'on rejoue un coup : un écho n'a pas d'écho.
var _lueur: OmniLight3D = null

@onready var _heros: Heros = get_parent() as Heros


func _ready() -> void:
	Evenements.coup_porte.connect(_on_coup_porte)
	# Une lueur accrochée au héros : elle s'allume pendant l'Écho.
	_lueur = OmniLight3D.new()
	_lueur.position = Vector3(0.0, 1.2, 0.0)
	_lueur.omni_range = 4.0
	_lueur.light_energy = 0.0
	_heros.add_child.call_deferred(_lueur)


func _input(evenement: InputEvent) -> void:
	if evenement.is_action_pressed("pouvoir") and not evenement.is_echo():
		utiliser()


func _physics_process(delta: float) -> void:
	_recharge = maxf(0.0, _recharge - delta)
	_temps_echo = maxf(0.0, _temps_echo - delta)
	_lueur.light_energy = move_toward(_lueur.light_energy,
			ECHO_LUEUR if _temps_echo > 0.0 else 0.0, 4.0 * delta)


## Le héros mange un fruit : il gagne son pouvoir (et perd l'ancien).
func manger(nom: String) -> void:
	if not FRUITS.has(nom):
		push_warning("Fruit inconnu : « %s »." % nom)
		return
	fruit = nom
	_recharge = 0.0
	_temps_echo = 0.0
	_lueur.light_color = FRUITS[nom]["couleur"]
	Evenements.pouvoir_change.emit(nom)


## Le temps qu'il reste avant de pouvoir relancer le pouvoir (0 = prêt).
func recharge_restante() -> float:
	return _recharge


## Déclenche le pouvoir, s'il y en a un et s'il est prêt.
func utiliser() -> void:
	if fruit == "" or _recharge > 0.0 or not _heros.peut_agir():
		return
	match fruit:
		"seuil":
			_lancer_le_pas_du_seuil()
		"echo":
			_lancer_l_echo()
		"ronce":
			_lancer_le_cercle_de_ronces()
	_recharge = FRUITS[fruit]["recharge"]
	# La case 0 de la barre des compétences montre la recharge.
	Evenements.competence_utilisee.emit(0, _recharge)


# --- Pas du seuil -----------------------------------------------------------

func _lancer_le_pas_du_seuil() -> void:
	var depart: Vector3 = _heros.global_position
	var regard: Vector3 = _heros.direction_regard()
	var arrivee: Vector3 = depart + regard * SEUIL_PORTEE
	var origine_du_trajet: Vector3 = depart

	var cible: Ennemi = _heros.cible_verrouillee()
	if cible != null:
		# Dans le dos de la cible, tourné vers elle.
		var dos: Vector3 = -cible.direction_regard()
		arrivee = cible.global_position + dos * SEUIL_DISTANCE_DANS_LE_DOS
		arrivee.y = depart.y
		regard = cible.global_position - arrivee
		origine_du_trajet = cible.global_position

	# Un mur sur le trajet ? On s'arrête juste devant.
	var hauteur: Vector3 = Vector3.UP * 1.0
	var rayon := PhysicsRayQueryParameters3D.create(
			origine_du_trajet + hauteur, arrivee + hauteur, MASQUE_MONDE)
	var touche: Dictionary = _heros.get_world_3d().direct_space_state.intersect_ray(rayon)
	if not touche.is_empty():
		var vers_l_arrivee: Vector3 = (arrivee - origine_du_trajet).normalized()
		arrivee = touche["position"] - hauteur - vers_l_arrivee * SEUIL_MARGE_DU_MUR

	_ouvrir_un_petit_portail(depart, regard)
	_heros.teleporter(arrivee, regard)
	_ouvrir_un_petit_portail(arrivee, regard)
	Sons.jouer("portail_entree", null, -8.0)


# Un portail qui s'ouvre et se referme aussitôt, juste pour le spectacle.
func _ouvrir_un_petit_portail(position: Vector3, regard: Vector3) -> void:
	var portail: Portail = SCENE_PORTAIL.instantiate()
	portail.rayon = SEUIL_RAYON_DU_PORTAIL
	portail.couleur = FRUITS["seuil"]["couleur"]
	portail.est_ouvert = false
	_heros.get_parent().add_child(portail)
	portail.global_position = position
	portail.rotation.y = atan2(-regard.x, -regard.z)
	portail.ouvrir()
	var suite: Tween = portail.create_tween()
	suite.tween_interval(SEUIL_DUREE_DU_PORTAIL)
	suite.tween_callback(portail.fermer)
	suite.tween_interval(Portail.DUREE_OUVERTURE + 0.1)
	suite.tween_callback(portail.queue_free)


# --- Écho -------------------------------------------------------------------

func _lancer_l_echo() -> void:
	_temps_echo = ECHO_DUREE
	Sons.jouer("cibler", null, 4.0)


# Chaque coup porté pendant l'Écho est rejoué un instant plus tard.
func _on_coup_porte(coup: Coup, cible: Node3D) -> void:
	if _temps_echo <= 0.0 or _est_un_echo or coup.attaquant != _heros.combat():
		return
	get_tree().create_timer(ECHO_RETARD).timeout.connect(_rejouer_le_coup.bind(coup, cible))


func _rejouer_le_coup(coup: Coup, cible: Node3D) -> void:
	var ennemi: Ennemi = cible as Ennemi
	if not is_instance_valid(ennemi) or ennemi.est_mort:
		return
	var echo: Coup = Coup.new()
	echo.degats = maxi(1, ceili(coup.degats * ECHO_PART_DES_DEGATS))
	echo.direction = coup.direction
	echo.force_recul = coup.force_recul * ECHO_PART_DES_DEGATS
	echo.attaquant = coup.attaquant
	_est_un_echo = true
	ennemi.recevoir_coup(echo)
	Evenements.coup_porte.emit(echo, ennemi)
	_est_un_echo = false


# --- Cercle de ronces -------------------------------------------------------

func _lancer_le_cercle_de_ronces() -> void:
	_heros.jouer_le_geste_du_sort()
	var centre: Vector3 = _heros.global_position
	for cible: Node3D in ZonesTouche.cercle(_heros.get_world_3d(), centre, RONCES_RAYON,
			ZonesTouche.MASQUE_ENNEMIS):
		var ennemi: Ennemi = cible as Ennemi
		if ennemi == null or ennemi.est_mort:
			continue
		var coup: Coup = Coup.new()
		coup.degats = RONCES_DEGATS
		coup.direction = (ennemi.global_position - centre).normalized()
		coup.direction.y = 0.0
		coup.force_recul = RONCES_RECUL
		coup.etourdissement = RONCES_ETOURDISSEMENT
		coup.attaquant = _heros.combat()
		_est_un_echo = true   # Les ronces ne font pas d'écho.
		ennemi.recevoir_coup(coup)
		Evenements.coup_porte.emit(coup, ennemi)
		_est_un_echo = false
	_faire_pousser_les_ronces(centre)
	Rythme.secouer(RONCES_SECOUSSE)
	Sons.jouer("magie_impact", centre)


# Le dessin des ronces : des épines qui jaillissent du sol, restent, puis rentrent.
func _faire_pousser_les_ronces(centre: Vector3) -> void:
	var racine := Node3D.new()
	_heros.get_parent().add_child(racine)
	racine.global_position = centre
	var matiere := StandardMaterial3D.new()
	matiere.albedo_color = Color(0.12, 0.05, 0.04)
	matiere.roughness = 0.6
	matiere.emission_enabled = true
	matiere.emission = FRUITS["ronce"]["couleur"]
	matiere.emission_energy_multiplier = 0.05
	for i: int in RONCES_NOMBRE:
		var hauteur: float = randf_range(1.1, 2.2)
		var forme := CylinderMesh.new()
		forme.top_radius = 0.0
		forme.bottom_radius = randf_range(0.10, 0.18)
		forme.height = hauteur
		forme.radial_segments = 5
		forme.material = matiere
		var epine := MeshInstance3D.new()
		epine.mesh = forme
		racine.add_child(epine)
		# Rangées en cercle, penchées vers l'extérieur.
		var angle: float = TAU * i / RONCES_NOMBRE + randf_range(-0.15, 0.15)
		var distance: float = randf_range(RONCES_RAYON * 0.35, RONCES_RAYON * 0.95)
		var dehors: Vector3 = Vector3(cos(angle), 0.0, sin(angle))
		epine.position = dehors * distance + Vector3.DOWN * hauteur
		epine.rotation = Vector3(dehors.z, 0.0, -dehors.x) * randf_range(0.2, 0.5)
		var pousse: Tween = epine.create_tween()
		pousse.tween_interval(randf_range(0.0, 0.08))
		pousse.tween_property(epine, "position:y", hauteur * 0.45, 0.12) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pousse.tween_interval(RONCES_DUREE)
		pousse.tween_property(epine, "position:y", -hauteur, 0.35)
	get_tree().create_timer(RONCES_DUREE + 1.0).timeout.connect(racine.queue_free)

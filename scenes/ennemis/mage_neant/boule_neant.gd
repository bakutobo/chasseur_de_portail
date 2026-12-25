extends Area3D
class_name BouleNeant
## BouleNeant : le projectile du Mage du néant.
##
## Elle vole tout droit. Trois fins possibles :
##   - elle touche un mur ou vit trop longtemps : elle disparaît ;
##   - elle touche le héros : il reçoit le coup (sauf s'il esquive) ;
##   - le héros la contre : elle repart vers le mage qui l'a lancée, plus vite,
##     et c'est lui (ou une autre créature sur le chemin) qui prend le coup.
##
## Comment elle sait qu'elle a été contrée : elle se déclare elle-même comme
## `attaquant` du coup. Quand le héros réussit un contre, il annonce
## `Evenements.contre_reussi(attaquant)`. Si cet attaquant, c'est elle, elle
## fait demi-tour. Le héros n'a donc rien de spécial à savoir sur les boules.
##
## À quoi elle ressemble : un coeur noir dans un halo violet, trois éclats de
## cristal qui tournent autour, et une traînée derrière elle. Quand elle
## touche quelque chose, elle éclate en étincelles (`_eclater`).
##
## Couches (ARCHITECTURE.md, section 7) : elle est sur `coups_ennemis` et
## regarde `monde` + `heros`. Une fois renvoyée, elle regarde `monde` + `ennemis`.

const VITESSE: float = 14.0
const DUREE_DE_VIE: float = 2.5
## Une fois renvoyée.
const MULTIPLICATEUR_VITESSE_RENVOI: float = 1.6
const DEGATS_RENVOI: int = 6
const RECUL_RENVOI: float = 16.0
const ETOURDISSEMENT_RENVOI: float = 1.0
const ARRET_IMAGE_RENVOI: float = 0.07
const COULEUR_RENVOI: Color = Color("66ffff")
const MASQUE_MONDE: int = 1
## Les éclats de cristal font ce nombre de tours par seconde autour du coeur.
const TOURS_PAR_SECONDE: float = 1.6
## Elle rejoint sa hauteur de vol à cette vitesse (mètres par seconde).
const VITESSE_DE_DESCENTE: float = 5.0
## Les étincelles quand elle éclate.
const NOMBRE_D_ETINCELLES: int = 18
const DUREE_DES_ETINCELLES: float = 0.35

var _direction: Vector3 = Vector3.FORWARD
var _degats: int = 1
var _recul: float = 0.0
var _lanceur: Node3D = null
var _nom: StringName = &""   # La clé de ce coup (voir `Coup.nom`).
var _temps_restant: float = DUREE_DE_VIE
var _est_renvoyee: bool = false
var _hauteur_de_vol: float = INF   # INF = elle garde sa hauteur de départ.
var _age: float = 0.0

@onready var _boule: MeshInstance3D = $Boule
@onready var _lumiere: OmniLight3D = $Lumiere
## Les ondes de lame du boss sont aussi des boules, mais plates : elles n'ont ni
## éclats ni traînée.
@onready var _eclats: Node3D = get_node_or_null(^"Eclats")
@onready var _trainee: CPUParticles3D = get_node_or_null(^"Trainee")


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	Evenements.contre_reussi.connect(_on_contre_reussi)


func _physics_process(delta: float) -> void:
	global_position += _direction * VITESSE * delta \
			* (MULTIPLICATEUR_VITESSE_RENVOI if _est_renvoyee else 1.0)
	# Partie du bâton, elle descend (ou monte) jusqu'à sa hauteur de vol.
	if _hauteur_de_vol != INF:
		global_position.y = move_toward(global_position.y, _hauteur_de_vol,
				VITESSE_DE_DESCENTE * delta)
	_temps_restant -= delta
	if _temps_restant <= 0.0:
		queue_free()


func _process(delta: float) -> void:
	# Pour la vue seulement : les éclats tournent, le halo bat comme un coeur.
	if _eclats == null:
		return
	_age += delta
	_eclats.rotate(_direction, TAU * TOURS_PAR_SECONDE * delta)
	_boule.scale = Vector3.ONE * (1.0 + sin(_age * 18.0) * 0.1)


## Donne la hauteur à laquelle elle doit voler (celle de la poitrine du héros).
func viser_la_hauteur(hauteur: float) -> void:
	_hauteur_de_vol = hauteur


# Elle disparaît dans une gerbe d'étincelles. Les étincelles sont posées dans
# la zone, pas dans la boule : elles lui survivent un instant.
func _eclater() -> void:
	Sons.jouer("magie_impact", global_position)
	var gerbe := CPUParticles3D.new()
	gerbe.one_shot = true
	gerbe.explosiveness = 1.0
	gerbe.amount = NOMBRE_D_ETINCELLES
	gerbe.lifetime = DUREE_DES_ETINCELLES
	gerbe.spread = 180.0
	gerbe.gravity = Vector3.ZERO
	gerbe.initial_velocity_min = 3.0
	gerbe.initial_velocity_max = 6.0
	gerbe.scale_amount_min = 0.3
	gerbe.scale_amount_max = 0.7
	gerbe.mesh = _trainee.mesh if _trainee != null else _une_etincelle()
	gerbe.material_override = _boule.get_surface_override_material(0)
	get_parent().add_child(gerbe)
	gerbe.global_position = global_position
	gerbe.emitting = true
	get_tree().create_timer(DUREE_DES_ETINCELLES + 0.2).timeout.connect(gerbe.queue_free)
	queue_free()


func _une_etincelle() -> Mesh:
	var etincelle := SphereMesh.new()
	etincelle.radius = 0.12
	etincelle.height = 0.24
	etincelle.radial_segments = 8
	etincelle.rings = 4
	return etincelle


## Lance la boule vers `direction`. À appeler une fois la boule posée au départ.
func lancer(direction: Vector3, degats: int, recul: float, lanceur: Node3D, nom: StringName = &"") -> void:
	_direction = direction.normalized()
	_degats = degats
	_recul = recul
	_lanceur = lanceur
	_nom = nom


## La créature qui l'a lancée, ou `null` si elle n'est plus là.
func lanceur() -> Node3D:
	return _lanceur if is_instance_valid(_lanceur) else null


func _on_body_entered(corps: Node3D) -> void:
	if not corps.has_method("recevoir_coup"):
		_eclater()  # Un mur, un pilier.
		return

	var coup: Coup = Coup.new()
	coup.direction = _direction
	coup.attaquant = self

	if _est_renvoyee:
		# Elle revient sur une créature : c'est la riposte du héros.
		coup.degats = DEGATS_RENVOI
		coup.force_recul = RECUL_RENVOI
		coup.etourdissement = ETOURDISSEMENT_RENVOI
		coup.est_contre = true
		corps.recevoir_coup(coup)
		GelDeCoup.figer([corps], ARRET_IMAGE_RENVOI)
		Evenements.coup_porte.emit(coup, corps)  # Chiffre de dégâts, compteur de coups.
		_eclater()
		return

	coup.degats = _degats
	coup.force_recul = _recul
	coup.nom = _nom
	corps.recevoir_coup(coup)
	# Si le héros était en garde, `_on_contre_reussi` vient de la renvoyer.
	if not _est_renvoyee:
		_eclater()


func _on_contre_reussi(attaquant: Node3D) -> void:
	if attaquant != self:
		return
	_est_renvoyee = true
	_temps_restant = DUREE_DE_VIE
	# Elle repart vers le mage s'il est encore là, sinon tout droit en arrière.
	_direction = -_direction
	if is_instance_valid(_lanceur):
		var vers_lanceur: Vector3 = _lanceur.global_position - global_position
		vers_lanceur.y = 0.0
		if vers_lanceur.length() > 0.1:
			_direction = vers_lanceur.normalized()
	collision_mask = MASQUE_MONDE | ZonesTouche.MASQUE_ENNEMIS
	var matiere: StandardMaterial3D = _boule.get_surface_override_material(0)
	matiere.albedo_color = COULEUR_RENVOI
	matiere.emission = COULEUR_RENVOI
	_lumiere.light_color = COULEUR_RENVOI

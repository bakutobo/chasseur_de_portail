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

var _direction: Vector3 = Vector3.FORWARD
var _degats: int = 1
var _recul: float = 0.0
var _lanceur: Node3D = null
var _temps_restant: float = DUREE_DE_VIE
var _est_renvoyee: bool = false

@onready var _boule: MeshInstance3D = $Boule
@onready var _lumiere: OmniLight3D = $Lumiere


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	Evenements.contre_reussi.connect(_on_contre_reussi)


func _physics_process(delta: float) -> void:
	global_position += _direction * VITESSE * delta \
			* (MULTIPLICATEUR_VITESSE_RENVOI if _est_renvoyee else 1.0)
	_temps_restant -= delta
	if _temps_restant <= 0.0:
		queue_free()


## Lance la boule vers `direction`. À appeler une fois la boule posée au départ.
func lancer(direction: Vector3, degats: int, recul: float, lanceur: Node3D) -> void:
	_direction = direction.normalized()
	_degats = degats
	_recul = recul
	_lanceur = lanceur


func _on_body_entered(corps: Node3D) -> void:
	if not corps.has_method("recevoir_coup"):
		queue_free()  # Un mur, un pilier.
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
		Rythme.figer(ARRET_IMAGE_RENVOI)
		Evenements.coup_porte.emit(coup, corps)  # Chiffre de dégâts, compteur de coups.
		queue_free()
		return

	coup.degats = _degats
	coup.force_recul = _recul
	corps.recevoir_coup(coup)
	# Si le héros était en garde, `_on_contre_reussi` vient de la renvoyer.
	if not _est_renvoyee:
		queue_free()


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

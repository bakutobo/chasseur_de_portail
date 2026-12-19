extends CharacterBody3D
class_name Ennemi
## Ennemi : ce que toutes les créatures ont en commun quand elles prennent un coup.
##
## Ce script n'a pas de scène à lui. C'est une base : le mannequin, puis les
## créatures et les boss, écrivent `extends Ennemi` et héritent de tout ce
## qui est ici. Ils n'ont plus qu'à ajouter ce qui leur est propre.
##
## Ce que la base sait faire :
##   - perdre des points de vie et mourir ;
##   - reculer quand elle est frappée (le recul s'arrête peu à peu) ;
##   - rester sonnée un moment (étourdissement) ;
##   - décoller puis retomber (uppercut).
##
## Pour frapper un ennemi, on lui envoie une fiche : `ennemi.recevoir_coup(coup)`.
##
## Dans la scène d'un ennemi : couche de collision `ennemis`, masque `monde`,
## et le groupe `ennemis` (voir ARCHITECTURE.md, sections 7 et 8).

## Annoncé à chaque coup reçu.
signal blesse(coup: Coup)
## Annoncé quand les points de vie tombent à 0.
signal mort

const GRAVITE: float = 28.0
## Plus ce chiffre est grand, plus le recul s'arrête vite.
const FREINAGE_RECUL: float = 8.0
## Une créature projetée en l'air reste sonnée un peu après être retombée.
const ETOURDISSEMENT_APRES_VOL: float = 0.4

@export var points_de_vie_max: int = 20
## Multiplie le recul. 1 = normal, 0.2 = presque inarrêtable, 0 = ne recule jamais (boss).
@export var facteur_recul: float = 1.0
## Les boss ne peuvent être ni étourdis, ni projetés en l'air.
@export var peut_etre_etourdi: bool = true
@export var peut_etre_projete: bool = true

var points_de_vie: int = 0
var est_mort: bool = false
## Vrai tant que la créature est sonnée : elle ne doit rien faire.
var est_etourdi: bool:
	get:
		return _temps_etourdi > 0.0
## La vitesse que la créature veut avoir (marcher, charger...). Le recul s'y ajoute.
var vitesse_voulue: Vector3 = Vector3.ZERO

var _recul: Vector3 = Vector3.ZERO
var _temps_etourdi: float = 0.0
var _gravite_actuelle: float = GRAVITE


func _ready() -> void:
	points_de_vie = points_de_vie_max


func _physics_process(delta: float) -> void:
	_temps_etourdi = maxf(0.0, _temps_etourdi - delta)
	_agir(delta)

	# Le recul diminue un peu à chaque image, jusqu'à s'arrêter.
	_recul *= exp(-FREINAGE_RECUL * delta)
	velocity.x = vitesse_voulue.x + _recul.x
	velocity.z = vitesse_voulue.z + _recul.z

	if is_on_floor() and velocity.y <= 0.0:
		velocity.y = 0.0
		_gravite_actuelle = GRAVITE
	else:
		velocity.y -= _gravite_actuelle * delta
	move_and_slide()


## Encaisse un coup. Répond vrai si ce coup a achevé la créature.
func recevoir_coup(coup: Coup) -> bool:
	if est_mort:
		return false

	points_de_vie = maxi(0, points_de_vie - coup.degats)
	_recul = coup.direction * coup.force_recul * facteur_recul

	if coup.etourdissement > 0.0 and peut_etre_etourdi:
		_temps_etourdi = maxf(_temps_etourdi, coup.etourdissement)
	if coup.hauteur_projection > 0.0 and peut_etre_etourdi:
		_temps_etourdi = maxf(_temps_etourdi, coup.duree_projection + ETOURDISSEMENT_APRES_VOL)
		if peut_etre_projete:
			_decoller(coup.hauteur_projection, coup.duree_projection)

	blesse.emit(coup)
	_quand_blesse(coup)

	if points_de_vie == 0:
		est_mort = true
		mort.emit()
		_quand_mort(coup)
		return true
	return false


## La direction dans laquelle la créature regarde.
func direction_regard() -> Vector3:
	return -global_basis.z


# --- À réécrire dans chaque créature (« override ») ------------------------

# Ce que la créature fait à chaque image (se déplacer, préparer une attaque).
func _agir(_delta: float) -> void:
	pass


# Sa réaction quand elle prend un coup (clignoter, pencher...).
func _quand_blesse(_coup: Coup) -> void:
	pass


# Ce qui se passe quand elle meurt.
func _quand_mort(_coup: Coup) -> void:
	pass


# --- Privé -----------------------------------------------------------------

# Pour monter à `hauteur` et retomber en `duree` secondes, on calcule la
# vitesse de départ et la gravité qui donnent exactement ce saut.
func _decoller(hauteur: float, duree: float) -> void:
	_gravite_actuelle = 8.0 * hauteur / (duree * duree)
	velocity.y = 4.0 * hauteur / duree

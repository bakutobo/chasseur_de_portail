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
##   - perdre l'équilibre si elle prend trop de coups de suite ;
##   - décoller puis retomber (uppercut) ;
##   - les effets des pouvoirs du héros : être ralentie, geler, saigner, chanceler,
##     être tirée, tomber dans un portail et retomber du ciel.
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
## La taille d'une créature dont on ne trouve pas la forme de collision.
const TAILLE_SANS_COLLISION: float = 1.8
## Plus ce chiffre est grand, plus le recul s'arrête vite.
const FREINAGE_RECUL: float = 8.0
## Une créature projetée en l'air reste sonnée un peu après être retombée.
const ETOURDISSEMENT_APRES_VOL: float = 0.4
## L'équilibre : chaque coup le fait baisser (de la force de son recul). À bout
## d'équilibre, la créature chancelle : elle est sonnée un moment et recule
## bien plus fort.
## Comme dans Elden Ring, il ne revient qu'après un moment sans être touchée,
## puis il remonte vite : une série de coups rapprochés finit donc toujours
## par la faire chanceler, des coups espacés jamais.
const DELAI_AVANT_RETOUR_DE_L_EQUILIBRE: float = 1.5
const RETOUR_DE_L_EQUILIBRE: float = 6.0
const DUREE_DESEQUILIBRE: float = 0.8
const RECUL_DESEQUILIBRE: float = 2.2
## Un coup sans recul compte quand même un peu.
const POIDS_MINIMAL_D_UN_COUP: float = 1.0
## Le saignement fait perdre ses PV par petits morceaux, toutes les 0,5 s.
const INTERVALLE_SAIGNEMENT: float = 0.5
## Tomber dans un portail (Effondrement) : on s'enfonce en tant de secondes.
const DUREE_ENFONCEMENT: float = 0.35
const PROFONDEUR_ENFONCEMENT: float = 2.5
## Sortie de la glace (Fruit de Givre), elle reste sonnée un instant.
const ETOURDISSEMENT_APRES_LE_GEL: float = 0.35

@export var points_de_vie_max: int = 20
## Multiplie le recul. 1 = normal, 0.2 = presque inarrêtable, 0 = ne recule jamais (boss).
@export var facteur_recul: float = 1.0
## Les boss ne peuvent être ni étourdis, ni projetés en l'air.
@export var peut_etre_etourdi: bool = true
@export var peut_etre_projete: bool = true
## Ce qu'il faut encaisser d'affilée pour perdre l'équilibre. Un coup d'épée
## pèse 3 à 6. Petit = chancelle vite, grand = solide, 0 = jamais.
@export var equilibre: float = 7.0
## Combien de secondes elle reste sonnée quand son équilibre casse. Plus long
## pour une grosse bête : c'est le moment de la punir.
@export var duree_desequilibre: float = DUREE_DESEQUILIBRE

var points_de_vie: int = 0
var est_mort: bool = false
## Vrai tant que la créature est sonnée : elle ne doit rien faire.
var est_etourdi: bool:
	get:
		return _temps_etourdi > 0.0
## Vrai tant qu'elle est prise dans la glace : elle ne fait plus un geste.
var est_gelee: bool:
	get:
		return _temps_gel > 0.0
## Vrai tant que des racines la tiennent : elle se débat sur place.
var est_retenue: bool:
	get:
		return _temps_retenue > 0.0
## La vitesse que la créature veut avoir (marcher, charger...). Le recul s'y ajoute.
var vitesse_voulue: Vector3 = Vector3.ZERO

var _recul: Vector3 = Vector3.ZERO
var _temps_etourdi: float = 0.0
var _desequilibre: float = 0.0
var _temps_depuis_le_dernier_coup: float = 0.0
var _gravite_actuelle: float = GRAVITE
# Les effets des pouvoirs (voir « Effets des pouvoirs » plus bas).
var _temps_ralenti: float = 0.0
var _temps_gel: float = 0.0
var _temps_retenue: float = 0.0
var _facteur_ralenti: float = 1.0
var _saignement_restant: float = 0.0
var _saignement_par_seconde: float = 0.0
var _saignement_cumule: float = 0.0
var _temps_avant_saignement: float = 0.0
var _saigneur: Node3D = null
## Vrai pendant qu'elle est « dans » un portail (elle n'est plus dans le monde).
var est_absente: bool = false


func _ready() -> void:
	points_de_vie = points_de_vie_max


func _physics_process(delta: float) -> void:
	# Arrêt sur image d'un coup (voir `GelDeCoup`) : elle ne fait plus rien.
	if GelDeCoup.est_fige(self):
		return
	_temps_etourdi = maxf(0.0, _temps_etourdi - delta)
	_temps_depuis_le_dernier_coup += delta
	if _temps_depuis_le_dernier_coup >= DELAI_AVANT_RETOUR_DE_L_EQUILIBRE:
		_desequilibre = maxf(0.0, _desequilibre - RETOUR_DE_L_EQUILIBRE * delta)
	_temps_ralenti = maxf(0.0, _temps_ralenti - delta)
	_faire_saigner(delta)
	if est_gelee:
		vitesse_voulue = Vector3.ZERO
		_temps_gel -= delta
		if _temps_gel <= 0.0:
			degeler()
	else:
		_agir(delta)

	# Le recul diminue un peu à chaque image, jusqu'à s'arrêter.
	_recul *= exp(-FREINAGE_RECUL * delta)
	_temps_retenue = maxf(0.0, _temps_retenue - delta)
	if est_retenue:
		_recul = Vector3.ZERO      # Les racines la tiennent.
	var lenteur: float = _facteur_ralenti if _temps_ralenti > 0.0 else 1.0
	velocity.x = vitesse_voulue.x * lenteur + _recul.x
	velocity.z = vitesse_voulue.z * lenteur + _recul.z

	if is_on_floor() and velocity.y <= 0.0:
		velocity.y = 0.0
		_gravite_actuelle = GRAVITE
	else:
		velocity.y -= _gravite_actuelle * delta
	move_and_slide()


## Sa hauteur, lue sur sa forme de collision.
func taille_du_corps() -> float:
	for enfant: Node in get_children():
		var collision: CollisionShape3D = enfant as CollisionShape3D
		if collision == null:
			continue
		var forme: Shape3D = collision.shape
		if forme is CapsuleShape3D:
			return collision.position.y + (forme as CapsuleShape3D).height * 0.5
		if forme is CylinderShape3D:
			return collision.position.y + (forme as CylinderShape3D).height * 0.5
		if forme is BoxShape3D:
			return collision.position.y + (forme as BoxShape3D).size.y * 0.5
	return TAILLE_SANS_COLLISION


## Encaisse un coup. Répond vrai si ce coup a achevé la créature.
func recevoir_coup(coup: Coup) -> bool:
	if est_mort:
		return false

	points_de_vie = maxi(0, points_de_vie - coup.degats)
	if coup.est_sans_reaction:
		# Un saignement : des PV en moins, et c'est tout.
		blesse.emit(coup)
		_quand_blesse(coup)
		return _verifier_la_mort(coup)
	_recul = coup.direction * coup.force_recul * facteur_recul

	# Trop de coups de suite : elle perd l'équilibre.
	_desequilibre += maxf(POIDS_MINIMAL_D_UN_COUP, coup.force_recul)
	_temps_depuis_le_dernier_coup = 0.0
	if equilibre > 0.0 and peut_etre_etourdi and _desequilibre >= equilibre:
		_desequilibre = 0.0
		_temps_etourdi = maxf(_temps_etourdi, duree_desequilibre)
		_recul *= RECUL_DESEQUILIBRE

	if coup.etourdissement > 0.0 and peut_etre_etourdi:
		_temps_etourdi = maxf(_temps_etourdi, coup.etourdissement)
	if coup.hauteur_projection > 0.0 and peut_etre_etourdi:
		_temps_etourdi = maxf(_temps_etourdi, coup.duree_projection + ETOURDISSEMENT_APRES_VOL)
		if peut_etre_projete:
			_decoller(coup.hauteur_projection, coup.duree_projection)

	blesse.emit(coup)
	_quand_blesse(coup)
	return _verifier_la_mort(coup)


## Vrai si c'est une grosse bête (Colosse, boss) : on ne la tire pas, on ne
## la fait pas tomber dans un portail.
func est_lourde() -> bool:
	return facteur_recul < 0.5 or equilibre >= 12.0


# --- Effets des pouvoirs ----------------------------------------------------

## Elle avance moins vite pendant `duree` secondes (`facteur` : 0,4 = 40 % de sa vitesse).
func ralentir(facteur: float, duree: float) -> void:
	_facteur_ralenti = facteur if _temps_ralenti <= 0.0 else minf(_facteur_ralenti, facteur)
	_temps_ralenti = maxf(_temps_ralenti, duree)


## Elle est prise dans la glace pendant `duree` secondes. Répond faux si c'est
## impossible : une grosse bête ou un boss ne gèle pas.
func geler(duree: float) -> bool:
	if est_mort or est_absente or est_lourde() or not peut_etre_etourdi:
		return false
	_temps_gel = maxf(_temps_gel, duree)
	_recul = Vector3.ZERO   # La glace la tient au sol.
	_temps_etourdi = maxf(_temps_etourdi, duree + ETOURDISSEMENT_APRES_LE_GEL)
	_quand_gelee(true)
	return true


## La glace casse, ou fond.
func degeler() -> void:
	_temps_gel = 0.0
	_temps_etourdi = minf(_temps_etourdi, ETOURDISSEMENT_APRES_LE_GEL)
	_quand_gelee(false)


## Des racines la tiennent sur place pendant `duree` secondes : elle ne bouge
## plus et n'attaque plus. Répond faux si c'est impossible (grosse bête, boss).
func retenir(duree: float) -> bool:
	if est_mort or est_absente or est_lourde() or not peut_etre_etourdi:
		return false
	_temps_retenue = maxf(_temps_retenue, duree)
	_temps_etourdi = maxf(_temps_etourdi, duree)
	return true


## Les racines la lâchent.
func liberer() -> void:
	if not est_retenue:
		return
	_temps_retenue = 0.0
	_temps_etourdi = minf(_temps_etourdi, ETOURDISSEMENT_APRES_LE_GEL)


## Elle perd `degats_par_seconde` PV chaque seconde, pendant `duree` secondes.
## Un nouveau saignement remplace l'ancien (ils ne s'ajoutent pas).
func saigner(degats_par_seconde: float, duree: float, attaquant: Node3D = null) -> void:
	if est_mort:
		return
	if _saignement_restant <= 0.0:
		_temps_avant_saignement = INTERVALLE_SAIGNEMENT
	_saignement_par_seconde = degats_par_seconde
	_saignement_restant = duree
	_saigneur = attaquant


## Vrai tant qu'elle saigne.
func saigne() -> bool:
	return _saignement_restant > 0.0


## Elle chancelle tout de suite, comme si son équilibre était à bout.
func faire_chanceler(direction: Vector3, force: float = 4.0) -> void:
	if est_mort or not peut_etre_etourdi:
		return
	_desequilibre = 0.0
	_temps_etourdi = maxf(_temps_etourdi, duree_desequilibre * 1.5)
	_recul = direction * force * maxf(facteur_recul, 0.3)


## Un portail s'ouvre sous ses pieds : elle s'y enfonce, disparaît, et
## retombe du ciel `absence` secondes plus tard, de `hauteur` mètres.
## `atterrissage` : le coup qu'elle prend en touchant le sol.
func tomber_dans_un_portail(absence: float, hauteur: float, atterrissage: Coup) -> void:
	if est_mort or est_absente:
		return
	est_absente = true
	var couche: int = collision_layer
	collision_layer = 0
	var depart: Vector3 = global_position
	process_mode = Node.PROCESS_MODE_DISABLED
	var chute: Tween = create_tween()
	chute.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	chute.bind_node(get_parent())
	chute.tween_property(self, "global_position", depart + Vector3.DOWN * PROFONDEUR_ENFONCEMENT,
			DUREE_ENFONCEMENT).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	chute.tween_callback(hide)
	chute.tween_interval(absence)
	chute.tween_callback(_revenir_du_ciel.bind(depart, hauteur, couche, atterrissage))


func _revenir_du_ciel(depart: Vector3, hauteur: float, couche: int, atterrissage: Coup) -> void:
	global_position = depart + Vector3.UP * hauteur
	velocity = Vector3.ZERO
	_recul = Vector3.ZERO
	_gravite_actuelle = GRAVITE
	collision_layer = couche
	est_absente = false
	show()
	process_mode = Node.PROCESS_MODE_INHERIT
	# Le temps de la chute : hauteur = gravité × temps² / 2.
	var duree_de_chute: float = sqrt(2.0 * hauteur / GRAVITE)
	get_tree().create_timer(duree_de_chute, false, true).timeout.connect(
			_atterrir_lourdement.bind(atterrissage))


func _atterrir_lourdement(atterrissage: Coup) -> void:
	if est_mort:
		return
	recevoir_coup(atterrissage)
	Evenements.coup_porte.emit(atterrissage, self)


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


# Elle vient d'être prise dans la glace (`vrai`), ou elle en sort (`faux`).
func _quand_gelee(_est_prise: bool) -> void:
	pass


# Ce qui se passe quand elle meurt.
func _quand_mort(_coup: Coup) -> void:
	pass


# --- Privé -----------------------------------------------------------------

func _verifier_la_mort(coup: Coup) -> bool:
	if points_de_vie == 0:
		est_mort = true
		_saignement_restant = 0.0
		_temps_gel = 0.0
		mort.emit()
		_quand_mort(coup)
		return true
	return false


# Le saignement : toutes les 0,5 s, elle perd les PV accumulés.
func _faire_saigner(delta: float) -> void:
	if _saignement_restant <= 0.0 or est_mort:
		return
	_saignement_restant -= delta
	_saignement_cumule += _saignement_par_seconde * delta
	_temps_avant_saignement -= delta
	if _temps_avant_saignement > 0.0 or _saignement_cumule < 1.0:
		return
	_temps_avant_saignement = INTERVALLE_SAIGNEMENT
	var goutte: Coup = Coup.new()
	goutte.degats = floori(_saignement_cumule)
	_saignement_cumule -= goutte.degats
	goutte.est_sans_reaction = true
	goutte.attaquant = _saigneur if is_instance_valid(_saigneur) else null
	recevoir_coup(goutte)
	Evenements.coup_porte.emit(goutte, self)

# Pour monter à `hauteur` et retomber en `duree` secondes, on calcule la
# vitesse de départ et la gravité qui donnent exactement ce saut.
func _decoller(hauteur: float, duree: float) -> void:
	_gravite_actuelle = 8.0 * hauteur / (duree * duree)
	velocity.y = 4.0 * hauteur / duree

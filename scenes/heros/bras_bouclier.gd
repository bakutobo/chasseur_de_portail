extends BrasArme
class_name BrasBouclier
## BrasBouclier : le bras qui tient le bouclier levé (voir `BrasArme`).
##
## En plus de la pose, il montre la fatigue (voir `FatigueBouclier`) : le bras
## descend un peu, puis se met à trembler quand il va bientôt céder. Et à chaque
## coup arrêté, le bouclier est repoussé vers le corps, puis revient. Quand le bras
## cède, il est jeté de côté : la garde est grande ouverte.

const EPAULE: StringName = &"LeftUpperArm"
const AVANT_BRAS: StringName = &"LeftLowerArm"
## Les angles, en radians. Le tremblement mélange deux battements par seconde,
## pour ne pas être régulier.
const DESCENTE: float = 0.16
const TREMBLEMENT: float = 0.05
const BATTEMENTS: Vector2 = Vector2(9.0, 14.5)
const RECUL_DU_CHOC: float = 0.35
const DUREE_DU_CHOC: float = 0.28
## Le bras jeté de côté : vers l'extérieur, puis vers le bas. Il part d'un coup,
## et pend de plus en plus.
const OUVERTURE: float = 1.25
const CHUTE: float = 0.75
const DUREE_POUR_S_OUVRIR: float = 0.12
const DUREE_POUR_SE_REFERMER: float = 0.35

var _fatigue: float = 0.0
var _tremblement: float = 0.0
var _temps: float = 0.0
var _choc: float = 0.0
var _ouverture: float = 0.0
var _chute: float = 0.0
var _est_ouvert: bool = false


func avancer(delta: float) -> void:
	_temps += delta
	_choc = move_toward(_choc, 0.0, delta / DUREE_DU_CHOC)
	var duree: float = DUREE_POUR_S_OUVRIR if _est_ouvert else DUREE_POUR_SE_REFERMER
	_ouverture = move_toward(_ouverture, 1.0 if _est_ouvert else 0.0, delta / duree)
	_chute = move_toward(_chute, 1.0 if _est_ouvert else 0.0,
			delta / (FatigueBouclier.DUREE_OUVERT if _est_ouvert else duree))


func montrer_la_fatigue(bras: FatigueBouclier) -> void:
	_est_ouvert = bras.est_ouvert
	_fatigue = bras.fatigue
	_tremblement = smoothstep(FatigueBouclier.SEUIL_PRESQUE_A_BOUT - 0.1, 1.0, bras.fatigue)


## Un coup vient de taper dessus. `force` : 1 pour un gros coup.
func recevoir_un_choc(force: float) -> void:
	_choc = clampf(force, 0.4, 1.0)


func _process_modification() -> void:
	super()
	var secousse := Vector2(sin(_temps * TAU * BATTEMENTS.x), sin(_temps * TAU * BATTEMENTS.y + 1.0))
	secousse *= _tremblement * TREMBLEMENT
	# Autour de l'axe qui va de gauche à droite : tout le bras monte ou descend.
	_tourner(EPAULE, Vector3.RIGHT, _fatigue * DESCENTE + secousse.x + secousse.y * 0.5)
	if _ouverture > 0.0:
		var part: float = ease(_ouverture, 0.4)
		_tourner(EPAULE, Vector3.UP, OUVERTURE * part)
		_tourner(EPAULE, Vector3.BACK, -CHUTE * (0.25 * part + 0.75 * smoothstep(0.0, 1.0, _chute)))
	# Autour de la verticale : l'avant-bras est repoussé vers la poitrine.
	_tourner(AVANT_BRAS, Vector3.UP, _choc * _choc * RECUL_DU_CHOC + secousse.y)


# Tourne un os autour d'un axe du squelette (X = sa gauche, Y = le haut, Z = devant).
func _tourner(nom: StringName, axe: Vector3, angle: float) -> void:
	var squelette: Skeleton3D = get_skeleton()
	var numero_os: int = squelette.find_bone(nom)
	var parent: Basis = squelette.get_bone_global_pose(squelette.get_bone_parent(numero_os)).basis.orthonormalized()
	var tourne := Quaternion((parent.inverse() * axe).normalized(), angle)
	squelette.set_bone_pose_rotation(numero_os, tourne * squelette.get_bone_pose_rotation(numero_os))

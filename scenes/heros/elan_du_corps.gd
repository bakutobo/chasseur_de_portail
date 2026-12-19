extends SkeletonModifier3D
class_name ElanDuCorps
## ElanDuCorps : fait participer tout le corps à un coup de poing.
##
## Les coups de poing des packs sont animés sur place et presque sans le
## corps : seul le bras part. Un vrai coup de poing vient des jambes et des
## hanches. Ce nœud ajoute donc, par-dessus le geste du pack :
##   1. LE PAS : le pied gauche part devant, la jambe droite s'étire en
##      fente, puis le pied droit revient sous le corps ;
##   2. LA ROTATION : le héros arme en tournant les hanches et le buste d'un
##      côté, puis il les lance de l'autre côté au moment de frapper ;
##   3. LA FLEXION : il plie les genoux en armant, et pousse sur ses jambes
##      en frappant ;
##   4. L'UPPERCUT : pour ce coup-là, le poing droit part de la hanche et
##      monte jusqu'au menton de l'adversaire.
## Les réglages de chaque coup sont dans sa fiche (`coup_arme.gd`).
##
## Ce nœud ne plie ni les jambes ni le bras lui-même : il déplace des cibles,
## et des nœuds `TwoBoneIK3D` de Godot plient chaque membre vers sa cible.
## Les pieds restent ainsi plantés au sol pendant que le bassin tourne.

## Le pied de devant est posé à ce moment du pas (0 = début, 1 = coup porté).
const FIN_DU_PIED_AVANT: float = 0.7
## Le pied de derrière quitte le sol à ce moment, et met ce temps à revenir.
const DEPART_DU_PIED_ARRIERE: float = 0.8
const DUREE_DU_RETOUR: float = 0.22
## De combien chaque pied se lève pendant son pas, en mètres.
const HAUTEUR_PIED_AVANT: float = 0.1
const HAUTEUR_PIED_ARRIERE: float = 0.05
## Le héros arme pendant cette part du temps avant le coup (0,55 = un peu
## plus de la moitié), en tournant à l'envers de cette part de la rotation.
const PART_POUR_ARMER: float = 0.55
const PART_DE_ROTATION_POUR_ARMER: float = 0.45
## Il garde la pose du coup pendant ce temps, puis revient.
const TENUE_DU_COUP: float = 0.1
## Le buste tourne en plus des hanches (0,7 = 70 % de leur rotation en plus),
## et la tête tourne à l'envers pour continuer à regarder l'adversaire.
const PART_DU_BUSTE: float = 0.7
const PART_DE_LA_TETE: float = 0.85
## Les membres reprennent leur geste normal à cette vitesse, le coup fini.
const VITESSE_DE_FIN: float = 8.0
## L'uppercut : d'où part le poing et où il arrive, mesuré depuis le bassin.
## (X = vers la gauche du héros, Y = vers le haut, Z = devant lui.)
const DEPART_DE_L_UPPERCUT: Vector3 = Vector3(-0.3, -0.02, 0.12)
const ARRIVEE_DE_L_UPPERCUT: Vector3 = Vector3(-0.04, 0.66, 0.5)
const COUDE_DE_L_UPPERCUT: Vector3 = Vector3(-0.7, -0.4, -0.1)

var _coup: CoupArme = null
var _longueur_du_pas: float = 0.0
var _temps: float = 999.0    # Depuis combien de temps le coup a commencé.
var _jambes: Array[TwoBoneIK3D] = []
var _cibles: Array[Marker3D] = []
var _genoux: Array[Marker3D] = []
var _os_des_pieds: Array[int] = []
var _os_des_genoux: Array[int] = []
var _bras: TwoBoneIK3D = null
var _cible_du_poing: Marker3D = null
var _coude: Marker3D = null
var _os_du_bassin: int = -1
var _os_du_buste: int = -1
var _os_du_cou: int = -1


## À appeler une fois, quand ce nœud est dans le squelette.
func installer() -> void:
	var squelette: Skeleton3D = get_skeleton()
	_os_du_bassin = squelette.find_bone(&"Hips")
	_os_du_buste = squelette.find_bone(&"Chest")
	_os_du_cou = squelette.find_bone(&"Neck")
	_ajouter_une_jambe("Left")
	_ajouter_une_jambe("Right")
	_cible_du_poing = _ajouter_un_repere("CibleDuPoing")
	_coude = _ajouter_un_repere("CoudeUppercut")
	_bras = _ajouter_un_membre("BrasUppercut", "RightUpperArm", "RightLowerArm", "RightHand",
			_cible_du_poing, _coude)


## Lance l'élan d'un coup. `longueur_du_pas` : en mètres (0 = sur place).
func commencer(coup: CoupArme, longueur_du_pas: float) -> void:
	_coup = coup
	_longueur_du_pas = longueur_du_pas
	_temps = 0.0


## Arrête tout de suite (esquive, coup reçu...).
func arreter() -> void:
	_coup = null


## À appeler à chaque image.
func avancer(delta: float) -> void:
	_temps += delta
	if _coup != null and _temps >= _coup.duree:
		_coup = null
	for jambe: TwoBoneIK3D in _jambes:
		jambe.influence = 1.0 if _coup != null \
				else move_toward(jambe.influence, 0.0, VITESSE_DE_FIN * delta)
	# Le bras de l'uppercut : il prend la main en armant, la rend à la fin.
	var force_du_bras: float = 0.0
	if _coup != null and _coup.est_un_uppercut:
		var fin_de_la_tenue: float = _coup.moment_touche + TENUE_DU_COUP
		if _temps < fin_de_la_tenue:
			force_du_bras = clampf(_temps / (_coup.moment_touche * PART_POUR_ARMER), 0.0, 1.0)
		else:
			force_du_bras = 1.0 - clampf((_temps - fin_de_la_tenue)
					/ maxf(0.05, _coup.duree - fin_de_la_tenue), 0.0, 1.0)
	_bras.influence = force_du_bras if _coup != null \
			else move_toward(_bras.influence, 0.0, VITESSE_DE_FIN * delta)


# Godot appelle cette fonction à chaque image, juste après le geste en cours,
# et juste avant de plier les jambes et le bras vers leurs cibles.
func _process_modification() -> void:
	if _coup == null:
		return
	var squelette: Skeleton3D = get_skeleton()
	var moment_du_coup: float = maxf(0.05, _coup.moment_touche)

	# 1. Les pieds. On note où ils sont AVANT de toucher au bassin.
	var corps: float = clampf(_temps / moment_du_coup, 0.0, 1.0)
	var pied_avant: float = clampf(_temps / (moment_du_coup * FIN_DU_PIED_AVANT), 0.0, 1.0)
	var pied_arriere: float = clampf(
			(_temps - moment_du_coup * DEPART_DU_PIED_ARRIERE) / DUREE_DU_RETOUR, 0.0, 1.0)
	_placer_le_pied(squelette, 0, pied_avant, corps, HAUTEUR_PIED_AVANT)
	_placer_le_pied(squelette, 1, pied_arriere, corps, HAUTEUR_PIED_ARRIERE)

	# 2. Le bassin tourne et descend. `armer` monte de 0 à 1 puis redescend
	# pendant qu'il arme ; `frapper` monte de 0 à 1 au moment du coup, y reste
	# un instant, puis redescend jusqu'à la fin du geste.
	var fin_pour_armer: float = moment_du_coup * PART_POUR_ARMER
	var armer: float = smoothstep(0.0, fin_pour_armer, _temps) \
			* (1.0 - smoothstep(fin_pour_armer, moment_du_coup, _temps))
	var frapper: float = smoothstep(fin_pour_armer, moment_du_coup, _temps) \
			* (1.0 - smoothstep(moment_du_coup + TENUE_DU_COUP, _coup.duree, _temps))
	var angle: float = deg_to_rad(_coup.rotation_du_corps) \
			* (frapper - armer * PART_DE_ROTATION_POUR_ARMER)
	var bassin: Transform3D = squelette.get_bone_global_pose(_os_du_bassin)
	var bassin_du_geste: Vector3 = bassin.origin
	bassin.basis = Basis(Vector3.UP, angle) * bassin.basis
	bassin.origin.y -= _coup.flexion * armer
	squelette.set_bone_global_pose(_os_du_bassin, bassin)
	# Le buste tourne encore plus, la tête regarde toujours devant.
	_tourner(squelette, _os_du_buste, angle * PART_DU_BUSTE)
	_tourner(squelette, _os_du_cou, -angle * (1.0 + PART_DU_BUSTE) * PART_DE_LA_TETE)

	# 3. L'uppercut : le poing monte de la hanche au menton.
	if _coup.est_un_uppercut:
		_cible_du_poing.position = bassin_du_geste + DEPART_DE_L_UPPERCUT.lerp(
				ARRIVEE_DE_L_UPPERCUT, smoothstep(fin_pour_armer, moment_du_coup, _temps))
		_cible_du_poing.position.y -= _coup.flexion * armer
		_coude.position = bassin_du_geste + COUDE_DE_L_UPPERCUT


# Fait tourner un os sur lui-même, autour de la verticale.
func _tourner(squelette: Skeleton3D, os: int, angle: float) -> void:
	var pose: Transform3D = squelette.get_bone_global_pose(os)
	pose.basis = Basis(Vector3.UP, angle) * pose.basis
	squelette.set_bone_global_pose(os, pose)


# Place la cible d'un pied. Dans le geste, le pied suit le corps. On le décale
# donc de la différence entre son propre avancement et celui du corps : en
# avance, il part devant ; en retard, il reste planté au sol.
func _placer_le_pied(squelette: Skeleton3D, numero: int, pied: float, corps: float,
		hauteur: float) -> void:
	var position_du_geste: Vector3 = squelette.get_bone_global_pose(_os_des_pieds[numero]).origin
	var decalage: float = _longueur_du_pas * (smoothstep(0.0, 1.0, pied) - corps)
	var levee: float = sin(pied * PI) * hauteur if _longueur_du_pas > 0.0 else 0.0
	# Dans le squelette, Z pointe devant le héros et Y vers le haut.
	_cibles[numero].position = position_du_geste + Vector3(0.0, levee, decalage)
	# Le genou plie vers l'avant.
	_genoux[numero].position = squelette.get_bone_global_pose(_os_des_genoux[numero]).origin \
			+ Vector3(0.0, 0.0, 1.0)


func _ajouter_une_jambe(cote: String) -> void:
	var squelette: Skeleton3D = get_skeleton()
	var cible: Marker3D = _ajouter_un_repere("CiblePied" + cote)
	var genou: Marker3D = _ajouter_un_repere("Genou" + cote)
	_jambes.append(_ajouter_un_membre("Jambe" + cote, cote + "UpperLeg", cote + "LowerLeg",
			cote + "Foot", cible, genou))
	_cibles.append(cible)
	_genoux.append(genou)
	_os_des_pieds.append(squelette.find_bone(cote + "Foot"))
	_os_des_genoux.append(squelette.find_bone(cote + "LowerLeg"))


func _ajouter_un_repere(nom: String) -> Marker3D:
	var repere: Marker3D = Marker3D.new()
	repere.name = nom
	get_skeleton().add_child(repere)
	return repere


# Un membre que Godot plie tout seul : trois os (par exemple cuisse, tibia,
# pied), une cible à atteindre, et un repère qui dit de quel côté il plie.
func _ajouter_un_membre(nom: String, os_1: String, os_2: String, os_3: String,
		cible: Marker3D, pliure: Marker3D) -> TwoBoneIK3D:
	var membre: TwoBoneIK3D = TwoBoneIK3D.new()
	membre.name = nom
	membre.influence = 0.0
	get_skeleton().add_child(membre)
	membre.setting_count = 1
	membre.set_root_bone_name(0, os_1)
	membre.set_middle_bone_name(0, os_2)
	membre.set_end_bone_name(0, os_3)
	membre.set_target_node(0, membre.get_path_to(cible))
	membre.set_pole_node(0, membre.get_path_to(pliure))
	return membre

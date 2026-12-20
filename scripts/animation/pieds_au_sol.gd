extends SkeletonModifier3D
class_name PiedsAuSol
## PiedsAuSol : pose les pieds d'un personnage sur le vrai sol (marches,
## pentes, estrade), au lieu de les laisser flotter ou s'enfoncer.
##
## LE PROBLÈME. Le corps d'un personnage glisse sur une collision simple : une
## rampe invisible sous chaque escalier. Ses gestes, eux, ont été animés sur
## un sol plat. Dans un escalier, un pied entre dans la marche du dessus,
## l'autre flotte au-dessus de celle du dessous.
##
## L'IDÉE (« IK des pieds », comme dans les jeux professionnels). Après le
## geste, pour chaque pied :
##   1. un rayon part d'au-dessus du pied, vers le bas, et trouve le VRAI sol
##      (les marches qu'on voit : voir `SolDesPieds`) ;
##   2. on calcule de combien le pied doit monter ou descendre ;
##   3. si un pied doit descendre, tout le bassin descend d'autant (sinon la
##      jambe ne serait pas assez longue) ;
##   4. on plie la cuisse et le tibia pour que la cheville arrive pile au bon
##      endroit (deux os : un calcul de triangle, la « loi des cosinus ») ;
##   5. le pied s'incline un peu comme la pente.
## Tout bouge en douceur d'une image à l'autre (pas de saut brusque).
##
## Pendant un saut, une roulade ou un vol, on baisse `influence` : les pieds
## ne cherchent plus le sol.

## Les noms des os : chez le héros, puis chez les créatures (Rigify).
const NOMS_DES_OS: Dictionary = {
	"bassin": ["Hips", "DEF-hips"],
	"cuisse_G": ["LeftUpperLeg", "DEF-thigh.L"], "tibia_G": ["LeftLowerLeg", "DEF-shin.L"], "pied_G": ["LeftFoot", "DEF-foot.L"],
	"cuisse_D": ["RightUpperLeg", "DEF-thigh.R"], "tibia_D": ["RightLowerLeg", "DEF-shin.R"], "pied_D": ["RightFoot", "DEF-foot.R"],
}
## Le rayon cherche le sol de tant au-dessus à tant au-dessous du pied
## (en mètres, pour un personnage de taille normale).
const RAYON_AU_DESSUS: float = 0.6
const RAYON_AU_DESSOUS: float = 0.7
## Un pied ne monte ou ne descend jamais de plus de ça.
const ECART_MAX: float = 0.55
## Le pied s'incline au plus de ça (radians) pour suivre la pente.
const PENTE_MAX: float = 0.45
## La vitesse à laquelle les corrections suivent le sol (plus grand = plus vif).
const DOUCEUR: float = 14.0
## Au-dessus de cette hauteur (pied levé par le geste), on ne cherche plus le sol.
const PIED_EN_L_AIR: float = 0.35

## Le corps du personnage : sa position au sol (là où sont ses pieds dans un
## geste sur sol plat) et les corps que le rayon doit ignorer (lui-même).
var corps: Node3D = null
var ignorer: Array[RID] = []
## Les couches où le rayon cherche le sol.
var masque: int = 1 | SolDesPieds.COUCHE

var _os: Dictionary = {}
var _taille: float = 1.0
var _ecarts: Dictionary = {"G": 0.0, "D": 0.0}
var _pentes: Dictionary = {"G": Vector3.UP, "D": Vector3.UP}
var _descente_du_bassin: float = 0.0
# La hauteur de chaque cheville au-dessus des pieds, au repos (pour la mesure).
var _cheville_au_repos: Dictionary = {}

## Le dernier écart mesuré entre chaque pied et le sol, en mètres (pour le contrôle).
var dernier_ecart: Dictionary = {"G": 0.0, "D": 0.0}


## Ajoute les pieds au sol à un personnage. `corps` : son nœud qui touche le
## sol (CharacterBody3D, ou la racine d'un habitant).
static func installer(squelette: Skeleton3D, corps_du_personnage: Node3D) -> PiedsAuSol:
	var pieds: PiedsAuSol = PiedsAuSol.new()
	pieds.name = "PiedsAuSol"
	pieds.corps = corps_du_personnage
	for nom: String in NOMS_DES_OS:
		for essai: String in NOMS_DES_OS[nom]:
			var os: int = squelette.find_bone(essai)
			if os >= 0:
				pieds._os[nom] = os
				break
	if pieds._os.size() < NOMS_DES_OS.size():
		pieds.free()
		return null
	if corps_du_personnage is CollisionObject3D:
		pieds.ignorer.append((corps_du_personnage as CollisionObject3D).get_rid())
	for c: String in ["G", "D"]:
		pieds._cheville_au_repos[c] = squelette.get_bone_global_rest(pieds._os["pied_" + c]).origin.y
	squelette.add_child(pieds)
	# Les pieds passent avant la garde de lame (s'il y en a une) : elle doit
	# voir la pose finale des jambes.
	var garde: Node = squelette.get_node_or_null(^"GardeDeLame")
	if garde != null:
		squelette.move_child(pieds, garde.get_index())
	return pieds


func _process_modification() -> void:
	var squelette: Skeleton3D = get_skeleton()
	if squelette == null or corps == null or not is_inside_tree():
		return
	var vers_le_monde: Transform3D = squelette.global_transform
	_taille = absf(vers_le_monde.basis.get_scale().y)
	var delta: float = get_process_delta_time() if squelette.modifier_callback_mode_process == \
			Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE else get_physics_process_delta_time()
	var suivi: float = 1.0 - exp(-DOUCEUR * maxf(delta, 0.001))
	var monde: PhysicsDirectSpaceState3D = squelette.get_world_3d().direct_space_state
	var sol_du_corps: float = corps.global_position.y
	# En l'air (un saut, une chute) : les pieds ne cherchent pas le sol.
	var en_l_air: bool = corps is CharacterBody3D and corps.is_physics_processing() \
			and not (corps as CharacterBody3D).is_on_floor()

	# 1-2. Pour chaque pied : où est le sol, et de combien il faut le déplacer.
	for c: String in ["G", "D"]:
		var cheville: Vector3 = vers_le_monde * squelette.get_bone_global_pose(_os["pied_" + c]).origin
		var hauteur_animee: float = cheville.y - sol_du_corps - _cheville_au_repos[c] * _taille
		var ecart_voulu: float = 0.0
		var pente: Vector3 = Vector3.UP
		if not en_l_air and hauteur_animee < PIED_EN_L_AIR * _taille:
			var question: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
					Vector3(cheville.x, sol_du_corps + RAYON_AU_DESSUS * _taille, cheville.z),
					Vector3(cheville.x, sol_du_corps - RAYON_AU_DESSOUS * _taille, cheville.z), masque, ignorer)
			var touche: Dictionary = monde.intersect_ray(question)
			if not touche.is_empty():
				ecart_voulu = clampf((touche["position"] as Vector3).y - sol_du_corps,
						-ECART_MAX * _taille, ECART_MAX * _taille)
				pente = touche["normal"]
		_ecarts[c] = lerpf(_ecarts[c], ecart_voulu, suivi)
		# (Un simple mélange : `slerp` entre deux directions presque pareilles
		# fabrique un axe de rotation imprécis, et Godot écrit une erreur à
		# chaque image, ce qui ralentit énormément le jeu.)
		_pentes[c] = (_pentes[c] as Vector3).lerp(pente, suivi).normalized()
		dernier_ecart[c] = ecart_voulu

	# 3. Le bassin descend si un pied doit descendre.
	_descente_du_bassin = lerpf(_descente_du_bassin, minf(0.0, minf(_ecarts["G"], _ecarts["D"])), suivi)
	var bas: Vector3 = vers_le_monde.basis.inverse() * Vector3(0.0, _descente_du_bassin, 0.0)
	var bassin: Transform3D = squelette.get_bone_global_pose(_os["bassin"])
	bassin.origin += bas
	squelette.set_bone_global_pose(_os["bassin"], bassin)

	# 4-5. Chaque jambe se plie pour poser la cheville à sa nouvelle hauteur.
	for c: String in ["G", "D"]:
		var pied_anime: Transform3D = squelette.get_bone_global_pose(_os["pied_" + c])
		# La cheville voulue : là où le geste la mettait, montée de l'écart.
		# (Le bassin a fait descendre toute la jambe : on le compense.)
		var monte: Vector3 = vers_le_monde.basis.inverse() * Vector3(0.0, _ecarts[c], 0.0) - bas
		_plier_la_jambe(squelette, c, pied_anime.origin + monte)
		# Le pied garde son orientation du geste, inclinée comme la pente.
		var pied: Transform3D = squelette.get_bone_global_pose(_os["pied_" + c])
		var pente_locale: Vector3 = (vers_le_monde.basis.inverse() * (_pentes[c] as Vector3)).normalized()
		var haut_local: Vector3 = (vers_le_monde.basis.inverse() * Vector3.UP).normalized()
		var inclinaison: Quaternion = Quaternion(haut_local, pente_locale)
		if inclinaison.get_angle() > PENTE_MAX:
			inclinaison = Quaternion.IDENTITY.slerp(inclinaison, PENTE_MAX / inclinaison.get_angle())
		pied.basis = Basis(inclinaison) * pied_anime.basis
		squelette.set_bone_global_pose(_os["pied_" + c], pied)


# Plie cuisse et tibia pour que la cheville arrive en `cible` (repère du squelette).
func _plier_la_jambe(squelette: Skeleton3D, c: String, cible: Vector3) -> void:
	var cuisse_os: int = _os["cuisse_" + c]
	var tibia_os: int = _os["tibia_" + c]
	var pied_os: int = _os["pied_" + c]
	var hanche: Vector3 = squelette.get_bone_global_pose(cuisse_os).origin
	var genou: Vector3 = squelette.get_bone_global_pose(tibia_os).origin
	var cheville: Vector3 = squelette.get_bone_global_pose(pied_os).origin
	var l1: float = hanche.distance_to(genou)
	var l2: float = genou.distance_to(cheville)
	var vers_cible: Vector3 = cible - hanche
	var d: float = clampf(vers_cible.length(), absf(l1 - l2) + 0.001, (l1 + l2) * 0.999)
	var u: Vector3 = vers_cible.normalized()
	# Le genou se plie du même côté que dans le geste (vers l'avant).
	var pli: Vector3 = genou - hanche
	pli = pli - u * pli.dot(u)
	if pli.length() < 0.0001:
		pli = squelette.get_bone_global_pose(_os["bassin"]).basis.z
		pli = pli - u * pli.dot(u)
	pli = pli.normalized()
	var a: float = (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var h: float = sqrt(maxf(0.0, l1 * l1 - a * a))
	var nouveau_genou: Vector3 = hanche + u * a + pli * h
	var nouvelle_cheville: Vector3 = hanche + u * d
	# On tourne la cuisse, puis le tibia, du plus court chemin.
	var cuisse: Transform3D = squelette.get_bone_global_pose(cuisse_os)
	cuisse.basis = Basis(Quaternion((genou - hanche).normalized(), (nouveau_genou - hanche).normalized())) * cuisse.basis
	squelette.set_bone_global_pose(cuisse_os, cuisse)
	var tibia: Transform3D = squelette.get_bone_global_pose(tibia_os)
	var cheville_apres: Vector3 = squelette.get_bone_global_pose(pied_os).origin
	tibia.basis = Basis(Quaternion((cheville_apres - tibia.origin).normalized(),
			(nouvelle_cheville - tibia.origin).normalized())) * tibia.basis
	squelette.set_bone_global_pose(tibia_os, tibia)

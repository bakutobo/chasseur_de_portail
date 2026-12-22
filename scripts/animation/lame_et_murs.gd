class_name LameEtMurs
extends SkeletonModifier3D
## LameEtMurs : la très longue épée du boss s'arrête aux murs au lieu de passer au travers.
##
## LE PROBLÈME. Un geste ne connaît pas le décor : près d'un mur ou d'une
## colonne, la lame (plus de 3 mètres) disparaissait dans la pierre.
##
## L'IDÉE. Le geste se joue normalement. Puis, juste avant l'affichage, on tire
## un trait du poing jusqu'à la pointe. S'il rencontre un mur, on couche la
## lame contre ce mur : la pointe glisse sur la pierre au lieu d'y entrer. Quand
## le mur n'est plus là, la lame revient en douceur vers le geste.
##
## SON PROPRE CORPS. Coucher la lame contre le mur peut la pousser dans le
## boss lui-même. On la fait alors tourner à plat contre le mur, comme une
## aiguille d'horloge, jusqu'à la première place libre.
##
## LA MAIN GAUCHE. Quand il tient son épée à deux mains, le manche bouge avec
## la lame : on replie le bras gauche pour que la main reste sur le manche.
##
## Ce nœud ne change NI la portée NI le moment des coups : les dégâts sont
## décidés ailleurs (`ZonesTouche`). Il doit passer après `GardeDeLame` et
## avant les tissus.

## Annoncé quand la lame commence à frotter un mur (en `point`, dans le monde).
signal mur_touche(point: Vector3)

const COUCHE_DU_MONDE: int = 1
## La lame s'arrête à cette distance du mur (en mètres).
const MARGE: float = 0.06
## Une surface plus plate que ça est un sol ou une marche : la lame a le droit
## d'y traîner, les gestes en tiennent déjà compte.
const PENTE_D_UN_SOL: float = 0.6
## Dans un coin, il y a deux murs : on corrige plusieurs fois.
const PASSES: int = 3
## La lame revient vers le geste à cette vitesse (radians par seconde).
const VITESSE_DE_RETOUR: float = 5.0
## De combien on fait tourner la lame contre le mur pour éviter son corps (degrés).
const ESSAIS_CONTRE_LE_MUR: PackedFloat32Array = [4.0, 8.0, 13.0, 19.0, 26.0, 34.0, 43.0, 53.0, 64.0, 76.0, 90.0, 106.0, 124.0, 145.0, 170.0]
## La main gauche est « sur le manche » si elle est à moins de ça de lui.
const DISTANCE_AU_MANCHE: float = 0.14

## Où est la pointe à l'écran, dans le monde (après la correction).
var pointe: Vector3 = Vector3.ZERO

## { os, pied, pointe } : la lame dans le repère de la main (voir `CorpsEnCapsules`).
var _lame: Dictionary = {}
var _corps: CorpsEnCapsules = null
var _ignorer: Array[RID] = []
var _bras_gauche: PackedInt32Array = []   # bras, avant-bras, main
var _correction: Quaternion = Quaternion.IDENTITY
var _touchait: bool = false
# Le dernier mur rencontré pendant la recherche (nul s'il n'y en a pas).
var _mur: Vector3 = Vector3.ZERO


static func installer(squelette: Skeleton3D, garde: GardeDeLame, corps_du_personnage: CollisionObject3D) -> LameEtMurs:
	var arret: LameEtMurs = LameEtMurs.new()
	arret.name = "LameEtMurs"
	arret._lame = garde.lames()[0]
	arret._corps = garde.corps()
	arret._ignorer = [corps_du_personnage.get_rid()]
	for nom: String in ["DEF-upper_arm.L", "DEF-forearm.L", "DEF-hand.L"]:
		arret._bras_gauche.append(squelette.find_bone(nom))
	squelette.add_child(arret)
	return arret


func _process_modification_with_delta(delta: float) -> void:
	var squelette: Skeleton3D = get_skeleton()
	if squelette == null or not squelette.is_inside_tree():
		return
	var monde: Transform3D = squelette.global_transform
	var main: Transform3D = squelette.get_bone_global_pose(_lame["os"])
	var poing: Vector3 = monde * main.origin
	var vers_la_pointe: Vector3 = monde * (main * (_lame["pointe"] as Vector3)) - poing
	var longueur: float = vers_la_pointe.length()
	if longueur < 0.01:
		return
	var geste: Vector3 = vers_la_pointe / longueur

	# On repart de la correction d'avant, un peu relâchée.
	var angle: float = _correction.get_angle()
	_correction = _correction.slerp(Quaternion.IDENTITY, minf(1.0, VITESSE_DE_RETOUR * delta / maxf(angle, 0.0001)))
	var depart: Vector3 = (_correction * geste).normalized()
	if not depart.is_equal_approx(geste):
		depart = _au_dessus_du_sol(poing, depart, geste, longueur)
	var direction: Vector3 = _hors_des_murs(poing, depart, longueur)
	var touche_un_mur: bool = not _mur.is_zero_approx()
	if touche_un_mur:
		direction = _hors_du_corps(squelette, main, poing, geste, direction, longueur)
		if not _touchait:
			mur_touche.emit(poing + direction * longueur * 0.6)
	_touchait = touche_un_mur
	_correction = Quaternion(geste, direction)
	pointe = poing + direction * longueur
	if _correction.is_equal_approx(Quaternion.IDENTITY):
		return

	var main_gauche: Vector3 = squelette.get_bone_global_pose(_bras_gauche[2]).origin if _bras_gauche[2] >= 0 else Vector3.INF
	var prise: Vector3 = main.affine_inverse() * main_gauche   # la main gauche, vue de l'épée
	var a_deux_mains: bool = _tient_le_manche(prise)
	var tourne: Basis = _vu_du_squelette(squelette, _correction)
	var corrigee: Transform3D = Transform3D(tourne * main.basis, main.origin)
	squelette.set_bone_global_pose(_lame["os"], corrigee)
	if a_deux_mains:
		_ramener_la_main_gauche(squelette, corrigee * prise, tourne)


# Une rotation du monde, comptée dans le repère du squelette.
func _vu_du_squelette(squelette: Skeleton3D, rotation_du_monde: Quaternion) -> Basis:
	var repere: Basis = squelette.global_transform.basis.orthonormalized()
	return repere.inverse() * Basis(rotation_du_monde) * repere


# En revenant vers le geste, la lame ne prend pas de raccourci par le sol : la
# pointe reste au-dessus (ou aussi bas que dans le geste).
func _au_dessus_du_sol(poing: Vector3, direction: Vector3, geste: Vector3, longueur: float) -> Vector3:
	var au_plus_bas: float = minf((get_skeleton().global_position.y - poing.y) / longueur, geste.y)
	var a_plat: Vector3 = Vector3(direction.x, 0.0, direction.z)
	if direction.y >= au_plus_bas or a_plat.length() < 0.001 or au_plus_bas <= -1.0:
		return direction
	return a_plat.normalized() * sqrt(1.0 - au_plus_bas * au_plus_bas) + Vector3.UP * au_plus_bas


# Couche la lame contre les murs qu'elle rencontre (`_mur` : le dernier).
func _hors_des_murs(poing: Vector3, direction: Vector3, longueur: float) -> Vector3:
	_mur = Vector3.ZERO
	for _passe: int in PASSES:
		var touche: Dictionary = _mur_devant(poing, direction, longueur)
		if touche.is_empty():
			break
		_mur = touche["normal"]
		# À quelle distance du mur est le poing : c'est tout ce que la lame a
		# le droit d'avancer vers lui.
		var place: float = maxf(0.0, (poing - (touche["position"] as Vector3)).dot(_mur) - MARGE)
		var le_long: Vector3 = direction - _mur * direction.dot(_mur)
		if le_long.length() < 0.05:
			le_long = Vector3.UP - _mur * _mur.y   # droit dans le mur : la lame se relève
		var vers_le_mur: float = clampf(place / longueur, 0.0, 1.0)
		direction = (le_long.normalized() * sqrt(1.0 - vers_le_mur * vers_le_mur) - _mur * vers_le_mur).normalized()
		direction = _au_dessus_du_sol(poing, direction, direction if direction.y > 0.0 else Vector3.ZERO, longueur)
	return direction


# Le premier mur entre le poing et la pointe (vide s'il n'y en a pas, ou si
# c'est un sol).
func _mur_devant(poing: Vector3, direction: Vector3, longueur: float) -> Dictionary:
	var question: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
			poing, poing + direction * (longueur + MARGE * 0.5), COUCHE_DU_MONDE, _ignorer)
	var touche: Dictionary = get_skeleton().get_world_3d().direct_space_state.intersect_ray(question)
	if touche.is_empty() or (touche["normal"] as Vector3).is_zero_approx() or touche["normal"].y > PENTE_D_UN_SOL:
		return {}
	return touche


# Si la lame couchée contre le mur entre dans le corps, on la fait tourner à
# plat contre ce mur, d'un côté ou de l'autre, jusqu'à la première place libre.
func _hors_du_corps(squelette: Skeleton3D, main: Transform3D, poing: Vector3, geste: Vector3,
		direction: Vector3, longueur: float) -> Vector3:
	var meilleure: Vector3 = direction
	var moindre: float = _enfoncee_dans_le_corps(squelette, main, geste, direction)
	for angle: float in ESSAIS_CONTRE_LE_MUR:
		if moindre <= 0.0:
			break
		for sens: float in [1.0, -1.0]:
			var essai: Vector3 = direction.rotated(_mur, deg_to_rad(angle * sens))
			# La lame ne descend pas sous les pieds, et n'entre pas dans un autre mur.
			if poing.y + essai.y * longueur < squelette.global_position.y or not _mur_devant(poing, essai, longueur).is_empty():
				continue
			var profondeur: float = _enfoncee_dans_le_corps(squelette, main, geste, essai)
			if profondeur < moindre:
				moindre = profondeur
				meilleure = essai
	return meilleure


# De combien la lame entrerait dans le corps dans cette direction (0 : libre).
func _enfoncee_dans_le_corps(squelette: Skeleton3D, main: Transform3D, geste: Vector3, direction: Vector3) -> float:
	var tourne: Basis = _vu_du_squelette(squelette, Quaternion(geste, direction))
	squelette.set_bone_global_pose(_lame["os"], Transform3D(tourne * main.basis, main.origin))
	var pire: float = 0.0
	for traversee: Dictionary in _corps.traversees(squelette, _lame):
		pire = maxf(pire, traversee["profondeur"])
	squelette.set_bone_global_pose(_lame["os"], main)
	return pire


# Vrai si la main gauche (vue de la main droite) est posée sur le manche.
func _tient_le_manche(prise: Vector3) -> bool:
	if not prise.is_finite():
		return false
	var pied: Vector3 = _lame["pied"]
	var axe: Vector3 = ((_lame["pointe"] as Vector3) - pied).normalized()
	var recul: float = (prise - pied).dot(axe)
	return recul < 0.0 and recul > -0.8 and (prise - pied - axe * recul).length() < DISTANCE_AU_MANCHE


# Replie le bras gauche pour que la main arrive en `cible` (repère du squelette).
func _ramener_la_main_gauche(squelette: Skeleton3D, cible: Vector3, tourne: Basis) -> void:
	var bras: Transform3D = squelette.get_bone_global_pose(_bras_gauche[0])
	var avant_bras: Transform3D = squelette.get_bone_global_pose(_bras_gauche[1])
	var main: Transform3D = squelette.get_bone_global_pose(_bras_gauche[2])
	var haut: float = bras.origin.distance_to(avant_bras.origin)
	var bas: float = avant_bras.origin.distance_to(main.origin)
	var fleche: Vector3 = cible - bras.origin
	var distance: float = clampf(fleche.length(), absf(haut - bas) + 0.02, (haut + bas) * 0.998)
	var axe: Vector3 = fleche.normalized()
	cible = bras.origin + axe * distance
	# Le coude reste du même côté qu'avant.
	var cote: Vector3 = avant_bras.origin - bras.origin
	cote = (cote - axe * cote.dot(axe)).normalized()
	var le_long: float = (haut * haut - bas * bas + distance * distance) / (2.0 * distance)
	var coude: Vector3 = bras.origin + axe * le_long + cote * sqrt(maxf(0.0, haut * haut - le_long * le_long))
	var tour_du_bras: Basis = Basis(Quaternion((avant_bras.origin - bras.origin).normalized(), (coude - bras.origin).normalized()))
	var tour_de_l_avant_bras: Basis = Basis(Quaternion((main.origin - avant_bras.origin).normalized(), (cible - coude).normalized()))
	squelette.set_bone_global_pose(_bras_gauche[0], Transform3D(tour_du_bras * bras.basis, bras.origin))
	squelette.set_bone_global_pose(_bras_gauche[1], Transform3D(tour_de_l_avant_bras * avant_bras.basis, coude))
	squelette.set_bone_global_pose(_bras_gauche[2], Transform3D(tourne * main.basis, cible))

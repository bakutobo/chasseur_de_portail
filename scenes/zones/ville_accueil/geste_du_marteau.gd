extends SkeletonModifier3D
class_name GesteDuMarteau
## GesteDuMarteau : le forgeron frappe l'enclume avec son marteau.
##
## Aucun geste des packs Quaternius ne frappe une enclume (le seul coup qui
## s'en approche est un coup d'épée). Le geste est donc fait par calcul,
## comme le fourreau du héros (`animation_heros.gd`, « LE FOURREAU ») :
## on décide à chaque image où doit être le marteau, on en déduit où doit
## être la main, et Godot plie le bras pour l'y amener (`TwoBoneIK3D`).
##
## Le marteau tourne dans un plan vertical, de l'épaule vers l'enclume. Tout
## se règle avec un seul angle, `_angle` : celui du manche (0 = à
## l'horizontale vers l'enclume, 90° = vers le ciel). Un coup :
##   1. LEVER  le marteau monte au-dessus de l'épaule, le buste se cambre et
##             tourne un peu vers la droite ;
##   2. ABATTRE il tombe de plus en plus vite, le buste se penche ;
##   3. le CHOC : la tête du marteau touche l'enclume, pile à ce moment
##             (`marteau_touche`) : étincelles et bruit ;
##   4. REBONDIR il remonte un peu, puis revient au-dessus de l'enclume.
## Entre deux séries de coups, la tête du marteau repose sur l'enclume.
## La main gauche tient la pièce chauffée au rouge avec une pince.
##
## Ce nœud est un enfant du squelette, AVANT les deux `TwoBoneIK3D` des bras
## (il penche le buste et place leurs cibles) ; sa petite sœur `TenueDuMarteau`
## passe APRÈS, et tourne la main droite pour que le marteau soit bien tenu.
## Repère du squelette : X = la gauche du forgeron, Y = le haut, Z = devant lui.

signal marteau_touche(point: Vector3)
signal coup_fini

## La forme du marteau (en mètres) : le manche, et la tête au bout du manche.
const LONGUEUR_DU_MANCHE: float = 0.4
const DEPASSE_SOUS_LA_MAIN: float = 0.06
const DISTANCE_MAIN_TETE: float = 0.3
const TAILLE_DE_LA_TETE: Vector3 = Vector3(0.05, 0.13, 0.05)
## Où le manche passe dans le poing (repère de l'os de la main : Y = vers les
## doigts, X = côté du pouce, Z = la paume).
const PRISE_DANS_LA_MAIN: Vector3 = Vector3(0.0, 0.08, 0.035)
## Les angles du manche, en degrés.
const ANGLE_DU_CHOC: float = -8.0
const ANGLE_EN_HAUT: float = 118.0
const ANGLE_AU_DESSUS: float = 10.0       # entre deux coups, prêt à relever
const ANGLE_DU_REBOND: float = 30.0
## Le poignet fait une part du geste, l'épaule et le coude le reste : la main
## tourne de cette fraction de l'angle du manche.
const PART_DU_BRAS: float = 0.8
## Où frappe le marteau, par rapport au marqueur de l'enclume.
const POINT_DE_FRAPPE: Vector3 = Vector3(0.0, 0.0, 0.02)
## Où se tient le forgeron : à cette distance devant l'enclume, et l'enclume
## un peu à sa droite (le côté du marteau).
const DISTANCE_A_L_ENCLUME: float = 0.62
const ENCLUME_A_DROITE: float = 0.1
## Le pivot du geste, par rapport à l'épaule droite (un peu plus bas).
const PIVOT_SOUS_L_EPAULE: Vector3 = Vector3(0.02, -0.08, 0.04)
## Les moments d'un coup (0 = début, 1 = fin) et sa durée.
const DUREE_DU_COUP: float = 1.25
const FIN_DE_LA_MONTEE: float = 0.42
const DEBUT_DE_LA_CHUTE: float = 0.5
const MOMENT_DU_CHOC: float = 0.64
const FIN_DU_REBOND: float = 0.78
## Le buste : penché en avant au choc, cambré et tourné à droite en haut (degrés).
const BUSTE_AU_CHOC: float = 10.0
const BUSTE_EN_HAUT: float = -5.0
const TORSION_EN_HAUT: float = -10.0
## Les coudes s'écartent vers ces points (par rapport à leur épaule) : le
## droit vers l'arrière au choc, vers l'avant et le haut quand le marteau est levé.
const COUDE_DROIT: Vector3 = Vector3(-0.55, -0.25, -0.3)
const COUDE_DROIT_EN_HAUT: Vector3 = Vector3(-0.5, 0.15, 0.25)
const COUDE_GAUCHE: Vector3 = Vector3(0.55, -0.35, -0.1)
## La main gauche et la pince, par rapport au point de frappe.
const MAIN_GAUCHE: Vector3 = Vector3(0.3, 0.16, -0.3)
const LONGUEUR_DE_LA_PIECE: float = 0.2
## Les doigts se ferment sur le manche, et un peu moins sur la pince (degrés,
## à chaque phalange).
const PLI_DES_DOIGTS: float = 72.0
const PLI_DES_DOIGTS_PINCE: float = 50.0
const VITESSE_DE_REPOS: float = 1.5      # pour aller poser le marteau (angle par seconde, en radians)

## L'enclume (son marqueur dans le décor).
var enclume: Node3D
## Vrai pendant une série de coups ; faux : le marteau repose sur l'enclume.
var est_au_travail: bool = true
## La tenue de la main droite (après l'IK), réglée par ce nœud.
var tenue: TenueDuMarteau

var _cible_droite: Marker3D
var _cible_gauche: Marker3D
var _coude_droit: Marker3D
var _coude_gauche: Marker3D
var _os_buste: int = -1
var _avancement: float = -1.0            # -1 = pas de coup en cours
var _angle: float = deg_to_rad(ANGLE_DU_CHOC)
var _choc_annonce: bool = false


## Où doit se tenir le forgeron (`corps`, qui regarde son -Z) pour frapper
## cette enclume : on garde son orientation, on le pousse à sa place.
static func place_devant(enclume_: Node3D, corps: Node3D) -> Vector3:
	var devant: Vector3 = -corps.global_basis.z
	devant.y = 0.0
	devant = devant.normalized()
	var droite: Vector3 = devant.cross(Vector3.UP)
	var place: Vector3 = enclume_.global_position - devant * DISTANCE_A_L_ENCLUME - droite * ENCLUME_A_DROITE
	place.y = corps.global_position.y
	return place


## Prépare le geste sur ce squelette : les cibles des bras, les deux IK, la
## tenue de la main, le marteau, la pince et la pièce rouge.
func preparer(squelette: Skeleton3D, l_enclume: Node3D) -> void:
	enclume = l_enclume
	name = "GesteDuMarteau"
	squelette.add_child(self)
	_os_buste = squelette.find_bone(&"Chest")
	_cible_droite = _marqueur(squelette, "CibleMainDroite")
	_cible_gauche = _marqueur(squelette, "CibleMainGauche")
	_coude_droit = _marqueur(squelette, "CoudeDroit")
	_coude_gauche = _marqueur(squelette, "CoudeGauche")
	_ajouter_un_bras(squelette, "Droit", _cible_droite, _coude_droit)
	_ajouter_un_bras(squelette, "Gauche", _cible_gauche, _coude_gauche)
	tenue = TenueDuMarteau.new()
	tenue.name = "TenueDuMarteau"
	tenue.os_de_la_main = squelette.find_bone(&"RightHand")
	for cote: String in ["Right", "Left"]:
		for doigt: String in ["Index", "Middle", "Ring", "Little"]:
			for phalange: String in ["Proximal", "Intermediate", "Distal"]:
				var os_du_doigt: int = squelette.find_bone(cote + doigt + phalange)
				if os_du_doigt >= 0:
					tenue.doigts.append(os_du_doigt)
					tenue.plis.append(deg_to_rad(PLI_DES_DOIGTS if cote == "Right" else PLI_DES_DOIGTS_PINCE))
	squelette.add_child(tenue)
	var main := BoneAttachment3D.new()
	main.bone_name = &"RightHand"
	squelette.add_child(main)
	main.add_child(_fabriquer_le_marteau())
	squelette.add_child(_fabriquer_la_pince_et_la_piece(squelette))


## Commence un coup (s'il n'y en a pas déjà un).
func frapper() -> void:
	if _avancement < 0.0:
		_avancement = 0.0
		_choc_annonce = false


## Vrai pendant un coup.
func est_en_train_de_frapper() -> bool:
	return _avancement >= 0.0


## La force du geste, de 0 (le geste du pack seul) à 1 (le geste du marteau).
func regler_la_force(force: float) -> void:
	influence = force
	tenue.influence = force
	for bras: Node in get_skeleton().get_children():
		if bras is TwoBoneIK3D:
			(bras as TwoBoneIK3D).influence = force


## Fait avancer le geste. À appeler à chaque image (par l'habitant).
func avancer(delta: float) -> void:
	if _avancement < 0.0:
		var repos: float = deg_to_rad(ANGLE_AU_DESSUS if est_au_travail else ANGLE_DU_CHOC + 0.5)
		_angle = move_toward(_angle, repos, VITESSE_DE_REPOS * delta)
		return
	_avancement += delta / DUREE_DU_COUP
	if _avancement >= MOMENT_DU_CHOC and not _choc_annonce:
		_choc_annonce = true
		# Le geste et le choc sont calculés ensemble : à cette image, la tête
		# est posée sur l'enclume.
		_avancement = MOMENT_DU_CHOC
		_angle = deg_to_rad(ANGLE_DU_CHOC)
		marteau_touche.emit(_point_de_frappe_global())
		return
	if _avancement >= 1.0:
		_avancement = -1.0
		_angle = deg_to_rad(ANGLE_AU_DESSUS)
		coup_fini.emit()
		return
	_angle = deg_to_rad(_angle_du_coup(_avancement))


func _process_modification() -> void:
	var squelette: Skeleton3D = get_skeleton()
	if squelette == null or enclume == null:
		return
	var depuis_le_monde: Transform3D = squelette.global_transform.affine_inverse()
	var frappe: Vector3 = depuis_le_monde * (enclume.global_transform * POINT_DE_FRAPPE)
	var epaule_droite: Vector3 = squelette.get_bone_global_rest(squelette.find_bone(&"RightUpperArm")).origin
	var epaule_gauche: Vector3 = squelette.get_bone_global_rest(squelette.find_bone(&"LeftUpperArm")).origin
	var pivot: Vector3 = epaule_droite + PIVOT_SOUS_L_EPAULE

	# Le buste : il se cambre en levant, se penche en frappant.
	var montee: float = clampf((_angle - deg_to_rad(ANGLE_DU_CHOC))
			/ deg_to_rad(ANGLE_EN_HAUT - ANGLE_DU_CHOC), 0.0, 1.0)
	var penche: float = deg_to_rad(lerpf(BUSTE_AU_CHOC, BUSTE_EN_HAUT, montee))
	var torsion: float = deg_to_rad(TORSION_EN_HAUT * montee)
	if _os_buste >= 0:
		var pose: Quaternion = squelette.get_bone_pose_rotation(_os_buste)
		squelette.set_bone_pose_rotation(_os_buste,
				Quaternion(Vector3.UP, torsion) * Quaternion(Vector3.RIGHT, penche) * pose)

	# Le plan du geste : vers l'avant (de l'épaule vers l'enclume), et le haut.
	var avant: Vector3 = Vector3(frappe.x - pivot.x, 0.0, frappe.z - pivot.z).normalized()
	var haut: Vector3 = Vector3.UP
	var cote: Vector3 = haut.cross(avant)
	# Au choc : le manche pointe vers l'enclume, la tête est posée dessus.
	var choc: float = deg_to_rad(ANGLE_DU_CHOC)
	var manche_au_choc: Vector3 = avant * cos(choc) + haut * sin(choc)
	var main_au_choc: Vector3 = frappe + haut * TAILLE_DE_LA_TETE.y * 0.5 - manche_au_choc * DISTANCE_MAIN_TETE
	var vers_la_main: Vector3 = main_au_choc - pivot
	var decalage: float = vers_la_main.dot(cote)
	var dans_le_plan: Vector2 = Vector2(vers_la_main.dot(avant), vers_la_main.dot(haut))
	var rayon: float = dans_le_plan.length()
	var angle_main: float = dans_le_plan.angle() + (_angle - choc) * PART_DU_BRAS
	var prise: Vector3 = pivot + cote * decalage + (avant * cos(angle_main) + haut * sin(angle_main)) * rayon
	# L'orientation du marteau : le manche, et le sens de la frappe.
	var manche: Vector3 = avant * cos(_angle) + haut * sin(_angle)
	var frappe_vers: Vector3 = avant * sin(_angle) - haut * cos(_angle)
	var orientation := Basis(manche, frappe_vers, manche.cross(frappe_vers))
	var main: Vector3 = prise - orientation * PRISE_DANS_LA_MAIN
	_cible_droite.position = main
	_coude_droit.position = epaule_droite + COUDE_DROIT.lerp(COUDE_DROIT_EN_HAUT, montee)
	tenue.orientation = orientation

	# La main gauche tient la pince, posée sur l'enclume.
	_cible_gauche.position = frappe + MAIN_GAUCHE
	_coude_gauche.position = epaule_gauche + COUDE_GAUCHE


# L'angle du manche (en degrés) à un moment du coup.
func _angle_du_coup(t: float) -> float:
	if t < FIN_DE_LA_MONTEE:
		return lerpf(ANGLE_AU_DESSUS, ANGLE_EN_HAUT, smoothstep(0.0, FIN_DE_LA_MONTEE, t))
	if t < DEBUT_DE_LA_CHUTE:
		# Un temps d'arrêt en haut, le marteau tremble à peine.
		return ANGLE_EN_HAUT + 2.0 * sin((t - FIN_DE_LA_MONTEE) / (DEBUT_DE_LA_CHUTE - FIN_DE_LA_MONTEE) * PI)
	if t < MOMENT_DU_CHOC:
		# De plus en plus vite (le carré du temps).
		var k: float = (t - DEBUT_DE_LA_CHUTE) / (MOMENT_DU_CHOC - DEBUT_DE_LA_CHUTE)
		return lerpf(ANGLE_EN_HAUT, ANGLE_DU_CHOC, k * k)
	if t < FIN_DU_REBOND:
		var k: float = (t - MOMENT_DU_CHOC) / (FIN_DU_REBOND - MOMENT_DU_CHOC)
		return lerpf(ANGLE_DU_CHOC, ANGLE_DU_REBOND, 1.0 - (1.0 - k) * (1.0 - k))
	return lerpf(ANGLE_DU_REBOND, ANGLE_AU_DESSUS, smoothstep(FIN_DU_REBOND, 1.0, t))


func _point_de_frappe_global() -> Vector3:
	return enclume.global_transform * POINT_DE_FRAPPE


func _marqueur(squelette: Skeleton3D, nom: String) -> Marker3D:
	var marqueur := Marker3D.new()
	marqueur.name = nom
	squelette.add_child(marqueur)
	return marqueur


func _ajouter_un_bras(squelette: Skeleton3D, cote: String, cible: Marker3D, coude: Marker3D) -> void:
	var cote_anglais: String = "Right" if cote == "Droit" else "Left"
	var bras := TwoBoneIK3D.new()
	bras.name = "Bras" + cote
	squelette.add_child(bras)
	bras.setting_count = 1
	bras.set_root_bone_name(0, cote_anglais + "UpperArm")
	bras.set_middle_bone_name(0, cote_anglais + "LowerArm")
	bras.set_end_bone_name(0, cote_anglais + "Hand")
	bras.set_target_node(0, bras.get_path_to(cible))
	bras.set_pole_node(0, bras.get_path_to(coude))


# Le marteau, dans le repère de la main : le manche le long de son X (vers
# le pouce), la tête au bout, la face qui frappe vers son Y.
func _fabriquer_le_marteau() -> Node3D:
	var marteau := Node3D.new()
	marteau.name = "Marteau"
	marteau.position = PRISE_DANS_LA_MAIN
	var bois := StandardMaterial3D.new()
	bois.albedo_color = Color(0.42, 0.3, 0.19)
	bois.roughness = 0.75
	var fer := StandardMaterial3D.new()
	fer.albedo_color = Color(0.2, 0.2, 0.21)
	fer.metallic = 1.0
	fer.roughness = 0.42
	var manche := MeshInstance3D.new()
	var forme_manche := CylinderMesh.new()
	forme_manche.top_radius = 0.014
	forme_manche.bottom_radius = 0.017
	forme_manche.height = LONGUEUR_DU_MANCHE
	forme_manche.radial_segments = 8
	forme_manche.rings = 1
	forme_manche.material = bois
	manche.mesh = forme_manche
	# Le cylindre de Godot est debout (le long de Y) : on le couche le long de X.
	manche.rotation.z = -PI / 2.0
	manche.position = Vector3.RIGHT * (LONGUEUR_DU_MANCHE * 0.5 - DEPASSE_SOUS_LA_MAIN)
	marteau.add_child(manche)
	var tete := MeshInstance3D.new()
	var forme_tete := BoxMesh.new()
	forme_tete.size = TAILLE_DE_LA_TETE
	forme_tete.material = fer
	tete.mesh = forme_tete
	tete.position = Vector3.RIGHT * DISTANCE_MAIN_TETE
	marteau.add_child(tete)
	# La panne (l'arrière de la tête), plus étroite.
	var panne := MeshInstance3D.new()
	var forme_panne := PrismMesh.new()
	forme_panne.size = Vector3(TAILLE_DE_LA_TETE.x, 0.05, TAILLE_DE_LA_TETE.z * 0.8)
	forme_panne.material = fer
	panne.mesh = forme_panne
	panne.rotation.z = PI
	panne.position = Vector3(DISTANCE_MAIN_TETE, -TAILLE_DE_LA_TETE.y * 0.5 - 0.025, 0.0)
	marteau.add_child(panne)
	return marteau


# La pièce chauffée au rouge, posée sur l'enclume, et la pince qui la tient.
# Elles ne bougent pas : on les pose dans le repère du squelette.
func _fabriquer_la_pince_et_la_piece(squelette: Skeleton3D) -> Node3D:
	var ensemble := Node3D.new()
	ensemble.name = "PinceEtPiece"
	var frappe: Vector3 = squelette.global_transform.affine_inverse() * _point_de_frappe_global()
	var rouge := StandardMaterial3D.new()
	rouge.albedo_color = Color(0.9, 0.3, 0.05)
	rouge.emission_enabled = true
	rouge.emission = Color(1.0, 0.38, 0.06)
	rouge.emission_energy_multiplier = 3.0
	var piece := MeshInstance3D.new()
	var forme_piece := BoxMesh.new()
	forme_piece.size = Vector3(LONGUEUR_DE_LA_PIECE, 0.018, 0.03)
	forme_piece.material = rouge
	piece.mesh = forme_piece
	piece.position = frappe + Vector3(0.04, 0.009, 0.0)
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ensemble.add_child(piece)
	var fer := StandardMaterial3D.new()
	fer.albedo_color = Color(0.12, 0.12, 0.12)
	fer.metallic = 1.0
	fer.roughness = 0.5
	var bout_de_la_piece: Vector3 = piece.position + Vector3(LONGUEUR_DE_LA_PIECE * 0.5, 0.0, 0.0)
	var main: Vector3 = frappe + MAIN_GAUCHE + Vector3(0.0, -0.02, 0.04)
	for ecart: float in [-0.012, 0.012]:
		var branche := MeshInstance3D.new()
		var forme := CylinderMesh.new()
		forme.top_radius = 0.006
		forme.bottom_radius = 0.006
		var de: Vector3 = main + Vector3(0.0, ecart, 0.0)
		var a: Vector3 = bout_de_la_piece + Vector3(-0.03, ecart * 0.5, 0.0)
		forme.height = de.distance_to(a)
		forme.radial_segments = 6
		forme.rings = 1
		forme.material = fer
		branche.mesh = forme
		branche.position = (de + a) * 0.5
		branche.basis = Basis(Quaternion(Vector3.UP, (a - de).normalized()))
		ensemble.add_child(branche)
	return ensemble


## TenueDuMarteau : passe après l'IK du bras droit et tourne la main pour
## que le marteau prenne l'orientation voulue par `GesteDuMarteau`. Il ferme
## aussi les doigts des deux mains (sur le manche, sur la pince) : chaque
## phalange tourne autour de son X, vers la paume.
class TenueDuMarteau extends SkeletonModifier3D:
	var os_de_la_main: int = -1
	## L'orientation voulue de la main (repère du squelette).
	var orientation: Basis = Basis.IDENTITY
	var doigts: Array[int] = []
	var plis: Array[float] = []

	func _process_modification() -> void:
		var squelette: Skeleton3D = get_skeleton()
		if squelette == null or os_de_la_main < 0:
			return
		var pose: Transform3D = squelette.get_bone_global_pose(os_de_la_main)
		pose.basis = orientation.orthonormalized()
		squelette.set_bone_global_pose(os_de_la_main, pose)
		for i: int in doigts.size():
			var rotation_os: Quaternion = squelette.get_bone_pose_rotation(doigts[i])
			squelette.set_bone_pose_rotation(doigts[i], rotation_os * Quaternion(Vector3.RIGHT, plis[i]))

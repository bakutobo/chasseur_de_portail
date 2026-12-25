extends Node
class_name ChuteAuRalenti
## ChuteAuRalenti : le coup mortel, filmé au ralenti, juste avant l'écran de défaite.
##
## Une caméra de cinéma se place de côté, là où l'on voit à la fois le héros et
## celui qui l'a frappé. Le temps s'arrête presque sur le coup, repart un peu
## pendant que le héros chancelle, ralentit encore quand il s'écroule. La caméra
## s'approche et descend vers lui. L'image de la fin reste sous l'écran de défaite.
##
##     var chute := ChuteAuRalenti.lancer(self, heros, coup)
##     await chute.finie
##     chute.arreter()     # rend la caméra au joueur (quand il recommence)
##
## Où se place la caméra : elle essaie des dizaines de places autour d'eux et
## garde la meilleure. Une place est bonne si rien ne cache le héros ni son
## adversaire, et si elle n'est pas dans un mur. Si aucune ne montre les deux,
## elle ne filme que le héros ; si même ça est impossible (un recoin), le
## ralenti se joue avec la caméra du joueur.
##
## Espace, Échap ou A à la manette : on passe directement à l'écran de défaite.

## Le ralenti est fini (ou le joueur l'a passé).
signal finie

## Le déroulé, en vraies secondes : [moment, vitesse du temps à ce moment].
## Entre deux lignes, la vitesse change peu à peu.
const DEROULE: Array[Array] = [
	[0.0, 0.08],   # le coup : presque une image arrêtée
	[0.75, 0.14],
	[1.05, 0.55],  # il chancelle
	[1.75, 0.55],
	[2.05, 0.35],  # il s'écroule
	[3.15, 0.35],
	[3.3, 0.9],    # il est à terre
]
const DUREE: float = 3.7
## Il tape encore sur les touches quand il tombe : on ne passe rien avant ça.
const DELAI_AVANT_DE_PASSER: float = 0.45
## Le ralenti est redemandé à chaque image, pour un peu plus qu'une image.
const RALENTI_PAR_IMAGE: float = 0.2
const DUREE_DES_BANDES: float = 0.45
const ECLAIR: Color = Color(1.0, 0.9, 0.85, 0.35)
const DUREE_DE_L_ECLAIR: float = 0.25
const PART_DU_TREMBLEMENT: float = 0.35

## Les signes pour jouer (zones rouges au sol, arcs des coups, textes du décor) sont
## sur ce calque d'affichage. La caméra de cinéma ne le regarde pas.
const CALQUE_DES_SIGNES: int = 3

## La caméra.
const CHAMP_DE_VISION: float = 42.0
## Les places essayées : l'angle entre l'adversaire et la caméra, vu du héros
## (90 = pile de côté, plus = un peu derrière le héros), des deux côtés.
const ANGLES: Array[float] = [70.0, 82.0, 95.0, 108.0, 122.0, 138.0, 155.0]
const ANGLE_IDEAL: float = 95.0
const HAUTEURS: Array[float] = [0.55, 1.2, 2.1]
const DISTANCES: Array[float] = [2.6, 3.2, 4.0, 5.0, 6.2, 7.6, 9.2]
## Le milieu du cadre n'est jamais plus loin du héros que ça.
const CENTRE_MAX: float = 2.2
## Au-delà, l'adversaire est trop loin : on ne filme que le héros.
const DISTANCE_MAX_DE_L_ADVERSAIRE: float = 14.0
const RAYON_DE_LA_CAMERA: float = 0.35
## Ce qui doit rester libre au bord de l'image (en haut et en bas : les bandes).
const MARGE_DE_COTE: float = 0.12
const MARGE_DU_HAUT: float = 0.34
## Pendant le ralenti, elle fait cette part du chemin vers le héros à terre, et
## tourne son regard vers lui de cette part.
const PART_DE_L_APPROCHE: float = 0.2
const PART_DU_REGARD: float = 0.8
const DUREE_DU_REGARD: float = 2.2
## Ce que coûte un défaut, pour comparer les places entre elles.
const COUT_HEROS_CACHE: float = 100.0
const COUT_ADVERSAIRE_CACHE: float = 8.0
const COUT_CREATURE_DEVANT: float = 5.0
const COUT_AUTRE_COTE: float = 0.8
const COUT_PAR_DEGRE: float = 0.02
const COUT_PAR_METRE: float = 0.15

## Le corps du héros : ses pieds, sa poitrine, sa tête, et sa tête une fois à
## terre (il tombe à la renverse).
const HAUTEURS_DU_HEROS: Array[float] = [0.15, 1.0, 1.9]
const LONGUEUR_A_TERRE: float = 1.2
const HAUTEUR_A_TERRE: float = 0.3

var _heros: Heros = null
var _adversaire: Node3D = null
var _direction_du_coup: Vector3 = Vector3.ZERO
var _camera: Camera3D = null
var _bandes: Cinematique = null
var _deroule: Tween = null
var _temps: float = 0.0
# Le chemin de la caméra, et ce qu'elle regarde au début et à la fin.
var _place_debut: Vector3 = Vector3.ZERO
var _place_fin: Vector3 = Vector3.ZERO
var _regard_debut: Vector3 = Vector3.ZERO
var _regard_fin: Vector3 = Vector3.ZERO
# Là où il s'arrête, après avoir reculé sous le coup.
var _arrivee: Vector3 = Vector3.ZERO


## Commence tout de suite. `coup` : celui qui l'a fait tomber (ou `null`).
static func lancer(parent: Node, heros: Heros, coup: Coup) -> ChuteAuRalenti:
	var chute := ChuteAuRalenti.new()
	chute._heros = heros
	chute._adversaire = _qui_a_frappe(coup)
	chute._direction_du_coup = coup.direction if coup != null else Vector3.ZERO
	parent.add_child(chute)
	return chute


## Vrai si la caméra de cinéma a trouvé une place (sinon, c'est celle du joueur).
func est_filmee() -> bool:
	return _camera != null


## Celui qu'on voit avec le héros, ou `null`.
func adversaire() -> Node3D:
	return _adversaire if is_instance_valid(_adversaire) else null


## Rend la caméra au joueur, et disparaît.
func arreter() -> void:
	if _deroule != null:
		_deroule.kill()
	if _camera != null:
		_heros.camera().make_current()
		_ranger_les_textes(1)
	queue_free()


# « La crypte, 5 à battre », le nom des créatures... : rangés sur ce calque.
func _ranger_les_textes(calques: int) -> void:
	if Partie.zone_actuelle == null:
		return
	for texte: Label3D in Partie.zone_actuelle.find_children("*", "Label3D", true, false):
		texte.layers = calques


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bandes = Cinematique.new()
	add_child(_bandes)
	_bandes.montrer_les_bandes(DUREE_DES_BANDES)
	_bandes.montrer_le_rappel(true)
	_bandes.eclair(ECLAIR, DUREE_DE_L_ECLAIR)
	_poser_la_camera()
	_avancer(0.0)
	# En vraies secondes : ce déroulé commande le ralenti, il ne le subit pas.
	_deroule = create_tween().set_ignore_time_scale(true)
	_deroule.tween_method(_avancer, 0.0, DUREE, DUREE)
	_deroule.tween_callback(_finir)


func _process(_delta: float) -> void:
	if _deroule == null or _temps < DELAI_AVANT_DE_PASSER:
		return
	if Input.is_action_just_pressed(&"sauter") or Input.is_action_just_pressed(&"ui_cancel"):
		_deroule.kill()
		_avancer(DUREE)
		_finir()


func _avancer(temps: float) -> void:
	_temps = temps
	Rythme.ralentir(RALENTI_PAR_IMAGE, _vitesse(temps))
	if _camera == null:
		return
	var part: float = smoothstep(0.0, DUREE, temps)
	# Le regard va plus vite que la caméra : le coup pousse le héros en arrière.
	var part_du_regard: float = smoothstep(0.0, DUREE_DU_REGARD, temps)
	var tremble: Vector2 = Rythme.decalage_camera * PART_DU_TREMBLEMENT
	_camera.h_offset = tremble.x
	_camera.v_offset = tremble.y
	_camera.look_at_from_position(_place_debut.lerp(_place_fin, part), _regard_debut.lerp(_regard_fin, part_du_regard))


func _finir() -> void:
	_deroule = null
	_bandes.cacher_les_bandes(DUREE_DES_BANDES)
	finie.emit()


# La vitesse du temps à ce moment du déroulé.
func _vitesse(temps: float) -> float:
	for i: int in range(1, DEROULE.size()):
		if temps < DEROULE[i][0]:
			return remap(temps, DEROULE[i - 1][0], DEROULE[i][0], DEROULE[i - 1][1], DEROULE[i][1])
	return DEROULE[-1][1]


# Une boule ou un pilier de magie : on montre plutôt celui qui l'a lancé.
static func _qui_a_frappe(coup: Coup) -> Node3D:
	if coup == null or not is_instance_valid(coup.attaquant):
		return null
	if coup.attaquant.has_method(&"lanceur"):
		return coup.attaquant.call(&"lanceur")
	return coup.attaquant


# --- La place de la caméra -----------------------------------------------------

func _poser_la_camera() -> void:
	_arrivee = _jusqu_au_mur(_heros.global_position, _heros.arret_prevu())
	var du_heros: PackedVector3Array = _points_du_heros()
	var de_l_autre: PackedVector3Array = _points_de_l_adversaire()
	var vue: Dictionary = _meilleure_vue(du_heros, de_l_autre)
	if vue.is_empty() and not de_l_autre.is_empty():
		_adversaire = null
		vue = _meilleure_vue(du_heros, PackedVector3Array())
	if vue.is_empty():
		return
	_place_debut = vue["place"]
	_place_fin = vue["place_fin"]
	_regard_debut = vue["regard"]
	_regard_fin = vue["regard_fin"]
	_camera = Camera3D.new()
	_camera.fov = CHAMP_DE_VISION
	_camera.cull_mask = _heros.camera().cull_mask
	_camera.set_cull_mask_value(CALQUE_DES_SIGNES, false)
	_ranger_les_textes(1 << (CALQUE_DES_SIGNES - 1))
	_camera.far = _heros.camera().far
	_camera.attributes = _heros.camera().attributes
	add_child(_camera)
	_camera.make_current()


func _points_du_heros() -> PackedVector3Array:
	var points: PackedVector3Array = []
	for hauteur: float in HAUTEURS_DU_HEROS:
		points.append(_heros.global_position + Vector3.UP * hauteur)
	points.append(_a_terre(LONGUEUR_A_TERRE))
	return points


# Un point de son corps quand il sera couché, à `distance` de ses pieds. S'il
# tombe contre un mur, sa tête entre dedans : on s'arrête juste devant.
func _a_terre(distance: float) -> Vector3:
	return _jusqu_au_mur(_arrivee, _arrivee - _heros.direction_regard() * distance) + Vector3.UP * HAUTEUR_A_TERRE


# Le chemin entre deux points du sol, arrêté par un mur s'il y en a un.
func _jusqu_au_mur(depart: Vector3, arrivee: Vector3) -> Vector3:
	var hauteur: Vector3 = Vector3.UP * HAUTEUR_A_TERRE
	var rayon := PhysicsRayQueryParameters3D.create(depart + hauteur, arrivee + hauteur, _masque_du_decor())
	var choc: Dictionary = _heros.get_world_3d().direct_space_state.intersect_ray(rayon)
	return arrivee if choc.is_empty() else depart.lerp((choc["position"] as Vector3) - hauteur, 0.8)


func _points_de_l_adversaire() -> PackedVector3Array:
	var points: PackedVector3Array = []
	if adversaire() == null or _adversaire.global_position.distance_to(_heros.global_position) > DISTANCE_MAX_DE_L_ADVERSAIRE:
		_adversaire = null
		return points
	var taille: float = (_adversaire as Ennemi).taille_du_corps() if _adversaire is Ennemi else 1.0
	for part: float in [0.5, 0.95]:
		points.append(_adversaire.global_position + Vector3.UP * taille * part)
	return points


# Essaie toutes les places. Répond { place, regard, place_fin, regard_fin }, ou
# rien si le héros est toujours caché.
func _meilleure_vue(du_heros: PackedVector3Array, de_l_autre: PackedVector3Array) -> Dictionary:
	var ici: Vector3 = _heros.global_position
	var axe: Vector3 = _axe_du_coup()
	var centre: Vector3 = ici
	var haut: float = du_heros[2].y - ici.y
	if not de_l_autre.is_empty():
		var ecart: float = Vector2(_adversaire.global_position.x - ici.x, _adversaire.global_position.z - ici.z).length()
		centre += axe * minf(ecart * 0.5, CENTRE_MAX)
		haut = maxf(haut, de_l_autre[1].y - ici.y)
	centre.y = ici.y + haut * 0.5
	var points: PackedVector3Array = du_heros + de_l_autre
	var cote_du_joueur: float = signf(axe.cross(_heros.camera().global_position - ici).y)
	var regard_fin: Vector3 = centre.lerp(_a_terre(LONGUEUR_A_TERRE * 0.5), PART_DU_REGARD)
	var a_terre: PackedVector3Array = [_a_terre(0.0), _a_terre(LONGUEUR_A_TERRE)]
	var meilleure: Dictionary = {}
	var meilleur_cout: float = COUT_HEROS_CACHE
	for angle: float in ANGLES:
		for cote: float in [1.0, -1.0]:
			for hauteur: float in HAUTEURS:
				var vers: Vector3 = axe.rotated(Vector3.UP, deg_to_rad(angle) * cote)
				var place: Vector3 = _reculer_pour_tout_voir(centre, vers, ici.y + hauteur, points)
				if place == Vector3.INF:
					continue
				var place_fin: Vector3 = place.lerp(regard_fin, PART_DE_L_APPROCHE)
				if not _tout_tient(place_fin, regard_fin, a_terre):
					continue
				var cout: float = absf(angle - ANGLE_IDEAL) * COUT_PAR_DEGRE + place.distance_to(centre) * COUT_PAR_METRE
				if cote_du_joueur != 0.0 and cote != cote_du_joueur:
					cout += COUT_AUTRE_COTE
				if cout >= meilleur_cout or not _le_chemin_est_libre(place, place_fin):
					continue
				cout += _ce_qui_cache(place, du_heros, de_l_autre)
				if _est_cache(place_fin, a_terre[0], _masque_du_decor()) or _est_cache(place_fin, a_terre[1], _masque_du_decor()):
					continue
				if cout < meilleur_cout:
					meilleur_cout = cout
					meilleure = {"place": place, "regard": centre, "place_fin": place_fin, "regard_fin": regard_fin}
	return meilleure


# Du héros vers celui qui l'a frappé, à plat.
func _axe_du_coup() -> Vector3:
	var axe: Vector3 = _heros.direction_regard()
	if adversaire() != null:
		axe = _adversaire.global_position - _heros.global_position
	elif not _direction_du_coup.is_zero_approx():
		axe = -_direction_du_coup
	axe.y = 0.0
	return axe.normalized() if axe.length() > 0.05 else _heros.direction_regard()


# La place la plus proche d'où tous les points tiennent dans l'image.
func _reculer_pour_tout_voir(centre: Vector3, vers: Vector3, hauteur: float, points: PackedVector3Array) -> Vector3:
	for distance: float in DISTANCES:
		var place: Vector3 = centre + vers * distance
		place.y = hauteur
		if _tout_tient(place, centre, points):
			return place
	return Vector3.INF


# Vrai si tous ces points sont à l'image, entre les bandes noires.
func _tout_tient(place: Vector3, regard: Vector3, points: PackedVector3Array) -> bool:
	var ecran: Vector2 = get_viewport().get_visible_rect().size
	var demi_haut: float = tan(deg_to_rad(CHAMP_DE_VISION) * 0.5)
	var demi_large: float = demi_haut * ecran.x / ecran.y * (1.0 - MARGE_DE_COTE)
	demi_haut *= 1.0 - MARGE_DU_HAUT
	var vue: Transform3D = Transform3D(Basis.IDENTITY, place).looking_at(regard).affine_inverse()
	for point: Vector3 in points:
		var vu: Vector3 = vue * point
		if vu.z > -0.5 or absf(vu.x) > -vu.z * demi_large or absf(vu.y) > -vu.z * demi_haut:
			return false
	return true


# Du début à la fin, elle ne traverse ni un mur ni une créature.
func _le_chemin_est_libre(debut: Vector3, fin: Vector3) -> bool:
	var boule := SphereShape3D.new()
	boule.radius = RAYON_DE_LA_CAMERA
	var question := PhysicsShapeQueryParameters3D.new()
	question.shape = boule
	question.collision_mask = _masque_du_decor() | ZonesTouche.MASQUE_ENNEMIS
	var pas: int = ceili(debut.distance_to(fin) / RAYON_DE_LA_CAMERA)
	for i: int in pas + 1:
		question.transform = Transform3D(Basis.IDENTITY, debut.lerp(fin, float(i) / pas))
		if not _heros.get_world_3d().direct_space_state.intersect_shape(question, 1).is_empty():
			return false
	return true


# Un mur ou une autre créature entre la caméra et eux.
func _ce_qui_cache(place: Vector3, du_heros: PackedVector3Array, de_l_autre: PackedVector3Array) -> float:
	var cout: float = 0.0
	for point: Vector3 in du_heros:
		if _est_cache(place, point, _masque_du_decor()):
			return COUT_HEROS_CACHE
		if _est_cache(place, point, ZonesTouche.MASQUE_ENNEMIS):
			cout += COUT_CREATURE_DEVANT
	var caches: int = 0
	for point: Vector3 in de_l_autre:
		if _est_cache(place, point, _masque_du_decor()):
			caches += 1
	# On ne le voit pas du tout : autant ne filmer que le héros, de plus près.
	if not de_l_autre.is_empty() and caches == de_l_autre.size():
		return COUT_HEROS_CACHE
	return cout + caches * COUT_ADVERSAIRE_CACHE


func _est_cache(place: Vector3, point: Vector3, masque: int) -> bool:
	var rayon := PhysicsRayQueryParameters3D.create(place, point, masque)
	if _adversaire is CollisionObject3D:
		rayon.exclude = [(_adversaire as CollisionObject3D).get_rid()]
	return not _heros.get_world_3d().direct_space_state.intersect_ray(rayon).is_empty()


func _masque_du_decor() -> int:
	return BlocsGris.COUCHE_MONDE | SolDesPieds.COUCHE_CAMERA

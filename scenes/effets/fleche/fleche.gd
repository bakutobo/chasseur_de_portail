extends Node3D
class_name Fleche
## Fleche : une flèche tirée par le héros.
##
## C'est une vraie flèche : elle avance, elle retombe un peu, et elle peut
## rater si la cible bouge. À chaque image de physique, on trace un trait entre
## l'endroit où était sa pointe et celui où elle est : ce que ce trait
## rencontre est touché. (Une flèche rapide fait presque un mètre par image :
## sans ce trait, elle passerait à travers les murs fins.)
##
## Ce qu'elle touche :
##   - une créature : la flèche se plante dans l'os le plus proche et bouge avec
##     elle. Elle l'annonce (`creature_touchee`) ; c'est `arc_heros.gd` qui
##     calcule les dégâts. À la mort de la créature, une flèche sur deux tombe
##     au sol, intacte ;
##   - un objet cassable (tonneau, pot) : il se casse ;
##   - le décor : elle s'y plante.
##
## Une flèche intacte se ramasse en marchant à côté. Une flèche cassée
## disparaît au bout d'un moment.

## Une créature vient d'être touchée. `os` : le nom de l'os (« DEF-head »...).
signal creature_touchee(ennemi: Ennemi, os: String, point: Vector3, direction: Vector3)

const MODELE: PackedScene = preload("res://assets/modeles/arc/fleche.glb")
## De l'encoche (l'origine du modèle) à la pointe.
const LONGUEUR: float = 0.89
## La flèche tombe moins vite qu'un caillou : elle est longue et légère.
const GRAVITE: float = 14.0
const DUREE_DE_VOL_MAX: float = 4.0
## De combien la pointe s'enfonce (dans le décor, dans un corps).
const ENFONCEE_DANS_LE_DECOR: float = 0.1
const ENFONCEE_DANS_UN_CORPS: float = 0.16
## La part des flèches qu'on retrouve entières.
const CHANCE_INTACTE_DANS_LE_DECOR: float = 0.7
const CHANCE_INTACTE_DANS_UN_CORPS: float = 0.5
## Une flèche cassée reste visible ce temps-là, puis disparaît.
const DUREE_CASSEE: float = 12.0
const DISTANCE_POUR_RAMASSER: float = 1.4
## Pas plus de flèches que ça dans le monde : les plus vieilles s'effacent.
const NOMBRE_MAX: int = 30
const GROUPE: StringName = &"fleches"
const COUCHE_DU_MONDE: int = 1
## En se plantant, la flèche vibre un instant.
const DUREE_VIBRATION: float = 0.35
const ANGLE_VIBRATION: float = 0.05
## Les noms qui veulent dire « c'est du bois » dans le décor, pour le bruit.
const MOTS_DU_BOIS: Array[String] = ["bois", "tonneau", "caisse", "arbre", "porte", "etal",
		"charrette", "poutre", "banc", "mannequin", "barriere", "table"]

var _vitesse: Vector3 = Vector3.ZERO
var _temps: float = 0.0
var _vole: bool = false
var _est_a_ramasser: bool = false
var _heros: Node3D = null
var _pointe_avant: Vector3 = Vector3.ZERO
var _modele: Node3D = null


## Ce que le trait d'une flèche (ou de la visée) peut rencontrer.
static func masque() -> int:
	return COUCHE_DU_MONDE | ZonesTouche.MASQUE_ENNEMIS | ObjetPhysique.COUCHE | SolDesPieds.COUCHE_CAMERA


## La courbe qu'une flèche va suivre, sans la tirer (mêmes calculs que le vrai
## vol). Répond { points, touche } : les places de la pointe, à chaque
## pas, jusqu'à ce qu'elle rencontre ; `touche` est `null` si elle ne rencontre rien.
static func prevoir(monde: World3D, encoche: Vector3, vitesse: Vector3, controle: Vector3,
		sauf: Array[RID]) -> Dictionary:
	var points := PackedVector3Array()
	var pas: float = 1.0 / Engine.physics_ticks_per_second
	var avant: Vector3 = controle
	for _image: int in roundi(DUREE_DE_VOL_MAX / pas):
		var pointe: Vector3 = encoche + vitesse.normalized() * LONGUEUR
		var question := PhysicsRayQueryParameters3D.create(avant, pointe, masque())
		question.hit_from_inside = true
		question.exclude = sauf
		var reponse: Dictionary = monde.direct_space_state.intersect_ray(question)
		if not reponse.is_empty():
			points.append(reponse["position"])
			return {"points": points, "touche": reponse["collider"]}
		points.append(pointe)
		avant = pointe
		vitesse.y -= GRAVITE * pas
		encoche += vitesse * pas
	return {"points": points, "touche": null}


func _ready() -> void:
	add_to_group(GROUPE)
	_modele = MODELE.instantiate()
	add_child(_modele)
	var toutes: Array[Node] = get_tree().get_nodes_in_group(GROUPE)
	if toutes.size() > NOMBRE_MAX:
		toutes[0].queue_free()


## La flèche part. `encoche` : d'où elle part ; `controle` : un point près du
## héros, pour toucher aussi ce qui est collé à lui.
func lancer(encoche: Vector3, vitesse: Vector3, heros: Node3D, controle: Vector3) -> void:
	_heros = heros
	_vitesse = vitesse
	_vole = true
	_temps = 0.0
	_orienter(encoche, vitesse)
	_pointe_avant = controle
	_avancer_la_pointe()


func _physics_process(delta: float) -> void:
	_temps += delta
	if _vole:
		_vitesse.y -= GRAVITE * delta
		_orienter(global_position + _vitesse * delta, _vitesse)
		_avancer_la_pointe()
		if _vole and _temps > DUREE_DE_VOL_MAX:
			queue_free()
	elif _est_a_ramasser and _heros_est_a_cote():
		if Partie.ramasser_une_fleche():
			Sons.jouer("fleche_ramasser")
			queue_free()


# --- Le vol ------------------------------------------------------------------

func _orienter(encoche: Vector3, vers: Vector3) -> void:
	var haut: Vector3 = Vector3.UP if absf(vers.normalized().y) < 0.99 else Vector3.RIGHT
	global_transform = Transform3D(Basis.looking_at(vers, haut), encoche)


func _pointe() -> Vector3:
	return global_position - global_basis.z * LONGUEUR


# Regarde ce qu'il y a entre l'ancienne place de la pointe et la nouvelle.
func _avancer_la_pointe() -> void:
	var pointe: Vector3 = _pointe()
	var question := PhysicsRayQueryParameters3D.create(_pointe_avant, pointe, masque())
	question.hit_from_inside = true
	if _heros is CollisionObject3D:
		question.exclude = [(_heros as CollisionObject3D).get_rid()]
	var reponse: Dictionary = get_world_3d().direct_space_state.intersect_ray(question)
	if reponse.is_empty():
		_pointe_avant = pointe
		return
	_vole = false
	_temps = 0.0
	var direction: Vector3 = _vitesse.normalized()
	var touche: Node3D = reponse["collider"] as Node3D
	var point: Vector3 = reponse["position"]
	if touche is Ennemi:
		_se_planter_dans_un_corps(touche as Ennemi, point, direction)
	elif touche is ObjetPhysique:
		var a_plat: Vector3 = Vector3(direction.x, 0.0, direction.z).normalized()
		(touche as ObjetPhysique).casser(a_plat)
		Sons.jouer("fleche_bois", point)
		_tomber_au_sol(point, CHANCE_INTACTE_DANS_LE_DECOR)
	else:
		_se_planter_dans_le_decor(touche, point, direction)


func _se_planter_dans_le_decor(decor: Node3D, point: Vector3, direction: Vector3) -> void:
	global_position = point - direction * (LONGUEUR - ENFONCEE_DANS_LE_DECOR)
	Sons.jouer("fleche_bois" if _est_en_bois(decor) else "fleche_pierre", point)
	_vibrer()
	_choisir_son_sort(CHANCE_INTACTE_DANS_LE_DECOR)


# --- Dans une créature -------------------------------------------------------

# La forme de collision d'une créature est un gros cylindre. On cherche donc
# l'os le plus proche du trajet de la flèche, pour la planter dans le VRAI corps.
func _se_planter_dans_un_corps(ennemi: Ennemi, point: Vector3, direction: Vector3) -> void:
	var nom_de_l_os: String = ""
	var os: int = -1
	var squelettes: Array[Node] = ennemi.find_children("*", "Skeleton3D", true, false)
	var squelette: Skeleton3D = null
	if not squelettes.is_empty():
		squelette = squelettes[0] as Skeleton3D
		var trouve: Dictionary = _os_touche(squelette, point, direction)
		if not trouve.is_empty():
			os = trouve["os"]
			point = trouve["point"]
			nom_de_l_os = squelette.get_bone_name(os)
	global_position = point - direction * (LONGUEUR - ENFONCEE_DANS_UN_CORPS)

	# La flèche suit l'os (ou la créature, si elle n'a pas de squelette).
	var support: Node3D = ennemi
	if os >= 0:
		var attache := BoneAttachment3D.new()
		attache.bone_name = nom_de_l_os
		squelette.add_child(attache)
		support = attache
	reparent(support, true)
	_vibrer()
	ennemi.mort.connect(_on_ennemi_mort.bind(ennemi), CONNECT_ONE_SHOT)
	creature_touchee.emit(ennemi, nom_de_l_os, point, direction)


# Répond { os, point } : la capsule du corps la plus proche du trajet, et
# l'endroit où la flèche entre dedans.
func _os_touche(squelette: Skeleton3D, point: Vector3, direction: Vector3) -> Dictionary:
	var vers_le_squelette: Transform3D = squelette.global_transform.affine_inverse()
	var debut: Vector3 = vers_le_squelette * (point - direction * 0.3)
	var fin: Vector3 = vers_le_squelette * (point + direction * 3.0)
	var meilleur: Dictionary = {}
	var meilleur_ecart: float = INF
	for capsule: Dictionary in CorpsEnCapsules.mesurer(squelette).capsules:
		var pose: Transform3D = squelette.get_bone_global_pose(capsule["os"])
		var proches: PackedVector3Array = Geometry3D.get_closest_points_between_segments(
				debut, fin, pose * (capsule["bas"] as Vector3), pose * (capsule["haut"] as Vector3))
		var rayon: float = capsule["rayon"] * absf(pose.basis.get_scale().x)
		# Traversée : on préfère la première sur le trajet. Sinon, la plus proche.
		var ecart: float = maxf(0.0, proches[0].distance_to(proches[1]) - rayon) * 100.0 \
				+ debut.distance_to(proches[0])
		if ecart < meilleur_ecart:
			meilleur_ecart = ecart
			var axe: Vector3 = proches[1]
			var entree: Vector3 = axe + (proches[0] - axe).limit_length(rayon) \
					- (fin - debut).normalized() * rayon * 0.8
			meilleur = {"os": capsule["os"], "point": squelette.global_transform * entree}
	return meilleur


func _on_ennemi_mort(ennemi: Ennemi) -> void:
	# On laisse une autre flèche au sol : celle-ci part avec la créature.
	if randf() >= CHANCE_INTACTE_DANS_UN_CORPS or not ennemi.is_inside_tree():
		return
	var autre := Fleche.new()
	var ou: Vector3 = ennemi.global_position + Vector3(randf_range(-0.6, 0.6), 0.8, randf_range(-0.6, 0.6))
	var heros: Node3D = _heros
	(func() -> void:
		ennemi.get_parent().add_child(autre)
		autre._heros = heros
		autre._tomber_au_sol(ou, 1.0)).call_deferred()


# --- Après le vol ------------------------------------------------------------

# La flèche se couche sur le sol, sous `point`.
func _tomber_au_sol(point: Vector3, chance_intacte: float) -> void:
	var question := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.2, point + Vector3.DOWN * 6.0,
			COUCHE_DU_MONDE)
	var sol: Dictionary = get_world_3d().direct_space_state.intersect_ray(question)
	if sol.is_empty():
		queue_free()
		return
	var angle: float = randf() * TAU
	var normale: Vector3 = sol["normal"]
	var couchee: Vector3 = Vector3(cos(angle), 0.0, sin(angle)).slide(normale)
	global_transform = Transform3D(Basis.looking_at(couchee, normale),
			sol["position"] + normale * 0.02 - couchee.normalized() * LONGUEUR * 0.5)
	_choisir_son_sort(chance_intacte)


func _choisir_son_sort(chance_intacte: float) -> void:
	_est_a_ramasser = randf() < chance_intacte
	if not _est_a_ramasser:
		var fin: Tween = create_tween()
		fin.tween_interval(DUREE_CASSEE)
		fin.tween_callback(queue_free)


func _heros_est_a_cote() -> bool:
	return is_instance_valid(_heros) \
			and _heros.global_position.distance_to(_milieu_le_plus_proche()) < DISTANCE_POUR_RAMASSER


# Une flèche plantée dans un mur est à hauteur de poitrine : on compte
# seulement la distance à plat si elle est à portée de main.
func _milieu_le_plus_proche() -> Vector3:
	var milieu: Vector3 = global_position - global_basis.z * LONGUEUR * 0.5
	var hauteur: float = milieu.y - _heros.global_position.y
	if hauteur > -0.6 and hauteur < 2.3:
		milieu.y = _heros.global_position.y
	return milieu


func _vibrer() -> void:
	var vibre: Tween = create_tween()
	vibre.tween_method(func(t: float) -> void:
			_modele.rotation.x = sin(t * TAU * 6.0) * ANGLE_VIBRATION * (1.0 - t), 0.0, 1.0, DUREE_VIBRATION)


func _est_en_bois(decor: Node3D) -> bool:
	var noms: String = ""
	var noeud: Node = decor
	for _etage: int in 3:
		if noeud == null:
			break
		noms += String(noeud.name).to_lower() + " "
		noeud = noeud.get_parent()
	return MOTS_DU_BOIS.any(func(mot: String) -> bool: return noms.contains(mot))

extends SalleChateau
class_name SalleMine
## SalleMine : un combat de la mine. C'est une salle du château (`SalleChateau`)
## avec trois différences :
##   - les barrières sont de grosses portes de planches et de fer ;
##   - les créatures arrivent par GROUPES, au fil de la descente : quand le
##     héros atteint un endroit, ou quand le groupe d'avant est presque battu ;
##   - elles sortent des galeries qui s'ouvrent dans les murs, toujours DEVANT
##     le héros. S'il est juste à la sortie, elles attendent qu'il s'écarte.
##
## Une fiche (tableau SALLES de mine.gd) a donc, en plus de celles du château,
## une liste `groupes`. Chaque groupe est un dictionnaire :
##   - `dormeurs` : [[scène, place, regard], ...] des mineurs figés sur place
##     dès le chargement, qui s'éveillent ;
##   - `galeries` : [[bouche, sortie, [scènes]], ...] ;
##   - `endroit`  : [centre, taille] la zone où le héros le fait venir ;
##   - `reste`    : il vient quand il ne reste que tant de créatures.
## Sans `endroit` ni `reste`, il vient dès que la salle se ferme. Un groupe
## d'un endroit que le héros a sauté vient avec le suivant, et `rattrapage`
## ([centre, taille], avant la sortie) fait venir tous ceux qui restent : même
## en tombant d'un palier à l'autre, la salle ne peut pas rester bloquée.

## Une créature sort d'une galerie si le héros en est à cette distance. Sinon,
## elle attend que le joueur regarde vers elle, d'un peu plus loin que
## `PLACE_MINIMUM`. S'il reste planté là, elle finit par sortir quand même :
## la salle ne doit pas rester bloquée.
const PLACE_LIBRE: float = 9.0
const PLACE_MINIMUM: float = 5.0
const DELAI_AVANT_DE_REESSAYER: float = 0.25
const ESSAIS_AVANT_DE_SORTIR: int = 60
## Ce que le joueur voit, de chaque côté du milieu de l'image.
const DEMI_ANGLE_DE_VUE: float = deg_to_rad(55.0)
## Elles sortent d'une même galerie à la file, un peu à gauche, un peu à droite.
const ECART_DANS_UN_GROUPE: float = 0.7
const PAS_DE_COTE: float = 0.7
const ECART_ENTRE_LES_REVEILS: float = 0.6
## Le temps qu'un mineur met à se redresser.
const DUREE_DU_REVEIL: float = 0.9

var _groupes: Array = []
var _groupe_est_venu: Array[bool] = []
var _rattrapage: Array = []
var _dormeurs: Array[Array] = []
var _est_ouverte: bool = false   # Le délai du début est passé.
var _endroit_atteint: int = -1


func configurer(numero_salle: int, fiche: Dictionary, liste: Array[PackedScene]) -> void:
	super(numero_salle, fiche, liste)
	_groupes = fiche["groupes"]
	_rattrapage = fiche.get("rattrapage", [])
	_apparitions = _groupes   # Pas de portail : tout passe par les groupes.


func laisser_nettoyee() -> void:
	super()
	_groupes = []
	_rattrapage = []
	_est_ouverte = true


## Vrai quand toutes ses créatures sont battues.
func est_nettoyee() -> bool:
	return _est_ouverte and _en_vie <= 0 and _a_venir <= 0


## Vrai entre le moment où elle se ferme et celui où elle est nettoyée.
func est_en_combat() -> bool:
	return _est_lancee and not est_nettoyee()


func _ready() -> void:
	super()
	for i: int in _groupes.size():
		_groupe_est_venu.append(false)
		if _groupes[i].has("endroit"):
			_poser_un_endroit(i, _groupes[i]["endroit"])
	if not _rattrapage.is_empty():
		_poser_un_endroit(_groupes.size(), _rattrapage)


func _poser_un_endroit(numero_du_groupe: int, endroit: Array) -> void:
	var zone := Area3D.new()
	zone.name = "Endroit%d" % numero_du_groupe
	zone.collision_layer = 1 << 6    # couche 7 : interactions
	zone.collision_mask = 1 << 1     # couche 2 : le héros
	var forme := BoxShape3D.new()
	forme.size = endroit[1]
	var collision := CollisionShape3D.new()
	collision.shape = forme
	collision.position = endroit[0]
	zone.add_child(collision)
	zone.body_entered.connect(func(_corps: Node3D) -> void:
		_endroit_atteint = maxi(_endroit_atteint, numero_du_groupe)
		_faire_venir())
	add_child(zone)


# --- Les créatures ------------------------------------------------------------

# Des mineurs figés au travail : on les prend pour des morts.
func _poser_les_statues() -> void:
	for groupe: Dictionary in _groupes:
		var dormeurs: Array[Creature] = []
		for dormeur: Array in groupe.get("dormeurs", []):
			var creature: Creature = Apparitions.poser_statue(get_parent(), dormeur[0], dormeur[1], dormeur[2])
			creature.set_meta(&"dormeur", true)
			_preparer(creature)
			dormeurs.append(creature)
		_dormeurs.append(dormeurs)


func _lancer_les_apparitions() -> void:
	# On compte tout de suite tous les groupes : la salle ne s'ouvre pas avant.
	_en_vie = 0
	_a_venir = 0
	for i: int in _groupes.size():
		for dormeur: Creature in _dormeurs[i]:
			if is_instance_valid(dormeur) and not dormeur.est_mort:
				_en_vie += 1
		for galerie: Array in _groupes[i].get("galeries", []):
			_a_venir += (galerie[2] as Array).size()
	_est_ouverte = true
	if _en_vie + _a_venir == 0:
		_terminer()
		return
	_faire_venir()


# Fait venir tous les groupes dont c'est l'heure.
func _faire_venir() -> void:
	if not _est_ouverte:
		return
	for i: int in _groupes.size():
		if _groupe_est_venu[i]:
			continue
		var groupe: Dictionary = _groupes[i]
		if groupe.has("endroit") and i > _endroit_atteint:
			continue
		if groupe.has("reste") and _en_vie + _a_venir - _nombre_dans(groupe) > int(groupe["reste"]):
			continue
		_groupe_est_venu[i] = true
		_lancer_le_groupe(i)


func _nombre_dans(groupe: Dictionary) -> int:
	var total: int = 0
	for galerie: Array in groupe.get("galeries", []):
		total += (galerie[2] as Array).size()
	return total


func _lancer_le_groupe(numero_du_groupe: int) -> void:
	var delai: float = 0.001
	for dormeur: Creature in _dormeurs[numero_du_groupe]:
		_plus_tard(delai, _reveiller.bind(dormeur))
		delai += ECART_ENTRE_LES_REVEILS
	for galerie: Array in _groupes[numero_du_groupe].get("galeries", []):
		var scenes: Array = galerie[2]
		for i: int in scenes.size():
			var cote: Vector3 = (galerie[1] - galerie[0]).cross(Vector3.UP).normalized() * PAS_DE_COTE * (i % 3 - 1)
			_plus_tard(0.3 + i * ECART_DANS_UN_GROUPE, _sortir.bind(scenes[i], galerie[0], galerie[1] + cote))


func _reveiller(dormeur: Creature) -> void:
	if not is_instance_valid(dormeur) or dormeur.est_mort:
		return
	var place: Vector3 = dormeur.global_position
	Apparitions._lueur(get_parent(), place + Vector3.UP * 1.8, 0.8)
	Apparitions._poussiere(get_parent(), place + Vector3.UP * 1.4, 0.6, 24)
	Sons.jouer("garde_eveil", place)
	dormeur.figer(false)
	dormeur.jouer_un_geste_de_mise_en_scene(&"repos")
	var heros: Node3D = get_tree().get_first_node_in_group(&"heros") as Node3D
	var regard: Vector3 = heros.global_position - place if heros != null else -dormeur.global_basis.z
	var tour: Tween = dormeur.create_tween()
	tour.tween_property(dormeur, "rotation:y",
			dormeur.rotation.y + angle_difference(dormeur.rotation.y, atan2(-regard.x, -regard.z)), DUREE_DU_REVEIL)
	tour.tween_callback(Apparitions._liberer.bind(dormeur, regard, _on_creature_arrivee))


func _sortir(scene: PackedScene, bouche: Vector3, sortie: Vector3, essais: int = 0) -> void:
	var heros: Node3D = get_tree().get_first_node_in_group(&"heros") as Node3D
	if heros != null and essais < ESSAIS_AVANT_DE_SORTIR and not _est_loyal(heros, sortie):
		_plus_tard(DELAI_AVANT_DE_REESSAYER, _sortir.bind(scene, bouche, sortie, essais + 1))
		return
	var creature: Creature = Apparitions.sortir_d_une_fissure(get_parent(), scene, bouche, sortie, _on_creature_arrivee)
	_a_venir -= 1
	_en_vie += 1
	_preparer(creature)


func _est_loyal(heros: Node3D, sortie: Vector3) -> bool:
	var ecart: Vector3 = (sortie - heros.global_position) * Vector3(1, 0, 1)
	if ecart.length() >= PLACE_LIBRE:
		return true
	var camera: Camera3D = get_viewport().get_camera_3d()
	if ecart.length() < PLACE_MINIMUM or camera == null:
		return false
	return (-camera.global_basis.z * Vector3(1, 0, 1)).angle_to(ecart) < DEMI_ANGLE_DE_VUE


func _on_creature_morte() -> void:
	super()
	if _est_ouverte and _en_vie + _a_venir > 0:
		_faire_venir()


# --- Les barrières --------------------------------------------------------------

# Des madriers debout, tenus par des traverses et des ferrures : on ferme un
# puits de mine comme ça quand il est devenu dangereux.
func _fabriquer_herse(fiche: Dictionary) -> StaticBody3D:
	var corps: StaticBody3D = super(fiche)
	corps.get_child(1).queue_free()
	corps.add_child(_dessiner_barriere(fiche["largeur"], fiche["hauteur"]))
	return corps


static func _dessiner_barriere(largeur: float, hauteur: float) -> MeshInstance3D:
	var hasard := RandomNumberGenerator.new()
	hasard.seed = roundi(largeur * 100.0)
	var bois := SurfaceTool.new()
	bois.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fer := SurfaceTool.new()
	fer.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Les madriers, un peu inégaux, avec un jour entre eux.
	var nombre: int = roundi(largeur / 0.42)
	var pas: float = largeur / nombre
	for i: int in nombre:
		var haut: float = hauteur - hasard.randf_range(0.0, 0.3)
		_ajouter_une_boite(bois, Transform3D(Basis(Vector3.BACK, hasard.randf_range(-0.012, 0.012)),
				Vector3(-largeur / 2.0 + pas * (i + 0.5), haut / 2.0, hasard.randf_range(-0.02, 0.02))),
				Vector3(pas - hasard.randf_range(0.03, 0.1), haut, 0.13))
	# Trois traverses et une écharpe en biais, devant et derrière.
	for cote: float in [-1.0, 1.0]:
		for h: float in [0.35, hauteur * 0.5, hauteur - 0.5]:
			_ajouter_une_boite(bois, Transform3D(Basis.IDENTITY, Vector3(0.0, h, 0.13 * cote)), Vector3(largeur, 0.24, 0.12))
			for x: float in [-largeur / 2.0 + 0.25, 0.0, largeur / 2.0 - 0.25]:
				_ajouter_une_boite(fer, Transform3D(Basis.IDENTITY, Vector3(x, h, 0.17 * cote)), Vector3(0.16, 0.34, 0.08))
		var montee: float = hauteur - 1.0
		_ajouter_une_boite(bois, Transform3D(Basis(Vector3.BACK, atan2(montee, largeur) * cote),
				Vector3(0.0, hauteur * 0.5, 0.21 * cote)), Vector3(Vector2(largeur, montee).length() - 0.4, 0.2, 0.08))
	# Les sabots de fer du bas, qui mordent le sol.
	for i: int in nombre:
		_ajouter_une_boite(fer, Transform3D(Basis(Vector3.BACK, PI / 4.0), Vector3(-largeur / 2.0 + pas * (i + 0.5), 0.03, 0.0)),
				Vector3(0.14, 0.14, 0.12))
	var maillage: ArrayMesh = bois.commit()
	fer.commit(maillage)
	maillage.surface_set_material(0, MatieresMine.matiere("Bois"))
	maillage.surface_set_material(1, MatieresMine.matiere("Rouille"))
	var dessin := MeshInstance3D.new()
	dessin.mesh = maillage
	return dessin


# Une boîte dont les images suivent la longueur (un mètre = une unité).
static func _ajouter_une_boite(outil: SurfaceTool, place: Transform3D, taille: Vector3) -> void:
	var d: Vector3 = taille / 2.0
	for face: Array in [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
			[Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
			[Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]]:
		var n: Vector3 = face[0]
		var u: Vector3 = face[1]
		var v: Vector3 = n.cross(u)
		var long_u: float = absf(u.dot(taille))
		var long_v: float = absf(v.dot(taille))
		# Le fil du bois court dans le sens le plus long.
		var tourne: bool = long_v > long_u
		var coins: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
		for k: int in [0, 2, 1, 0, 3, 2]:
			var c: Vector2 = coins[k]
			var uv := Vector2(c.x * long_u, c.y * long_v) / 2.0
			outil.set_normal((place.basis * n).normalized())
			outil.set_uv((Vector2(uv.x, uv.y) if tourne else Vector2(uv.y, uv.x)) + Vector2(place.origin.x, place.origin.z) * 1.7)
			outil.set_color(Color.WHITE)
			outil.add_vertex(place * (n * d + u * c.x * absf(u.dot(d)) + v * c.y * absf(v.dot(d))))

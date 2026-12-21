extends Node3D
class_name EclatArme
## EclatArme : un bref reflet de lumière sur l'arme d'un ennemi qui va frapper.
##
## Il remplace le « ! » rouge au-dessus de la tête : c'est le signe qu'on voit
## venir le coup, mais comme dans la réalité, sur l'arme elle-même. Une
## petite étoile de lumière chaude (un point et deux traits en croix)
## s'allume d'un coup sur la pointe, puis s'éteint en un quart de seconde.
##
##     EclatArme.lancer(parent, position_de_la_pointe)
##     EclatArme.lancer(parent, position, 1.6)   # plus gros (un boss)

## La couleur du reflet : un blanc chaud, pas un rouge de dessin animé.
const COULEUR: Color = Color(1.0, 0.93, 0.78, 0.95)
## La taille de l'étoile (mètres) : le point du milieu, et la longueur des traits.
const TAILLE_DU_POINT: float = 0.32
const LONGUEUR_DES_TRAITS: float = 1.1
const EPAISSEUR_DES_TRAITS: float = 0.05
## Il s'allume vite et s'éteint un peu moins vite.
const DUREE_ALLUMAGE: float = 0.06
const DUREE_EXTINCTION: float = 0.22

static var _matiere: StandardMaterial3D = null


## Fait briller un reflet à `position` (dans le monde). `taille` : 1 pour une
## créature, plus pour un boss.
static func lancer(parent: Node, position: Vector3, taille: float = 1.0) -> EclatArme:
	var eclat := EclatArme.new()
	eclat._fabriquer()
	parent.add_child(eclat)
	eclat.global_position = position
	eclat.scale = Vector3.ONE * 0.01
	var anime: Tween = eclat.create_tween()
	anime.tween_property(eclat, "scale", Vector3.ONE * taille, DUREE_ALLUMAGE) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	anime.tween_property(eclat, "scale", Vector3.ONE * 0.01, DUREE_EXTINCTION) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	anime.tween_callback(eclat.queue_free)
	return eclat


func _fabriquer() -> void:
	var matiere: StandardMaterial3D = _la_matiere()
	# Un point rond au milieu, et deux traits fins : une étoile à quatre branches.
	for taille: Vector2 in [Vector2.ONE * TAILLE_DU_POINT,
			Vector2(LONGUEUR_DES_TRAITS, EPAISSEUR_DES_TRAITS),
			Vector2(EPAISSEUR_DES_TRAITS, LONGUEUR_DES_TRAITS)]:
		var carre := QuadMesh.new()
		carre.size = taille
		carre.material = matiere
		var morceau := MeshInstance3D.new()
		morceau.mesh = carre
		morceau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(morceau)


# Une seule matière pour tous les reflets : lumière qui s'ajoute (elle éclaire
# sans masquer), toujours tournée vers la caméra, vue même derrière le corps.
static func _la_matiere() -> StandardMaterial3D:
	if _matiere != null:
		return _matiere
	_matiere = StandardMaterial3D.new()
	_matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_matiere.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_matiere.billboard_keep_scale = true
	_matiere.no_depth_test = true
	_matiere.albedo_color = COULEUR
	var tache := GradientTexture2D.new()
	tache.fill = GradientTexture2D.FILL_RADIAL
	tache.fill_from = Vector2(0.5, 0.5)
	tache.fill_to = Vector2(1.0, 0.5)
	var degrade := Gradient.new()
	degrade.set_color(0, Color.WHITE)
	degrade.set_color(1, Color(1, 1, 1, 0))
	degrade.add_point(0.25, Color(1, 1, 1, 0.55))
	tache.gradient = degrade
	_matiere.albedo_texture = tache
	return _matiere

class_name MatieresVertombre
## MatieresVertombre : les matières de la ville de la forêt.
##
## Dans Blender (`vertombre.py`), chaque pièce a une matière d'une seule couleur
## avec un NOM. `habiller()` remplace :
##   - l'écorce, les ronces, le sol, les rochers, les feuilles : par les nôtres,
##     avec de vraies photos (Poly Haven, CC0 : `assets/textures/vertombre/`) ;
##   - tout le reste (pierre, enduit, bois, vitres, tissus) : par celles du
##     village (`MatieresVille`), que la ville partage.
##
## `reverdir()` change la saison : les mêmes images passent de l'automne au vert.
## Rien n'est chargé deux fois.

const DOSSIER: String = "res://assets/textures/vertombre/"
const VILLE: String = "res://assets/textures/ville/"
const SHADER_ECORCE: Shader = preload("res://scenes/zones/vertombre/ecorce_vertombre.gdshader")
const SHADER_SOL: Shader = preload("res://scenes/zones/vertombre/sol_vertombre.gdshader")
const SHADER_FEUILLES: Shader = preload("res://scenes/zones/vertombre/feuilles_vertombre.gdshader")
const CARTE_BRUIT: Texture2D = preload("res://assets/textures/ville/bruit.png")

## Les bois vivants et morts : la photo, puis les réglages d'`ecorce_vertombre`.
const ECORCES: Dictionary = {
	"Ecorce": {"photo": "ecorce", "taille": 2.6, "teinte": Vector3(1.25, 1.12, 1.0), "clarte_moyenne": 0.095, "relief": 1.7},
	"EcorceMorte": {"photo": "ecorce_morte", "taille": 3.0, "teinte": Vector3(0.62, 0.62, 0.64), "clarte_moyenne": 0.19,
			"relief": 1.8, "mousse": 0.45},
	"Ronce": {"photo": "ronce", "taille": 0.9, "teinte": Vector3(0.95, 0.72, 0.72), "clarte_moyenne": 0.045, "relief": 1.5,
			"mousse": 0.0},
}
## Les feuilles : les trois teintes de la palette (sombre, moyenne, claire) et la
## lumière qui passe au travers, en automne puis délivrée.
const FEUILLES: Dictionary = {
	"Rameaux": [
		[Color(0.36, 0.15, 0.08), Color(0.66, 0.35, 0.13), Color(0.82, 0.63, 0.27), Color(0.42, 0.24, 0.08)],
		[Color(0.16, 0.29, 0.07), Color(0.38, 0.52, 0.13), Color(0.72, 0.74, 0.26), Color(0.36, 0.42, 0.08)]],
	"SousBois": [
		[Color(0.27, 0.21, 0.09), Color(0.47, 0.39, 0.15), Color(0.68, 0.52, 0.22), Color(0.25, 0.2, 0.06)],
		[Color(0.13, 0.25, 0.07), Color(0.27, 0.43, 0.12), Color(0.52, 0.6, 0.22), Color(0.2, 0.3, 0.06)]],
}
## Le lierre et les herbes du village, en automne puis délivrés : [claire, sombre].
const PLANTES_DU_VILLAGE: Dictionary = {
	"Herbes": [[Color(0.86, 0.72, 0.46), Color(0.6, 0.5, 0.36)], [Color(1.0, 1.0, 0.9), Color(0.78, 0.84, 0.7)]],
	"Feuillage": [[Color(0.95, 0.55, 0.36), Color(0.62, 0.42, 0.3)], [Color(0.98, 0.98, 0.84), Color(0.62, 0.7, 0.62)]],
}
## Les matières sans photo : [couleur, rugosité].
const UNIES: Dictionary = {
	"Champignon": [Color(0.62, 0.42, 0.25), 0.6], "Fiole": [Color(0.42, 0.05, 0.05), 0.1], "FioleVerte": [Color(0.12, 0.36, 0.14), 0.1],
}

## Au-delà de ces distances (en mètres), les petites pièces et l'herbe s'effacent.
const DISTANCE_DETAILS: float = 46.0
const DISTANCE_HERBES: float = 52.0
const FONDU_DE_DISTANCE: float = 7.0

static var _faites: Dictionary = {}


## Habille tout le décor posé sous `decor` et règle les ombres de chaque morceau.
static func habiller(decor: Node) -> void:
	for piece: MeshInstance3D in decor.find_children("*", "MeshInstance3D", true, false):
		_ranger(piece)
		for i: int in piece.mesh.get_surface_count():
			var ancienne: Material = piece.mesh.surface_get_material(i)
			if ancienne != null:
				piece.set_surface_override_material(i, matiere(ancienne))


## La matière du jeu qui remplace une matière de Blender.
static func matiere(ancienne: Material) -> Material:
	var nom: String = ancienne.resource_name
	if not _faites.has(nom):
		var neuve: Material = _fabriquer(nom)
		if neuve == null:
			neuve = MatieresVille.matiere(ancienne, false)
		# On change leurs teintes : il nous en faut une copie, pas celle du village.
		_faites[nom] = neuve.duplicate() if PLANTES_DU_VILLAGE.has(nom) else neuve
	return _faites[nom]


## La saison : 0 = l'automne étouffé, 1 = la forêt délivrée. Entre les deux, tout
## reverdit peu à peu (la mort du Jardinier).
static func reverdir(part: float) -> void:
	for nom: String in _faites:
		var m: ShaderMaterial = _faites[nom] as ShaderMaterial
		if m == null:
			continue
		if m.shader == SHADER_ECORCE or m.shader == SHADER_SOL:
			m.set_shader_parameter(&"verdure", part)
		elif FEUILLES.has(nom):
			for i: int in 4:
				m.set_shader_parameter([&"teinte_sombre", &"teinte_moyenne", &"teinte_claire", &"transparence"][i],
						(FEUILLES[nom][0][i] as Color).lerp(FEUILLES[nom][1][i], part))
		elif PLANTES_DU_VILLAGE.has(nom):
			for i: int in 2:
				m.set_shader_parameter([&"teinte_claire", &"teinte_sombre"][i],
						lerp(PLANTES_DU_VILLAGE[nom][0][i], PLANTES_DU_VILLAGE[nom][1][i], part))
	MatieresVille.eclairer_les_fenetres(lerpf(0.7, 0.45, part))


# Ombres et distance d'affichage selon le genre de morceau (voir `vertombre.py`).
static func _ranger(piece: MeshInstance3D) -> void:
	var nom: String = String(piece.name).trim_prefix("Etouffee_").trim_prefix("Delivree_")
	# La forêt au loin et le sol n'ont pas besoin d'ombre ; les couronnes de la
	# ville et les ronces, si : c'est leur ombre qui fait la forêt.
	var fait_de_l_ombre: bool = nom.begins_with("Lointain_Couronnes_") and not nom.contains("_F") and not nom.contains("Jeunes") \
			or nom.begins_with("Lointain_Ronces") or nom.begins_with("Lointain_Branches")
	for debut: String in ["Details", "Sol", "Herbes", "Feuillage", "Lointain", "Eau"]:
		if nom.begins_with(debut) and not fait_de_l_ombre:
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if nom.begins_with("Falaise"):
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	var distance: float = DISTANCE_DETAILS if nom.begins_with("Details") else (DISTANCE_HERBES if nom.begins_with("Herbes") else 0.0)
	if distance > 0.0:
		piece.visibility_range_end = distance
		piece.visibility_range_end_margin = FONDU_DE_DISTANCE
		piece.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


# Nulle si cette matière est celle du village.
static func _fabriquer(nom: String) -> Material:
	if ECORCES.has(nom):
		var reglages: Dictionary = (ECORCES[nom] as Dictionary).duplicate()
		var photo: String = DOSSIER + reglages["photo"]
		reglages.erase("photo")
		return _de(SHADER_ECORCE, reglages.merged({"image": load(photo + "_albedo.jpg"), "image_relief": load(photo + "_normal.jpg"),
				"image_rugosite": load(photo + "_rugosite.jpg")}))
	if UNIES.has(nom):
		var unie := StandardMaterial3D.new()
		unie.albedo_color = UNIES[nom][0]
		unie.roughness = UNIES[nom][1]
		return unie
	match nom:
		"Rameaux":
			return _de(SHADER_FEUILLES, {"image_feuilles": load(DOSSIER + "rameaux.png")})
		"SousBois":
			return _de(SHADER_FEUILLES, {"image_feuilles": load(DOSSIER + "sousbois.png"), "balancement": 0.05, "frisson": 0.012,
					"ecart_des_arbres": 0.2, "seuil": 0.35})
		"SolForet":
			var images: Dictionary = {"chemin": load(VILLE + "terre_albedo.jpg"), "chemin_relief": load(VILLE + "terre_normal.jpg")}
			for couche: Array in [["humus", "humus"], ["feuilles", "feuilles_mortes"], ["herbe", "herbe_rase"]]:
				images[couche[0]] = load(DOSSIER + couche[1] + "_albedo.jpg")
				images[couche[0] + "_relief"] = load(DOSSIER + couche[1] + "_normal.jpg")
			return _de(SHADER_SOL, images)
		"Rocher":
			return _de(MatieresVille.SHADER_MATIERE, {"image": load(DOSSIER + "rocher_albedo.jpg"), "image_relief": load(DOSSIER + "rocher_normal.jpg"),
					"image_rugosite": load(DOSSIER + "rocher_rugosite.jpg"), "taille": 3.2, "teinte": Vector3(0.8, 0.8, 0.8), "relief": 1.6,
					"ecart_des_pieces": 0.1, "taches": 0.5, "salete": 0.0, "mousse": 0.9, "coulures": 0.6, "clarte_moyenne": 0.14})
		"Lueur":
			var lueur := StandardMaterial3D.new()
			lueur.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			lueur.albedo_color = Color(0.05, 0.085, 0.025)
			return lueur
	return null


static func _de(shader: Shader, reglages: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter(&"bruit", CARTE_BRUIT)
	for cle: String in reglages:
		m.set_shader_parameter(StringName(cle), reglages[cle])
	return m

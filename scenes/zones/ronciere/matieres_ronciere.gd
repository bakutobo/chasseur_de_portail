class_name MatieresRonciere
## MatieresRonciere : les matières du donjon de la forêt.
##
## Le bois mort, les ronces, le sol et les feuilles sont ceux de Vertombre
## (`MatieresVertombre`). Ici : la sève et les champignons qui luisent, et les
## ombres, réglées pour un arbre creux où la lumière ne doit pas passer les murs.

const SHADER_SEVE: Shader = preload("res://scenes/zones/ronciere/seve.gdshader")
const COULEUR_CHAMPIGNON: Color = Color(0.5, 0.8, 0.52)
## Les ronces d'ici : la même matière que dans la rue, plus claire, car le jour
## n'entre presque pas. Il faut lire leurs épines et leur couleur de loin.
const TEINTE_DES_RONCES := Vector3(2.3, 1.55, 1.6)
const DISTANCE_DES_RADICELLES: float = 45.0

static var _ronce: ShaderMaterial = null
static var _seve: ShaderMaterial = null
static var _champignon: StandardMaterial3D = null


## Habille tout le décor posé sous `decor`.
static func habiller(decor: Node) -> void:
	MatieresVertombre.habiller(decor)
	for piece: MeshInstance3D in decor.find_children("*", "MeshInstance3D", true, false):
		var nom: String = piece.name
		for i: int in piece.mesh.get_surface_count():
			var ancienne: Material = piece.mesh.surface_get_material(i)
			if ancienne == null:
				continue
			match ancienne.resource_name:
				"Ronce":
					piece.set_surface_override_material(i, ronce())
				"Seve":
					piece.set_surface_override_material(i, seve())
					piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				"ChampignonLueur":
					piece.set_surface_override_material(i, _champignon_qui_luit())
		# Une paroi et un plancher n'ont qu'une face : la lumière passerait au travers.
		for debut: String in ["Paroi", "EcorceDehors", "Bouche", "Plafond", "Sol_Jardin", "Sol_Coeur"]:
			if nom.begins_with(debut):
				piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
		if nom.begins_with("Radicelles") or nom.begins_with("Polypores"):
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			piece.visibility_range_end = DISTANCE_DES_RADICELLES


## La ronce de l'arbre (le décor, les murs à casser, et les bras du boss).
static func ronce() -> ShaderMaterial:
	if _ronce == null:
		var modele := StandardMaterial3D.new()
		modele.resource_name = "Ronce"
		_ronce = (MatieresVertombre.matiere(modele) as ShaderMaterial).duplicate()
		_ronce.set_shader_parameter(&"teinte", TEINTE_DES_RONCES)
	return _ronce


## La sève : une seule matière pour toutes les plaies (et les racines du boss).
static func seve() -> ShaderMaterial:
	if _seve == null:
		_seve = ShaderMaterial.new()
		_seve.shader = SHADER_SEVE
		_seve.set_shader_parameter(&"bruit", MatieresVertombre.CARTE_BRUIT)
	return _seve


static func _champignon_qui_luit() -> StandardMaterial3D:
	if _champignon == null:
		_champignon = StandardMaterial3D.new()
		_champignon.albedo_color = Color(0.55, 0.62, 0.45)
		_champignon.roughness = 0.45
		_champignon.emission_enabled = true
		_champignon.emission = COULEUR_CHAMPIGNON
		_champignon.emission_energy_multiplier = 0.55
		_champignon.rim_enabled = true
		_champignon.rim = 0.4
	return _champignon


# --- Les maudits de l'arbre (`forestiers.py`) -----------------------------------------

const ECORCES_DES_BETES: Dictionary = {
	# nom : [photo, mètres par image, teinte, relief]
	"BoisMort": ["ecorce_morte", 0.95, Color(0.84, 0.77, 0.72), 2.0],
	"Ronce": ["ronce", 0.4, Color(1.7, 0.95, 0.9), 1.6],
	"BoisClair": ["ecorce_morte", 0.5, Color(1.0, 0.82, 0.62), 0.8],
	"Capsule": ["ecorce_morte", 0.6, Color(0.8, 0.55, 0.32), 1.0],
	"Osier": ["ecorce_morte", 0.4, Color(0.75, 0.52, 0.3), 1.0],
}
const COULEURS_DES_BETES: Dictionary = {
	# nom : [couleur, rugosité, métal]
	"Champignon": [Color(0.42, 0.3, 0.17), 0.8, 0.0],
	"Fer": [Color(0.62, 0.56, 0.5), 0.36, 0.8],
	"Noir": [Color(0.02, 0.015, 0.012), 1.0, 0.0],
}
## Pour les éclaircir ou les assombrir toutes ensemble.
const CLARTE_DES_BETES: float = 1.0

static var _des_betes: Dictionary = {}


## Habille une bête. Rend sa sève à elle : on peut l'éteindre (`vie`) sans
## toucher aux autres.
static func habiller_une_bete(modele: Node) -> ShaderMaterial:
	var sa_seve: ShaderMaterial = seve().duplicate()
	for piece: MeshInstance3D in modele.find_children("*", "MeshInstance3D", true, false):
		for i: int in piece.mesh.get_surface_count():
			var ancienne: Material = piece.mesh.surface_get_material(i)
			if ancienne != null:
				piece.set_surface_override_material(i, sa_seve if ancienne.resource_name == "Seve" else _matiere_de_bete(ancienne.resource_name))
	return sa_seve


static func _matiere_de_bete(nom: String) -> Material:
	if _des_betes.has(nom):
		return _des_betes[nom]
	var m := StandardMaterial3D.new()
	m.resource_name = nom
	m.vertex_color_use_as_albedo = true
	if ECORCES_DES_BETES.has(nom):
		var fiche: Array = ECORCES_DES_BETES[nom]
		var photo: String = MatieresVertombre.DOSSIER + fiche[0]
		m.albedo_texture = load(photo + "_albedo.jpg")
		m.normal_enabled = true
		m.normal_texture = load(photo + "_normal.jpg")
		m.normal_scale = fiche[3]
		m.roughness_texture = load(photo + "_rugosite.jpg")
		m.albedo_color = fiche[2] * CLARTE_DES_BETES
		m.uv1_scale = Vector3.ONE / float(fiche[1])
	elif nom == "Feuilles":
		m.albedo_texture = load(MatieresVertombre.DOSSIER + "rameaux.png")
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.45
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(0.72, 0.5, 0.3)
		m.roughness = 0.85
		m.backlight_enabled = true
		m.backlight = Color(0.25, 0.1, 0.03)
	else:
		var fiche: Array = COULEURS_DES_BETES.get(nom, [Color.MAGENTA, 1.0, 0.0])
		m.albedo_color = fiche[0]
		m.roughness = fiche[1]
		m.metallic = fiche[2]
		m.cull_mode = BaseMaterial3D.CULL_DISABLED if nom == "Fer" else BaseMaterial3D.CULL_BACK
	_des_betes[nom] = m
	return m

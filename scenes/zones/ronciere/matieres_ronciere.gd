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

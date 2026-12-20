class_name ChateauMatieres
## ChateauMatieres : les vraies matières du château, avec leurs textures.
##
## Dans Blender (`chateau.py`), chaque pièce a une matière d'une seule couleur
## avec un NOM : « PierreMur », « Dalles », « Bois »... Ici, on fabrique pour
## chaque nom une matière texturée (couleur, relief, rugosité), et
## `habiller(noeud)` remplace toutes les matières d'un modèle par les nôtres.
##
## Les textures sont posées en « triplanaire » : Godot les projette depuis
## les trois directions (dessus, devant, côté), à la taille réelle. Il n'y a
## donc pas besoin de déplier les modèles dans Blender, et la pierre a la même
## taille partout.
##
## Les textures sont dans assets/textures/chateau/ (Poly Haven, CC0 : voir LICENCE.txt).

const DOSSIER: String = "res://assets/textures/chateau/"

## Pour chaque matière : la texture, sa taille dans le monde (en mètres),
## une teinte, la force du relief, le métal. Les matières absentes gardent
## celles de Blender.
const FICHES: Dictionary = {
	"PierreMur": {"texture": "pierre_mur", "taille": 3.0, "teinte": Color(0.82, 0.86, 0.94), "relief": 1.3},
	"PierreSombre": {"texture": "pierre_mur", "taille": 2.2, "teinte": Color(0.45, 0.47, 0.53), "relief": 1.2},
	"Dalles": {"texture": "dalles_sol", "taille": 3.2, "teinte": Color(1.0, 1.0, 1.0), "relief": 1.0},
	"PierreBrute": {"texture": "pierre_brute", "taille": 4.0, "teinte": Color(0.9, 0.92, 0.95), "relief": 1.4},
	"TerreHerbe": {"texture": "terre_herbe", "taille": 5.0, "teinte": Color(1.0, 1.0, 1.0), "relief": 1.0},
	"Bois": {"texture": "bois", "taille": 2.0, "teinte": Color(1.0, 1.0, 1.0), "relief": 1.0},
	"BoisSombre": {"texture": "bois", "taille": 1.6, "teinte": Color(0.5, 0.48, 0.46), "relief": 1.0},
	"Fer": {"texture": "fer", "taille": 1.2, "teinte": Color(0.62, 0.62, 0.66), "relief": 0.8, "metal": 0.65},
	"Or": {"texture": "fer", "taille": 1.0, "teinte": Color(1.2, 0.85, 0.4), "relief": 0.5, "metal": 1.0},
	"Tissu": {"texture": "tissu", "taille": 0.8, "teinte": Color(0.55, 0.5, 0.42), "relief": 0.7},
	"TissuRouge": {"texture": "tissu", "taille": 0.8, "teinte": Color(0.55, 0.08, 0.08), "relief": 0.7},
	"TissuNoir": {"texture": "tissu", "taille": 0.8, "teinte": Color(0.08, 0.08, 0.09), "relief": 0.7},
	"Tapis": {"texture": "tissu", "taille": 0.5, "teinte": Color(0.55, 0.1, 0.1), "relief": 0.8},
}
## Les matières à double face (tissus et toiles : on les voit des deux côtés).
const DOUBLE_FACE: Array[String] = ["TissuRouge", "TissuNoir", "Tissu", "Toile", "Lierre"]

static var _cache: Dictionary = {}


## La matière qui porte ce nom (fabriquée une seule fois).
static func matiere(nom: String) -> Material:
	if _cache.has(nom):
		return _cache[nom]
	var resultat: Material = _fabriquer(nom)
	_cache[nom] = resultat
	return resultat


## Remplace les matières de tous les modèles sous `noeud`.
static func habiller(noeud: Node) -> void:
	for maillage: MeshInstance3D in noeud.find_children("*", "MeshInstance3D", true, false):
		if maillage.mesh == null:
			continue
		for surface: int in maillage.mesh.get_surface_count():
			var actuelle: Material = maillage.mesh.surface_get_material(surface)
			if actuelle == null:
				continue
			var nouvelle: Material = matiere(actuelle.resource_name)
			if nouvelle != null:
				maillage.set_surface_override_material(surface, nouvelle)


static func _fabriquer(nom: String) -> Material:
	match nom:
		"Cristal":
			return _lueur(Color(0.6, 0.3, 1.0), Color("9b4dff"), 3.5)
		"Vitrail":
			return _lueur(Color(0.12, 0.16, 0.26), Color(0.3, 0.4, 0.75), 0.6)
		"Braise":
			return _lueur(Color(1.0, 0.4, 0.1), Color(1.0, 0.35, 0.08), 2.5)
		"Toile":
			var toile := StandardMaterial3D.new()
			toile.albedo_color = Color(0.75, 0.76, 0.8, 0.45)
			toile.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			toile.cull_mode = BaseMaterial3D.CULL_DISABLED
			toile.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			return toile
	if not FICHES.has(nom):
		return null
	var fiche: Dictionary = FICHES[nom]
	var m := StandardMaterial3D.new()
	m.resource_name = nom
	var texture: String = DOSSIER + fiche["texture"]
	m.albedo_texture = load(texture + "_albedo.jpg")
	m.albedo_color = fiche["teinte"]
	m.normal_enabled = true
	m.normal_texture = load(texture + "_normal.jpg")
	m.normal_scale = fiche["relief"]
	m.roughness = 1.0
	m.roughness_texture = load(texture + "_rugosite.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.metallic = fiche.get("metal", 0.0)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE / float(fiche["taille"])
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if nom in DOUBLE_FACE:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _lueur(couleur: Color, lueur: Color, force: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.emission_enabled = true
	m.emission = lueur
	m.emission_energy_multiplier = force
	m.roughness = 0.15
	m.metallic_specular = 0.9
	return m

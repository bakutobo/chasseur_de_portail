class_name MatieresBrumefer
## MatieresBrumefer : les vraies matières de Brumefer.
##
## Dans Blender (`brumefer.py`), chaque pièce a une matière d'une seule couleur
## avec un NOM : « PierreMur », « Ardoise », « Neige »... `habiller(noeud)` les
## remplace par les nôtres, texturées, avec la neige et la crasse.
##
## Toutes les photos étaient déjà dans le jeu (assets/textures/chateau et
## assets/textures/ville : Poly Haven, CC0, voir leurs LICENCE.txt). La neige,
## les vitres et les flocons sont calculés par leurs shaders.

const CHATEAU: String = "res://assets/textures/chateau/"
const VILLE: String = "res://assets/textures/ville/"
const SHADER_MATIERE: Shader = preload("res://scenes/zones/brumefer/matiere_brumefer.gdshader")
const SHADER_SOL: Shader = preload("res://scenes/zones/brumefer/sol_brumefer.gdshader")
const SHADER_NEIGE: Shader = preload("res://scenes/zones/brumefer/neige_brumefer.gdshader")
const SHADER_VITRE: Shader = preload("res://scenes/zones/brumefer/vitre_brumefer.gdshader")
const SHADER_MONTAGNE: Shader = preload("res://scenes/zones/brumefer/montagne_brumefer.gdshader")

## Pour chaque matière : la photo, puis les réglages du shader
## `matiere_brumefer.gdshader` qui changent (les autres gardent leur valeur).
const FICHES: Dictionary = {
	"PierreMur": {"photo": CHATEAU + "pierre_mur", "taille": 3.0, "teinte": Vector3(0.5, 0.55, 0.64), "gris": 0.5,
			"relief": 1.4},
	"PierreMaison": {"photo": CHATEAU + "pierre_mur", "taille": 2.3, "teinte": Vector3(0.43, 0.46, 0.52), "gris": 0.35,
			"relief": 1.5},
	"PierreTaille": {"photo": VILLE + "pierre", "taille": 1.7, "teinte": Vector3(0.33, 0.37, 0.44), "gris": 0.6,
			"ecart_des_pieces": 0.3},
	"Marche": {"photo": CHATEAU + "dalles_sol", "taille": 2.2, "teinte": Vector3(0.95, 1.05, 1.2), "gris": 0.6,
			"rugosite": 0.8, "ecart_des_pieces": 0.3},
	"Roche": {"photo": CHATEAU + "pierre_brute", "taille": 5.0, "teinte": Vector3(2.1, 2.35, 2.75), "gris": 0.5,
			"relief": 1.6, "ecart_des_pieces": 0.12},
	"Ardoise": {"photo": VILLE + "pierre", "taille": 1.1, "teinte": Vector3(0.17, 0.2, 0.26), "gris": 0.8,
			"suit_les_uv": true, "ecart_des_pieces": 0.5, "rugosite": 0.75, "neige": 0.35},
	"Bois": {"photo": VILLE + "bois", "taille": 1.3, "teinte": Vector3(0.62, 0.57, 0.53), "gris": 0.25,
			"suit_les_uv": true, "relief": 1.3, "ecart_des_pieces": 0.42},
	"BoisSombre": {"photo": VILLE + "bois", "taille": 1.1, "teinte": Vector3(0.29, 0.26, 0.24), "gris": 0.25,
			"suit_les_uv": true, "relief": 1.3, "ecart_des_pieces": 0.3},
	"Fer": {"photo": CHATEAU + "fer", "taille": 0.9, "teinte": Vector3(0.45, 0.48, 0.54), "gris": 0.7, "metal": 0.7,
			"rugosite": 0.75},
	"Rouille": {"photo": CHATEAU + "fer", "taille": 1.1, "teinte": Vector3(0.75, 0.62, 0.55), "gris": 0.2, "metal": 0.45},
	"Minerai": {"photo": CHATEAU + "pierre_brute", "taille": 1.4, "teinte": Vector3(2.0, 2.1, 2.5), "gris": 0.6,
			"metal": 0.3, "rugosite": 0.6, "ecart_des_pieces": 0.5, "neige": 0.4},
	"Charbon": {"photo": CHATEAU + "pierre_brute", "taille": 1.2, "teinte": Vector3(0.5, 0.52, 0.58), "gris": 0.9,
			"rugosite": 0.6, "ecart_des_pieces": 0.4, "neige": 0.35},
	"Tissu": {"photo": CHATEAU + "tissu", "taille": 0.9, "teinte": Vector3(0.42, 0.46, 0.46), "gris": 0.5},
	"Corde": {"photo": CHATEAU + "tissu", "taille": 0.4, "teinte": Vector3(0.4, 0.33, 0.26), "gris": 0.2},
}

static var _cache: Dictionary = {}
static var _bruit: NoiseTexture2D = null


## La matière qui porte ce nom (fabriquée une seule fois).
static func matiere(nom: String) -> Material:
	if not _cache.has(nom):
		_cache[nom] = _fabriquer(nom)
	return _cache[nom]


## Un bruit gris et doux, partagé par tous les shaders de la zone.
static func bruit() -> NoiseTexture2D:
	if _bruit == null:
		var generateur := FastNoiseLite.new()
		generateur.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		generateur.frequency = 0.012
		generateur.fractal_octaves = 5
		_bruit = NoiseTexture2D.new()
		_bruit.width = 512
		_bruit.height = 512
		_bruit.seamless = true
		_bruit.seamless_blend_skirt = 0.25
		_bruit.generate_mipmaps = true
		_bruit.noise = generateur
	return _bruit


## Remplace les matières de tous les modèles sous `noeud`.
static func habiller(noeud: Node) -> void:
	for maillage: MeshInstance3D in noeud.find_children("*", "MeshInstance3D", true, false):
		if maillage.mesh == null:
			continue
		for surface: int in maillage.mesh.get_surface_count():
			var actuelle: Material = maillage.mesh.surface_get_material(surface)
			var nouvelle: Material = matiere(actuelle.resource_name) if actuelle != null else null
			if nouvelle != null:
				maillage.set_surface_override_material(surface, nouvelle)


## Allume ou éteint les fenêtres et les lanternes « B » (celles qui attendent
## que la forge soit rallumée), et la braise du four.
static func rallumer(oui: bool) -> void:
	for nom: String in ["FenetreB", "VerreB"]:
		(matiere(nom) as ShaderMaterial).set_shader_parameter("allumee", 1.0 if oui else 0.0)
	var braise := matiere("Braise") as StandardMaterial3D
	braise.emission_enabled = oui
	braise.albedo_color = Color(0.9, 0.35, 0.1) if oui else Color(0.045, 0.042, 0.042)


static func _fabriquer(nom: String) -> Material:
	match nom:
		"Sol":
			return _sol()
		"Neige":
			return _de(SHADER_NEIGE, {})
		"FenetreA", "FenetreB":
			return _de(SHADER_VITRE, {"force": 1.9})
		"VerreA", "VerreB":
			return _de(SHADER_VITRE, {"force": 6.0, "lueur": Color(1.0, 0.6, 0.26)})
		"Montagne":
			return _de(SHADER_MONTAGNE, {"roche": load(CHATEAU + "pierre_brute_albedo.jpg")})
		"Sapin":
			return _de(SHADER_MONTAGNE, {"arbre": 1.0})
		"Braise":
			return _unie(Color(0.9, 0.35, 0.1), 1.0, Color(1.0, 0.3, 0.06), 3.0)
		"Cristal":
			return _unie(Color(0.35, 0.2, 0.6), 0.2, Color("9b4dff"), 1.3)
		"Fiole":
			return _unie(Color(0.4, 0.05, 0.05), 0.08)
		"Glace":
			return _unie(Color(0.62, 0.72, 0.82), 0.12)
		"Noir":
			return _unie(Color(0.006, 0.006, 0.008), 0.9)
	return _texturee(nom) if FICHES.has(nom) else null


static func _texturee(nom: String) -> ShaderMaterial:
	var reglages: Dictionary = (FICHES[nom] as Dictionary).duplicate()
	var photo: String = reglages["photo"]
	reglages.erase("photo")
	reglages["image"] = load(photo + "_albedo.jpg")
	reglages["image_relief"] = load(photo + "_normal.jpg")
	reglages["image_rugosite"] = load(photo + "_rugosite.jpg")
	return _de(SHADER_MATIERE, reglages)


static func _sol() -> ShaderMaterial:
	return _de(SHADER_SOL, {
		"pave": load(CHATEAU + "dalles_sol_albedo.jpg"),
		"pave_relief": load(CHATEAU + "dalles_sol_normal.jpg"),
		"pave_rugosite": load(CHATEAU + "dalles_sol_rugosite.jpg"),
		"terre": load(VILLE + "terre_albedo.jpg"),
		"terre_relief": load(VILLE + "terre_normal.jpg"),
	})


static func _de(shader: Shader, reglages: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("bruit", bruit())
	for cle: String in reglages:
		m.set_shader_parameter(cle, reglages[cle])
	return m


static func _unie(couleur: Color, rugosite: float, lueur: Color = Color.BLACK, force: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.roughness = rugosite
	if force > 0.0:
		m.emission_enabled = true
		m.emission = lueur
		m.emission_energy_multiplier = force
	return m

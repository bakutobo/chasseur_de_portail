class_name MatieresMine
## MatieresMine : les vraies matières de la mine.
##
## Comme `MatieresBrumefer`, mais sans neige : la roche suinte et se veine de
## violet autour des cristaux. Dans Blender (`mine.py`), chaque pièce a une
## matière avec un NOM ; `habiller(noeud)` la remplace par la nôtre.
##
## Toutes les photos étaient déjà dans le jeu (assets/textures/chateau et
## assets/textures/ville : Poly Haven, CC0, voir leurs LICENCE.txt).

const CHATEAU: String = "res://assets/textures/chateau/"
const VILLE: String = "res://assets/textures/ville/"
const SHADER_MATIERE: Shader = preload("res://scenes/zones/mine/matiere_mine.gdshader")
const SHADER_CRISTAL: Shader = preload("res://scenes/zones/mine/cristal_mine.gdshader")
const SHADER_FONTE: Shader = preload("res://scenes/zones/mine/fonte_mine.gdshader")

## La photo, puis les réglages de `matiere_mine.gdshader` qui changent.
const FICHES: Dictionary = {
	"RocheMine": {"photo": CHATEAU + "pierre_brute", "taille": 4.2, "teinte": Vector3(4.6, 4.4, 4.3), "gris": 0.45,
			"relief": 1.7, "ecart_des_pieces": 0.15, "mouille": 0.9, "veine": 1.0},
	"Houille": {"photo": CHATEAU + "pierre_brute", "taille": 3.0, "teinte": Vector3(2.3, 2.3, 2.45), "gris": 0.85,
			"relief": 1.9, "rugosite": 0.72, "ecart_des_pieces": 0.15, "mouille": 0.9, "veine": 1.0},
	"SolMine": {"photo": VILLE + "terre", "taille": 2.6, "teinte": Vector3(0.44, 0.4, 0.36), "gris": 0.55,
			"relief": 1.3, "ecart_des_pieces": 0.0, "mouille": 0.8},
	"Dalle": {"photo": CHATEAU + "dalles_sol", "taille": 3.2, "teinte": Vector3(0.95, 0.92, 0.9), "gris": 0.6,
			"rugosite": 0.85, "ecart_des_pieces": 0.0, "mouille": 0.3},
	"Brique": {"photo": CHATEAU + "pierre_mur", "taille": 1.7, "teinte": Vector3(0.78, 0.5, 0.4), "gris": 0.6, "relief": 1.5},
	"PierreMur": {"photo": CHATEAU + "pierre_mur", "taille": 2.6, "teinte": Vector3(0.62, 0.6, 0.6), "gris": 0.5, "relief": 1.4},
	"PierreTaille": {"photo": VILLE + "pierre", "taille": 1.7, "teinte": Vector3(0.52, 0.52, 0.54), "gris": 0.6},
	"Roche": {"photo": CHATEAU + "pierre_brute", "taille": 4.2, "teinte": Vector3(2.5, 2.42, 2.4), "gris": 0.45, "relief": 1.7},
	# L'intérieur d'un mur de pierre, quand il casse.
	"CoeurDePierre": {"photo": CHATEAU + "pierre_brute", "taille": 1.8, "teinte": Vector3(7.0, 6.8, 6.6), "gris": 0.7,
			"relief": 1.8},
	"Planche": {"photo": VILLE + "bois", "taille": 1.3, "teinte": Vector3(1.0, 0.86, 0.72), "gris": 0.2, "suit_les_uv": true,
			"relief": 1.3, "ecart_des_pieces": 0.4},
	"Bois": {"photo": VILLE + "bois", "taille": 1.3, "teinte": Vector3(0.85, 0.74, 0.64), "gris": 0.2, "suit_les_uv": true,
			"relief": 1.3, "ecart_des_pieces": 0.35},
	"BoisSombre": {"photo": VILLE + "bois", "taille": 1.1, "teinte": Vector3(0.56, 0.47, 0.4), "gris": 0.2, "suit_les_uv": true,
			"relief": 1.4, "ecart_des_pieces": 0.3},
	"Fer": {"photo": CHATEAU + "fer", "taille": 0.9, "teinte": Vector3(0.6, 0.6, 0.63), "gris": 0.7, "metal": 0.6, "rugosite": 0.75},
	"Rouille": {"photo": CHATEAU + "fer", "taille": 1.1, "teinte": Vector3(1.0, 0.74, 0.58), "gris": 0.1, "metal": 0.35},
	"Minerai": {"photo": CHATEAU + "pierre_brute", "taille": 1.4, "teinte": Vector3(2.3, 2.2, 2.3), "gris": 0.6, "metal": 0.3,
			"rugosite": 0.6, "ecart_des_pieces": 0.5},
	"Charbon": {"photo": CHATEAU + "pierre_brute", "taille": 1.2, "teinte": Vector3(0.65, 0.65, 0.7), "gris": 0.9,
			"rugosite": 0.55, "ecart_des_pieces": 0.4},
	"Tissu": {"photo": CHATEAU + "tissu", "taille": 0.9, "teinte": Vector3(0.3, 0.22, 0.15), "gris": 0.4},
	"Corde": {"photo": CHATEAU + "tissu", "taille": 0.4, "teinte": Vector3(0.7, 0.56, 0.4), "gris": 0.2},
}

static var _cache: Dictionary = {}


## La matière qui porte ce nom (fabriquée une seule fois).
static func matiere(nom: String) -> Material:
	if not _cache.has(nom):
		_cache[nom] = _fabriquer(nom)
	return _cache[nom]


## Remplace les matières de tous les modèles sous `noeud`.
static func habiller(noeud: Node) -> void:
	for maillage: MeshInstance3D in noeud.find_children("*", "MeshInstance3D", true, false):
		if maillage.mesh != null:
			habiller_un(maillage)


## Pareil, pour un seul maillage. `est_mobile` : il va bouger (une pierre qui
## tombe), alors sa photo est collée à lui et pas au monde, sinon elle glisserait.
static func habiller_un(maillage: MeshInstance3D, est_mobile: bool = false) -> void:
	for surface: int in maillage.mesh.get_surface_count():
		var actuelle: Material = maillage.mesh.surface_get_material(surface)
		if actuelle == null:
			continue
		var nouvelle: Material = matiere(actuelle.resource_name)
		if est_mobile and nouvelle is ShaderMaterial:
			nouvelle = _matiere_mobile(actuelle.resource_name)
		if nouvelle != null:
			maillage.set_surface_override_material(surface, nouvelle)


static func _matiere_mobile(nom: String) -> Material:
	var cle: String = nom + "_mobile"
	if not _cache.has(cle):
		var copie: ShaderMaterial = matiere(nom).duplicate() as ShaderMaterial
		copie.set_shader_parameter("suit_les_uv", true)
		_cache[cle] = copie
	return _cache[cle]


static func _fabriquer(nom: String) -> Material:
	match nom:
		"Cristal":
			return _de(SHADER_CRISTAL, {})
		"Fonte":
			return _de(SHADER_FONTE, {})
	if FICHES.has(nom):
		var reglages: Dictionary = (FICHES[nom] as Dictionary).duplicate()
		var photo: String = reglages["photo"]
		reglages.erase("photo")
		reglages["image"] = load(photo + "_albedo.jpg")
		reglages["image_relief"] = load(photo + "_normal.jpg")
		reglages["image_rugosite"] = load(photo + "_rugosite.jpg")
		return _de(SHADER_MATIERE, reglages)
	# Le verre des lanternes, le noir : ceux de la ville.
	return MatieresBrumefer.matiere(nom)


static func _de(shader: Shader, reglages: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("bruit", MatieresBrumefer.bruit())
	for cle: String in reglages:
		m.set_shader_parameter(cle, reglages[cle])
	return m

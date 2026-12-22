extends RefCounted
class_name MatieresVille
## MatieresVille : habille le décor du village avec de vraies matières.
##
## Dans Blender (`village_outils.py`), chaque pièce a une matière d'une seule
## couleur avec un NOM : « PierreMur », « Tuile », « BoisSombre »... Au
## lancement, `habiller()` remplace chacune par une matière texturée :
##   - la pierre, l'enduit, le bois, les tuiles : `matiere_ville.gdshader`, avec
##     de vraies photos (Poly Haven, CC0 : voir `assets/textures/ville/LICENCE.txt`).
##     Le tableau `FICHES` dit quelle photo va où, et avec quels réglages ;
##   - le sol, le pays autour, l'eau, les tissus, les plantes, les vitres :
##     chacun son shader.
##
## Il range aussi les morceaux du décor (voir l'en-tête de `ville_accueil.py`) :
## les petites pièces, les pavés et l'herbe ne font pas d'ombre, et s'effacent
## quand on s'éloigne.
##
## Quand la tempête se lève, `eclairer_les_fenetres` allume tout le village.

const DOSSIER: String = "res://assets/textures/ville/"
const SHADER_MATIERE: Shader = preload("res://scenes/zones/ville_accueil/matiere_ville.gdshader")
const SHADER_SOL: Shader = preload("res://scenes/zones/ville_accueil/sol_ville.gdshader")
const SHADER_PAYSAGE: Shader = preload("res://scenes/zones/ville_accueil/paysage_ville.gdshader")
const SHADER_EAU: Shader = preload("res://scenes/zones/ville_accueil/eau.gdshader")
const SHADER_TISSU: Shader = preload("res://scenes/zones/ville_accueil/tissu_au_vent.gdshader")
const SHADER_FEUILLAGE: Shader = preload("res://scenes/zones/ville_accueil/feuillage.gdshader")
## Les fenêtres sont les mêmes qu'à Brumefer.
const SHADER_VITRE: Shader = preload("res://scenes/zones/brumefer/vitre_brumefer.gdshader")
const CARTE_BRUIT: Texture2D = preload("res://assets/textures/ville/bruit.png")
const CARTE_VAGUES: Texture2D = preload("res://assets/textures/ville/eau_normal.png")

## Une matière : [début du nom dans Blender, photo, réglages]. La première
## ligne qui correspond gagne. `couleur` : 0 = la couleur de la photo, 1 = celle
## de Blender. Les autres réglages sont ceux du shader.
const FICHES: Array = [
	["Pave", "pave", {"taille": 1.1, "couleur": 0.6, "relief": 1.1, "ecart_des_pieces": 0.42, "taches": 0.25, "mousse": 0.25,
			"salete": 0.0, "rugosite": 0.85}],
	["Dalle", "pierre", {"taille": 2.6, "couleur": 0.85, "relief": 1.0, "ecart_des_pieces": 0.2, "mousse": 0.22, "salete": 0.0}],
	["Marche", "pierre", {"taille": 1.9, "couleur": 0.8, "relief": 1.2, "ecart_des_pieces": 0.28, "mousse": 0.4, "salete": 0.2}],
	["Gravure", "pierre", {"taille": 2.5, "couleur": 0.85, "mousse": 0.0, "salete": 0.0}],
	["PierreLevee", "pierre", {"taille": 1.5, "couleur": 0.7, "relief": 1.6, "ecart_des_pieces": 0.3, "taches": 0.45, "salete": 0.7,
			"hauteur_salete": 1.0, "mousse": 0.8, "coulures": 0.8}],
	["PierreMaison", "pierre_maison", {"taille": 2.7, "couleur": 0.8, "relief": 1.4, "ecart_des_pieces": 0.18, "taches": 0.25,
			"variation": 0.8, "salete": 0.75, "hauteur_salete": 1.1, "mousse": 0.55, "coulures": 0.5}],
	["PierreMur", "pierre_maison", {"taille": 3.6, "couleur": 0.82, "relief": 1.5, "ecart_des_pieces": 0.2, "taches": 0.4,
			"variation": 0.5, "salete": 0.8, "hauteur_salete": 1.9, "mousse": 0.7, "coulures": 1.0}],
	["PierreTaille", "pierre", {"taille": 1.7, "couleur": 0.8, "relief": 1.4, "ecart_des_pieces": 0.26, "taches": 0.25,
			"variation": 0.4, "salete": 0.55, "hauteur_salete": 0.9, "mousse": 0.45, "coulures": 0.6}],
	["ChateauLointain", "pierre", {"taille": 16.0, "couleur": 0.9, "salete": 0.0, "mousse": 0.0, "coulures": 0.0}],
	["Enduit", "enduit", {"taille": 2.2, "couleur": 0.75, "relief": 1.0, "ecart_des_pieces": 0.05, "taches": 0.28, "variation": 1.0,
			"salete": 0.5, "hauteur_salete": 0.8, "coulures": 0.8, "mousse": 0.12}],
	["Volet", "bois", {"taille": 1.3, "couleur": 0.97, "relief": 1.2, "suit_les_uv": true, "ecart_des_pieces": 0.2, "mousse": 0.0,
			"taches": 0.3}],
	["BoisClair", "bois", {"taille": 1.3, "couleur": 0.9, "relief": 1.1, "suit_les_uv": true, "ecart_des_pieces": 0.3, "mousse": 0.1}],
	["Bardeau", "bois", {"taille": 0.9, "couleur": 0.7, "relief": 1.2, "suit_les_uv": true, "ecart_des_pieces": 0.42, "mousse": 0.6}],
	["Bois", "bois", {"taille": 1.2, "couleur": 0.75, "relief": 1.3, "suit_les_uv": true, "ecart_des_pieces": 0.32, "salete": 0.35,
			"hauteur_salete": 0.5, "mousse": 0.15}],
	["Tuile", "enduit", {"taille": 0.8, "couleur": 0.95, "relief": 1.3, "suit_les_uv": true, "ecart_des_pieces": 0.46, "taches": 0.3,
			"variation": 0.35, "mousse": 0.5, "salete": 0.0}],
	["TerreCuite", "enduit", {"taille": 0.9, "couleur": 0.95, "relief": 1.0, "suit_les_uv": true, "ecart_des_pieces": 0.3, "mousse": 0.3,
			"salete": 0.0}],
	["Ardoise", "pierre", {"taille": 1.1, "couleur": 0.95, "relief": 1.1, "suit_les_uv": true, "ecart_des_pieces": 0.42, "taches": 0.25,
			"mousse": 0.4, "rugosite": 0.8, "salete": 0.0}],
	["Terreau", "terre", {"taille": 1.0, "couleur": 0.9, "mousse": 0.2}],
	["Charbon", "pierre", {"taille": 0.8, "couleur": 0.95, "ecart_des_pieces": 0.4, "rugosite": 0.7, "mousse": 0.0}],
	["Paille", "herbe", {"taille": 0.6, "couleur": 1.0, "relief": 1.6, "ecart_des_pieces": 0.12, "mousse": 0.0, "salete": 0.0}],
	["Toile", "tissu", {"taille": 0.22, "couleur": 1.0, "suit_les_uv": true, "ecart_des_pieces": 0.15, "mousse": 0.0}],
	["Corde", "tissu", {"taille": 0.25, "couleur": 1.0, "mousse": 0.0}],
	["Cuir", "fer", {"taille": 0.8, "couleur": 1.0, "rugosite": 0.9, "mousse": 0.0, "salete": 0.0}],
	["Laiton", "fer", {"taille": 0.7, "couleur": 1.0, "metal": 0.85, "rugosite": 0.62, "mousse": 0.0, "salete": 0.2}],
	["Bronze", "fer", {"taille": 1.1, "couleur": 1.0, "metal": 0.8, "rugosite": 0.65, "mousse": 0.0, "salete": 0.0}],
	["Acier", "fer", {"taille": 0.9, "couleur": 1.0, "metal": 0.9, "rugosite": 0.42, "mousse": 0.0, "salete": 0.0}],
	["Rouille", "fer", {"taille": 0.9, "couleur": 1.0, "metal": 0.35, "mousse": 0.0}],
	["Fer", "fer", {"taille": 1.0, "couleur": 1.0, "metal": 0.6, "rugosite": 0.85, "mousse": 0.0}],
]
## La couleur moyenne de chaque photo (sRGB, 0-255), mesurée sur l'image : on
## divise la couleur de Blender par elle pour retrouver ses teintes.
const MOYENNES: Dictionary = {
	"pierre": Color8(169, 142, 106), "pierre_maison": Color8(177, 154, 136), "enduit": Color8(162, 145, 133),
	"bois": Color8(103, 100, 87), "bois_clair": Color8(165, 128, 87), "pave": Color8(112, 96, 83), "terre": Color8(182, 140, 98),
	"fer": Color8(186, 184, 185), "tissu": Color8(193, 187, 176), "herbe": Color8(113, 143, 71),
}
## Celles-ci sont faites par le calcul (`fabriquer_textures.py`), en .png.
const EN_PNG: Array[String] = ["fer", "tissu", "herbe"]
## Les matières sans photo : [couleur, rugosité].
const UNIES: Dictionary = {
	"Pomme": [Color(0.62, 0.2, 0.13), 0.45], "Legume": [Color(0.4, 0.48, 0.23), 0.6], "Courge": [Color(0.75, 0.45, 0.18), 0.5],
	"Pain": [Color(0.67, 0.46, 0.28), 0.85], "Noir": [Color(0.012, 0.012, 0.014), 0.95],
}

## Au-delà de ces distances (en mètres), les petites pièces et l'herbe s'effacent.
const DISTANCE_DETAILS: float = 48.0
const DISTANCE_HERBES: float = 42.0
const FONDU_DE_DISTANCE: float = 8.0
## Les fenêtres : le jour, une lueur au fond des pièces ; pendant la tempête, on allume.
const FENETRES_LE_JOUR: Dictionary = {"FenetreA": 0.09, "FenetreB": 0.0, "VerreA": 0.03, "VerreB": 0.0}

# Les matières déjà faites, par nom : chaque matière n'est fabriquée qu'une fois.
static var _faites: Dictionary = {}


## Habille tout le décor posé sous `decor`.
static func habiller(decor: Node) -> void:
	eclairer_les_fenetres(0.0)
	for noeud: Node in decor.find_children("*", "MeshInstance3D", true, false):
		var piece: MeshInstance3D = noeud as MeshInstance3D
		var nom: String = piece.name
		if nom.begins_with("Eau"):
			continue                       # Voir `FontaineVivante` et `MoulinVivant`.
		_ranger(piece, nom)
		for i: int in piece.mesh.get_surface_count():
			var ancienne: Material = piece.mesh.surface_get_material(i)
			if ancienne != null:
				piece.set_surface_override_material(i, matiere(ancienne, false))


## Habille le modèle d'un petit objet qu'on peut pousser : ses images suivent
## l'objet, au lieu de rester collées au monde. Le maillage reste habillé pour
## toute la partie : quand on revient en ville, ses matières sont déjà les nôtres
## (elles n'ont pas de nom), on n'y touche plus. Sinon les objets seraient blancs.
static func habiller_un_objet(maillage: Mesh) -> void:
	for i: int in maillage.get_surface_count():
		var ancienne: Material = maillage.surface_get_material(i)
		if ancienne != null and ancienne.resource_name != "":
			maillage.surface_set_material(i, matiere(ancienne, true))


## La matière du jeu qui remplace une matière de Blender (`mobile` : pour un
## objet qui bouge).
static func matiere(ancienne: Material, mobile: bool) -> Material:
	var nom: String = ancienne.resource_name
	var cle: String = nom + ("_mobile" if mobile else "")
	if not _faites.has(cle):
		_faites[cle] = _fabriquer(nom, ancienne as BaseMaterial3D, mobile)
	return _faites[cle]


## Allume les fenêtres et les lanternes : 0 = comme en plein jour, 1 = tout brille.
static func eclairer_les_fenetres(force: float) -> void:
	for nom: String in FENETRES_LE_JOUR:
		_vitre(nom).set_shader_parameter(&"allumee", lerpf(FENETRES_LE_JOUR[nom], 1.0, force))


## Une matière d'eau : vaguelettes qui glissent, reflets du ciel, transparence.
## `chutes` : là où de l'eau tombe dedans (x, z du monde, rayon d'un anneau
## ou 0 pour un point, force) ; des ronds partent de là.
static func eau(chutes: Array[Vector4] = [], echelle: float = 0.9) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER_EAU
	m.set_shader_parameter(&"carte_vagues", CARTE_VAGUES)
	m.set_shader_parameter(&"echelle", echelle)
	var liste: PackedVector4Array = PackedVector4Array()
	liste.resize(8)
	for i: int in mini(chutes.size(), 8):
		liste[i] = chutes[i]
	m.set_shader_parameter(&"chutes", liste)
	m.set_shader_parameter(&"nombre_de_chutes", mini(chutes.size(), 8))
	return m


# Ombres et distance d'affichage selon le genre de morceau.
static func _ranger(piece: MeshInstance3D, nom: String) -> void:
	for debut: String in ["Details", "Paves", "Sol", "Herbes", "Feuillage", "Lointain"]:
		if nom.begins_with(debut):
			piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var distance: float = DISTANCE_DETAILS if nom.begins_with("Details") else (DISTANCE_HERBES if nom.begins_with("Herbes") else 0.0)
	if distance > 0.0:
		piece.visibility_range_end = distance
		piece.visibility_range_end_margin = FONDU_DE_DISTANCE
		piece.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


static func _fabriquer(nom: String, ancienne: BaseMaterial3D, mobile: bool) -> Material:
	if nom.begins_with("Tissu"):
		return _tissu(ancienne.albedo_color)
	if FENETRES_LE_JOUR.has(nom):
		return _vitre(nom)
	if UNIES.has(nom):
		return _unie(UNIES[nom][0], UNIES[nom][1])
	match nom:
		"Eau":
			return eau([], 0.6)
		"Sol":
			return _de(SHADER_SOL, {"terre": _image("terre", "albedo"), "terre_relief": _image("terre", "normal"),
					"herbe": _image("herbe", "albedo"), "herbe_relief": _image("herbe", "normal")})
		"Paysage":
			return _de(SHADER_PAYSAGE, {"herbe": _image("herbe", "albedo"), "roche": _image("pierre", "albedo")})
		"Feuillage":
			return _de(SHADER_FEUILLAGE, {"image_feuilles": load(DOSSIER + "feuilles.png"),
					"teinte_claire": Color(0.98, 0.98, 0.84), "teinte_sombre": Color(0.62, 0.7, 0.62)})
		"Herbes":
			return _de(SHADER_FEUILLAGE, {"image_feuilles": load(DOSSIER + "herbes.png"), "seuil": 0.3,
					"teinte_claire": Color(1.05, 1.04, 0.95), "teinte_sombre": Color(0.8, 0.84, 0.74)})
		"Feu":
			var braise: StandardMaterial3D = _unie(Color(1.0, 0.4, 0.1), 1.0)
			braise.emission_enabled = true
			braise.emission = Color(1.0, 0.36, 0.08)
			braise.emission_energy_multiplier = 3.0
			return braise
	for fiche: Array in FICHES:
		if nom.begins_with(fiche[0]):
			return _texturee(ancienne.albedo_color, fiche[1], fiche[2], mobile)
	return ancienne


static func _texturee(voulue_srgb: Color, photo: String, fiche: Dictionary, mobile: bool) -> ShaderMaterial:
	var reglages: Dictionary = fiche.duplicate()
	reglages.erase("couleur")
	reglages["image"] = _image(photo, "albedo")
	reglages["image_relief"] = _image(photo, "normal")
	reglages["image_rugosite"] = _image(photo, "rugosite")
	if mobile:
		reglages.merge({"suit_les_uv": true, "salete": 0.0, "coulures": 0.0, "mousse": 0.0, "variation": 0.0, "taches": 0.0}, true)
	# La teinte : la couleur de Blender divisée par la moyenne de la photo.
	# `couleur` = 0 garde la couleur de la photo (seule la clarté suit Blender).
	var voulue: Color = voulue_srgb.srgb_to_linear()
	var moyenne: Color = (MOYENNES[photo] as Color).srgb_to_linear()
	var rapport := Vector3(voulue.r / moyenne.r, voulue.g / moyenne.g, voulue.b / moyenne.b)
	var clarte: float = voulue.get_luminance() / moyenne.get_luminance()
	reglages["teinte"] = (Vector3.ONE * clarte).lerp(rapport, fiche.get("couleur", 0.5))
	reglages["clarte_moyenne"] = moyenne.r * 0.3 + moyenne.g * 0.5 + moyenne.b * 0.2
	return _de(SHADER_MATIERE, reglages)


static func _tissu(couleur: Color) -> ShaderMaterial:
	return _de(SHADER_TISSU, {"couleur": couleur, "texture_tissu": _image("tissu", "albedo"), "normale_tissu": _image("tissu", "normal")})


static func _vitre(nom: String) -> ShaderMaterial:
	if not _faites.has(nom):
		var est_lanterne: bool = nom.begins_with("Verre")
		_faites[nom] = _de(SHADER_VITRE, {"force": 5.0 if est_lanterne else 1.7, "lueur": Color(1.0, 0.6, 0.26) if est_lanterne
				else Color(1.0, 0.5, 0.18)})
	return _faites[nom]


static func _unie(couleur: Color, rugosite: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = couleur
	m.roughness = rugosite
	return m


static func _de(shader: Shader, reglages: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter(&"bruit", CARTE_BRUIT)
	for cle: String in reglages:
		m.set_shader_parameter(StringName(cle), reglages[cle])
	return m


static func _image(photo: String, carte: String) -> Texture2D:
	return load(DOSSIER + photo + "_" + carte + (".png" if photo in EN_PNG else ".jpg")) as Texture2D

extends RefCounted
class_name MatieresVille
## MatieresVille : habille le décor de la ville avec de vraies matières.
##
## Le décor sort de Blender avec des couleurs unies (une par matière :
## « PierreChaude », « Enduit », « Tuile »...). Au lancement, `habiller()`
## remplace chaque couleur par une matière texturée.
##
## Les murs, les toits et les sols prennent de vraies textures photographiées
## (Poly Haven, CC0 : voir `assets/textures/ville/LICENCE.txt`), posées par
## le shader `matiere_ville.gdshader` : sans UV (projection « triplanaire »,
## et une projection qui suit la pente pour les toits), avec la saleté au pied
## des murs, la mousse dans les joints, une teinte qui change d'une maison à
## l'autre et l'herbe qui perce la terre battue. Le tableau `PHOTOS` dit
## quelle texture va sur quelle matière de Blender.
##
## L'herbe, le feuillage, les tissus et le fer gardent les textures faites par
## le calcul (`fabriquer_textures.py`, tableau `TEXTURES`), avec une matière
## standard de Godot projetée elle aussi en triplanaire.
##
## Il range aussi les morceaux du décor (voir `ville_accueil.py`, `finir`) :
## les petites pièces et les pavés ne font pas d'ombre, les petites pièces et
## la forêt au loin disparaissent en fondu quand on s'éloigne.
## Et il pose les shaders de l'eau (`eau.gdshader`) et des tissus
## (`tissu_au_vent.gdshader`).

const DOSSIER: String = "res://assets/textures/ville/"
const SHADER_MATIERE: Shader = preload("res://scenes/zones/ville_accueil/matiere_ville.gdshader")

## Les matières photographiées : [début du nom dans Blender, texture, réglages].
## Le premier qui correspond gagne. Réglages (tous facultatifs) :
##   taille : mètres couverts par une image ;  relief, rugosite : multiplicateurs ;
##   couleur : 0 = la couleur de la photo, 1 = la couleur de Blender ;
##   toit : l'image suit la pente ;  taches, variation, salete, coulures, mousse, herbe :
##   la force des détails (voir le shader).
const PHOTOS: Array = [
	["Pave", "pave", {"taille": 0.9, "couleur": 0.55, "relief": 1.3, "taches": 0.25, "mousse": 0.2}],
	["DalleGravee", "pierre", {"taille": 2.5, "couleur": 0.5, "taches": 0.15, "mousse": 0.25}],
	["Gravure", "pierre", {"taille": 2.5, "couleur": 0.8}],
	["PierreMaison", "pierre_maison", {"taille": 3.0, "couleur": 0.45, "relief": 1.2, "taches": 0.18,
			"variation": 0.8, "salete": 0.75, "hauteur_salete": 1.1, "mousse": 0.55, "coulures": 0.5}],
	["Pierre", "pierre", {"taille": 2.2, "couleur": 0.35, "relief": 1.7, "taches": 0.3, "variation": 0.5,
			"salete": 0.9, "hauteur_salete": 1.2, "mousse": 0.45, "coulures": 1.0}],
	["Enduit", "enduit", {"taille": 2.0, "couleur": 0.75, "relief": 0.9, "taches": 0.16, "variation": 1.0,
			"salete": 0.35, "hauteur_salete": 0.6, "coulures": 0.5}],
	["Volet", "bois_clair", {"taille": 1.4, "couleur": 0.95, "relief": 1.1, "taches": 0.1}],
	["BoisClair", "bois_clair", {"taille": 1.6, "couleur": 0.25, "relief": 1.1, "taches": 0.1}],
	["Bardeau", "bois", {"taille": 0.9, "couleur": 0.6, "taches": 0.15, "mousse": 0.4}],
	["Bois", "bois", {"taille": 1.0, "couleur": 0.7, "relief": 1.2, "taches": 0.12, "salete": 0.4,
			"hauteur_salete": 0.5}],
	["Ecorce", "bois", {"taille": 0.8, "couleur": 0.7}],
	["Tuile", "tuile", {"taille": 1.8, "couleur": 0.35, "relief": 1.2, "toit": true, "taches": 0.22,
			"variation": 0.6, "mousse": 0.35}],
	["TerreCuite", "tuile", {"taille": 1.2, "couleur": 0.5}],
	["Ardoise", "ardoise", {"taille": 2.2, "couleur": 0.85, "relief": 1.2, "toit": true, "taches": 0.18,
			"variation": 0.4, "mousse": 0.25}],
	["TerreBattue", "terre", {"taille": 3.5, "couleur": 0.6, "relief": 1.0, "taches": 0.3, "herbe": 1.0,
			"nettete": 12.0}],
]
## La couleur moyenne de chaque photo (sRGB, 0-255), mesurée sur l'image :
## on divise la couleur de Blender par elle pour retrouver ses teintes.
const MOYENNES_PHOTOS: Dictionary = {
	"pierre": Color8(169, 142, 106), "pierre_maison": Color8(177, 154, 136), "enduit": Color8(162, 145, 133),
	"bois": Color8(103, 100, 87), "bois_clair": Color8(165, 128, 87), "tuile": Color8(145, 79, 44),
	"ardoise": Color8(149, 133, 113), "pave": Color8(112, 96, 83), "terre": Color8(182, 140, 98),
}
## Les photos qui ont une carte de hauteur (pour la mousse dans les joints).
const AVEC_HAUTEUR: Array[String] = ["pierre", "pierre_maison", "tuile", "ardoise"]

## Les matières faites par le calcul : [début du nom, texture, taille en mètres].
const TEXTURES: Array = [
	["Feuillage", "herbe", 1.4],
	["Herbe", "herbe", 3.0],
	["Toile", "tissu", 0.5],
	["Tissu", "tissu", 0.5],
	["Corde", "tissu", 0.25],
	["Fer", "fer", 1.0],
]
## La valeur moyenne (linéaire) de chaque albédo : on divise la couleur de
## Blender par elle, pour que la ville garde ses teintes une fois texturée.
const MOYENNE_ALBEDO: float = 0.5
const MOYENNE_ALBEDO_HERBE: float = 0.2
## Plus c'est grand, plus la projection triplanaire est tranchée entre deux faces.
const NETTETE_TRIPLANAIRE: float = 6.0
## Les petites pièces et la forêt lointaine s'effacent au-delà de ces distances.
const DISTANCE_DETAILS: float = 48.0
const DISTANCE_LOINTAIN: float = 260.0
const FONDU_DE_DISTANCE: float = 8.0

const SHADER_EAU: Shader = preload("res://scenes/zones/ville_accueil/eau.gdshader")
const SHADER_TISSU: Shader = preload("res://scenes/zones/ville_accueil/tissu_au_vent.gdshader")
const CARTE_BRUIT: Texture2D = preload("res://assets/textures/ville/bruit.png")
const CARTE_VAGUES: Texture2D = preload("res://assets/textures/ville/eau_normal.png")

# Les matières déjà faites, par nom : chaque matière n'est fabriquée qu'une fois.
static var _faites: Dictionary = {}


## Habille tout le décor posé sous `decor`.
static func habiller(decor: Node) -> void:
	for noeud: Node in decor.find_children("*", "MeshInstance3D", true, false):
		var piece: MeshInstance3D = noeud as MeshInstance3D
		var nom: String = piece.name
		if nom.begins_with("Eau"):
			continue                       # L'eau de la fontaine : voir `FontaineVivante`.
		if nom == "Tissus":
			_habiller_les_tissus(piece)
			continue
		_ranger(piece, nom)
		for i: int in piece.mesh.get_surface_count():
			var ancienne: Material = piece.mesh.surface_get_material(i)
			if ancienne != null:
				piece.set_surface_override_material(i, _matiere(ancienne))


## Une matière d'eau : vaguelettes qui glissent, reflets du ciel, transparence.
## `chutes` : là où de l'eau tombe dedans (x, z du monde, rayon d'un anneau
## ou 0 pour un point, force) ; des ronds partent de là.
static func eau(chutes: Array[Vector4] = [], echelle: float = 0.9) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER_EAU
	matiere.set_shader_parameter(&"carte_vagues", CARTE_VAGUES)
	matiere.set_shader_parameter(&"echelle", echelle)
	var liste: PackedVector4Array = PackedVector4Array()
	liste.resize(8)
	for i: int in mini(chutes.size(), 8):
		liste[i] = chutes[i]
	matiere.set_shader_parameter(&"chutes", liste)
	matiere.set_shader_parameter(&"nombre_de_chutes", mini(chutes.size(), 8))
	return matiere


# Ombres et distance d'affichage selon le genre de morceau.
static func _ranger(piece: MeshInstance3D, nom: String) -> void:
	if nom.begins_with("Details"):
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.visibility_range_end = DISTANCE_DETAILS
		piece.visibility_range_end_margin = FONDU_DE_DISTANCE
		piece.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	elif nom == "Paves":
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	elif nom.begins_with("Lointain"):
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		piece.visibility_range_end = DISTANCE_LOINTAIN
	elif nom == "Sol":
		piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# La matière texturée qui remplace une couleur unie de Blender.
static func _matiere(ancienne: Material) -> Material:
	var nom: String = ancienne.resource_name
	if _faites.has(nom):
		return _faites[nom]
	var resultat: Material = ancienne
	if nom == "Eau":
		resultat = eau([], 0.6)
	elif ancienne is StandardMaterial3D:
		for regle: Array in PHOTOS:
			if nom.begins_with(regle[0]):
				resultat = _photographier(ancienne as StandardMaterial3D, regle[1], regle[2])
				_faites[nom] = resultat
				return resultat
		for regle: Array in TEXTURES:
			if nom.begins_with(regle[0]):
				resultat = _texturer(ancienne as StandardMaterial3D, regle[1], regle[2])
				break
	_faites[nom] = resultat
	return resultat


# Une matière photographiée (shader `matiere_ville.gdshader`).
static func _photographier(ancienne: StandardMaterial3D, texture: String, reglages: Dictionary) -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.resource_name = ancienne.resource_name
	matiere.shader = SHADER_MATIERE
	matiere.set_shader_parameter(&"carte_couleur", load(DOSSIER + texture + "_albedo.jpg"))
	matiere.set_shader_parameter(&"carte_relief", load(DOSSIER + texture + "_normal.jpg"))
	matiere.set_shader_parameter(&"carte_rugosite", load(DOSSIER + texture + "_rugosite.jpg"))
	if texture in AVEC_HAUTEUR:
		matiere.set_shader_parameter(&"carte_hauteur", load(DOSSIER + texture + "_hauteur.jpg"))
		matiere.set_shader_parameter(&"a_hauteur", true)
	matiere.set_shader_parameter(&"carte_bruit", CARTE_BRUIT)
	if reglages.get("herbe", 0.0) > 0.0:
		matiere.set_shader_parameter(&"carte_herbe", load(DOSSIER + "herbe_albedo.png"))
	# La teinte : la couleur de Blender divisée par la moyenne de la photo.
	# `couleur` = 0 garde la couleur de la photo (seule la clarté suit Blender).
	var voulue: Color = ancienne.albedo_color.srgb_to_linear()
	var moyenne: Color = (MOYENNES_PHOTOS[texture] as Color).srgb_to_linear()
	var rapport := Vector3(voulue.r / moyenne.r, voulue.g / moyenne.g, voulue.b / moyenne.b)
	var clarte: float = _luminance(voulue) / _luminance(moyenne)
	var teinte: Vector3 = Vector3.ONE * clarte
	teinte = teinte.lerp(rapport, reglages.get("couleur", 0.5))
	matiere.set_shader_parameter(&"teinte", teinte)
	var brute: Color = moyenne
	matiere.set_shader_parameter(&"clarte_moyenne", brute.r * 0.3 + brute.g * 0.5 + brute.b * 0.2)
	matiere.set_shader_parameter(&"metal", ancienne.metallic)
	for cle: String in ["taille", "relief", "rugosite", "nettete", "taches", "variation", "salete",
			"hauteur_salete", "coulures", "mousse", "herbe"]:
		if reglages.has(cle):
			matiere.set_shader_parameter(StringName(cle), reglages[cle])
	matiere.set_shader_parameter(&"en_toit", reglages.get("toit", false))
	return matiere


static func _luminance(couleur: Color) -> float:
	return couleur.r * 0.2126 + couleur.g * 0.7152 + couleur.b * 0.0722


static func _texturer(ancienne: StandardMaterial3D, texture: String, taille: float) -> StandardMaterial3D:
	var matiere: StandardMaterial3D = ancienne.duplicate() as StandardMaterial3D
	var lineaire: Color = ancienne.albedo_color.srgb_to_linear()
	var moyenne: float = MOYENNE_ALBEDO_HERBE if texture == "herbe" else MOYENNE_ALBEDO
	var est_un_feuillage: bool = ancienne.resource_name.begins_with("Feuillage")
	var couleur: Color = Color(minf(lineaire.r / moyenne, 1.0), minf(lineaire.g / moyenne, 1.0),
			minf(lineaire.b / moyenne, 1.0))
	if texture == "herbe" and not est_un_feuillage:
		# L'herbe garde surtout le vert de son image, à peine teinté.
		couleur = couleur.lerp(Color(0.85, 0.9, 0.8), 0.5)
	elif est_un_feuillage:
		# Le feuillage prend le relief de l'herbe, mais garde sa propre teinte.
		couleur = Color(minf(lineaire.r * 2.2, 1.0), minf(lineaire.g * 2.2, 1.0), minf(lineaire.b * 2.2, 1.0))
	matiere.albedo_color = couleur.linear_to_srgb()
	matiere.albedo_texture = load(DOSSIER + texture + "_albedo.png")
	matiere.normal_enabled = true
	matiere.normal_texture = load(DOSSIER + texture + "_normal.png")
	matiere.roughness_texture = load(DOSSIER + texture + "_rugosite.png")
	matiere.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	matiere.roughness = 1.0
	matiere.uv1_triplanar = true
	matiere.uv1_world_triplanar = true
	matiere.uv1_triplanar_sharpness = NETTETE_TRIPLANAIRE
	matiere.uv1_scale = Vector3.ONE / taille
	matiere.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return matiere


# Chaque couleur de tissu reçoit le shader du vent, avec sa couleur.
static func _habiller_les_tissus(piece: MeshInstance3D) -> void:
	for i: int in piece.mesh.get_surface_count():
		var ancienne: StandardMaterial3D = piece.mesh.surface_get_material(i) as StandardMaterial3D
		var matiere := ShaderMaterial.new()
		matiere.shader = SHADER_TISSU
		if ancienne != null:
			matiere.set_shader_parameter(&"couleur", ancienne.albedo_color)
		matiere.set_shader_parameter(&"texture_tissu", load(DOSSIER + "tissu_albedo.png"))
		matiere.set_shader_parameter(&"normale_tissu", load(DOSSIER + "tissu_normal.png"))
		piece.set_surface_override_material(i, matiere)

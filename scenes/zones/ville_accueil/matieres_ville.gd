extends RefCounted
class_name MatieresVille
## MatieresVille : habille le décor de la ville avec de vraies matières.
##
## Le décor sort de Blender avec des couleurs unies (une par matière :
## « PierreChaude », « Enduit », « Tuile »...). Au lancement, `habiller()`
## remplace chaque couleur par une matière texturée : la même couleur,
## multipliée par une image de pierre, d'enduit, de bois... (albédo, relief
## et rugosité, dans `assets/textures/ville/`, fabriquées par
## `fabriquer_textures.py`).
##
## Les pièces n'ont pas de coordonnées de texture : l'image est projetée
## depuis les trois axes du monde (« triplanaire ») et Godot mélange les trois
## projections selon l'orientation de chaque face.
##
## Il range aussi les morceaux du décor (voir `ville_accueil.py`, `finir`) :
## les petites pièces et les pavés ne font pas d'ombre, les petites pièces et
## la forêt au loin disparaissent en fondu quand on s'éloigne.
## Et il pose les shaders de l'eau (`eau.gdshader`) et des tissus
## (`tissu_au_vent.gdshader`).

const DOSSIER: String = "res://assets/textures/ville/"
## Quelle texture pour quelle matière de Blender : [début du nom, texture,
## taille en mètres couverte par une image]. Le premier qui correspond gagne.
const TEXTURES: Array = [
	["Pave", "pave", 1.0],
	["Dalle", "pierre", 2.0],
	["Gravure", "pierre", 2.0],
	["Pierre", "pierre", 2.0],
	["EnduitOcre", "enduit", 3.0],
	["Enduit", "enduit", 3.0],
	["Volet", "bois_planche", 2.0],
	["Bardeau", "bois", 1.5],
	["Bois", "bois", 1.5],
	["Ecorce", "bois", 1.0],
	["Feuillage", "herbe", 1.4],
	["TuileSombre", "tuile", 1.0],
	["Tuile", "tuile", 1.0],
	["TerreCuite", "tuile", 1.0],
	["Ardoise", "ardoise", 1.0],
	["TerreBattue", "terre", 4.0],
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
		for regle: Array in TEXTURES:
			if nom.begins_with(regle[0]):
				resultat = _texturer(ancienne as StandardMaterial3D, regle[1], regle[2])
				break
	_faites[nom] = resultat
	return resultat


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

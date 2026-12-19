extends RefCounted
class_name StyleToon
## StyleToon : donne le style « dessin animé » aux modèles 3D.
##
## Les modèles fabriqués dans Blender (.glb) arrivent avec des matières
## réalistes. `StyleToon.appliquer(noeud)` passe sur tous les maillages rangés
## sous `noeud` et remplace chaque matière par le shader `toon.gdshader`, en
## recopiant sa couleur, sa lueur et sa brillance.
##
## Qui l'appelle :
##   - `Partie`, à chaque nouvelle zone (le décor) ;
##   - le héros et les créatures, quand ils arrivent dans le jeu.
##
## Ce qu'on ne touche PAS : les matières transparentes ou sans ombre (traînées,
## barrières, portails), et celles qu'une scène a posées elle-même sur un
## maillage (« surface override »), parce qu'un script s'en sert souvent.
##
## Pour changer le style de tout le jeu : les réglages en haut de
## `toon.gdshader`. Les contours noirs, eux, sont dans `scenes/effets/contours/`.

const SHADER: Shader = preload("res://scenes/effets/style_toon/toon.gdshader")
## En dessous de cette rugosité, une matière a un reflet.
const RUGOSITE_MATE: float = 0.7

# La matière toon déjà fabriquée pour chaque matière d'origine. Cent dalles
# qui ont la même matière partagent ainsi une seule matière toon.
static var _deja_faites: Dictionary = {}


## Passe tous les maillages rangés sous `racine` (elle comprise) en style toon.
static func appliquer(racine: Node) -> void:
	if racine is MeshInstance3D:
		_convertir_maillage(racine as MeshInstance3D)
	for enfant: Node in racine.find_children("*", "MeshInstance3D", true, false):
		_convertir_maillage(enfant as MeshInstance3D)


static func _convertir_maillage(maillage: MeshInstance3D) -> void:
	if maillage.mesh == null or maillage.material_override != null:
		return
	for surface: int in maillage.mesh.get_surface_count():
		if maillage.get_surface_override_material(surface) != null:
			continue  # Une scène a choisi cette matière exprès : on la laisse.
		var origine: BaseMaterial3D = maillage.mesh.surface_get_material(surface) as BaseMaterial3D
		if origine == null or not _est_convertible(origine):
			continue
		maillage.set_surface_override_material(surface, _matiere_toon(origine))


static func _est_convertible(matiere: BaseMaterial3D) -> bool:
	return matiere.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED \
			and matiere.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED


static func _matiere_toon(origine: BaseMaterial3D) -> ShaderMaterial:
	if _deja_faites.has(origine):
		return _deja_faites[origine]
	var toon: ShaderMaterial = ShaderMaterial.new()
	toon.shader = SHADER
	toon.set_shader_parameter(&"couleur", origine.albedo_color)
	if origine.albedo_texture != null:
		toon.set_shader_parameter(&"texture_couleur", origine.albedo_texture)
	if origine.emission_enabled:
		toon.set_shader_parameter(&"lueur", origine.emission)
		toon.set_shader_parameter(&"force_lueur", origine.emission_energy_multiplier)
	if origine.roughness < RUGOSITE_MATE:
		toon.set_shader_parameter(&"brillance", 1.0 - origine.roughness)
	_deja_faites[origine] = toon
	return toon

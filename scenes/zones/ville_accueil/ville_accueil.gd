extends Node3D
class_name VilleAccueil
## VilleAccueil : le bourg fortifié où l'on arrive au lancement du jeu.
##
## En plein jour, chaud et rassurant : des remparts, des maisons à
## colombages, une fontaine, l'armurier (à l'ouest), l'écurie (à l'est) et,
## au milieu, la place des portails avec son arche vide. Le décor vient
## d'un seul fichier fabriqué par Blender
## (`assets/modeles/scripts_blender/ville_accueil.py`), murs invisibles compris.
##
## Ce script s'occupe du temps qu'il fait. Quand la séquence du portail
## commence (`SequencePortail`, voir `sequence_portail.gd`), elle annonce
## `tempete_levee` : le ciel et le soleil se refroidissent et s'assombrissent,
## la brume monte, les couleurs se ternissent.
##
## La vie de la ville (habitants, animaux, eau, fumée, vent, bruits) est
## sous le nœud `VieDeLaVille` (voir `vie_de_la_ville.gd`) : quand la
## tempête se lève, elle s'arrête et tout le monde regarde la place.

## Le ciel et la lumière pendant la tempête (le beau temps est réglé dans la scène).
const CIEL_HAUT_TEMPETE: Color = Color(0.13, 0.16, 0.24)
const CIEL_HORIZON_TEMPETE: Color = Color(0.32, 0.36, 0.44)
const SOL_HORIZON_TEMPETE: Color = Color(0.22, 0.24, 0.28)
const COULEUR_SOLEIL_TEMPETE: Color = Color(0.66, 0.76, 1.0)
const FORCE_SOLEIL_TEMPETE: float = 0.45
const LUMIERE_AMBIANTE_TEMPETE: float = 0.3
const COULEUR_BRUME_TEMPETE: Color = Color(0.3, 0.36, 0.46)
const DENSITE_BRUME_TEMPETE: float = 0.014
const SATURATION_TEMPETE: float = 0.65
## La brume légère du beau temps (brouillard volumétrique) devient épaisse et froide.
const BRUME_VOLUMIQUE_TEMPETE: Color = Color(0.42, 0.47, 0.58)
const DENSITE_BRUME_VOLUMIQUE_TEMPETE: float = 0.02
## Les ombres du soleil, plus douces en ville (le bord des ombres n'a plus de
## grain). Réglage de tout le moteur : on remet celui du projet en partant.
const QUALITE_DES_OMBRES: RenderingServer.ShadowQuality = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
## La finesse du brouillard volumétrique (cases en largeur, en profondeur) :
## un brouillard léger n'a pas besoin de plus. Réglage de tout le moteur, lui aussi.
const CASES_DU_BROUILLARD: int = 48
## Ce que les habitants regardent quand la tempête se lève : le haut de l'arche.
const POINT_DE_LA_TEMPETE: Vector3 = Vector3(0.0, 4.0, 0.0)

@onready var _soleil: DirectionalLight3D = $Soleil
@onready var _environnement: Environment = ($Environnement as WorldEnvironment).environment
@onready var _sequence: SequencePortail = $SequencePortail
@onready var _vie: VieDeLaVille = $VieDeLaVille


func _enter_tree() -> void:
	RenderingServer.directional_soft_shadow_filter_set_quality(QUALITE_DES_OMBRES)
	RenderingServer.environment_set_volumetric_fog_volume_size(CASES_DU_BROUILLARD, CASES_DU_BROUILLARD)


func _exit_tree() -> void:
	RenderingServer.directional_soft_shadow_filter_set_quality(ProjectSettings.get_setting(
			"rendering/lights_and_shadows/directional_shadow/soft_shadow_filter_quality", 2) as int)
	RenderingServer.environment_set_volumetric_fog_volume_size(
			ProjectSettings.get_setting("rendering/environment/volumetric_fog/volume_size", 64) as int,
			ProjectSettings.get_setting("rendering/environment/volumetric_fog/volume_depth", 64) as int)


func _ready() -> void:
	_sequence.tempete_levee.connect(_on_sequence_portail_tempete_levee)


# Le beau temps tourne à l'orage en `duree` secondes.
func _on_sequence_portail_tempete_levee(duree: float) -> void:
	_vie.calmer_tout(POINT_DE_LA_TEMPETE)
	var ciel: ProceduralSkyMaterial = _environnement.sky.sky_material as ProceduralSkyMaterial
	var orage: Tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	orage.tween_property(ciel, "sky_top_color", CIEL_HAUT_TEMPETE, duree)
	orage.tween_property(ciel, "sky_horizon_color", CIEL_HORIZON_TEMPETE, duree)
	orage.tween_property(ciel, "ground_horizon_color", SOL_HORIZON_TEMPETE, duree)
	orage.tween_property(_soleil, "light_color", COULEUR_SOLEIL_TEMPETE, duree)
	orage.tween_property(_soleil, "light_energy", FORCE_SOLEIL_TEMPETE, duree)
	orage.tween_property(_environnement, "ambient_light_energy", LUMIERE_AMBIANTE_TEMPETE, duree)
	orage.tween_property(_environnement, "fog_light_color", COULEUR_BRUME_TEMPETE, duree)
	orage.tween_property(_environnement, "fog_density", DENSITE_BRUME_TEMPETE, duree)
	orage.tween_property(_environnement, "adjustment_saturation", SATURATION_TEMPETE, duree)
	orage.tween_property(_environnement, "volumetric_fog_albedo", BRUME_VOLUMIQUE_TEMPETE, duree)
	orage.tween_property(_environnement, "volumetric_fog_density", DENSITE_BRUME_VOLUMIQUE_TEMPETE, duree)

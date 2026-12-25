extends Node3D
class_name PilierNeant
## PilierNeant : le sort au sol du Mage du néant.
##
## Le Mage abat son bâton : une rune violette se dessine sous les pieds du
## héros. Elle se remplit depuis le centre ; quand le remplissage touche le
## bord, un pilier de néant jaillit du sol. La rune dit OÙ (le cercle) et
## QUAND (le remplissage), comme les zones rouges du boss.
##
## Pour l'éviter, il suffit de sortir du cercle (ou d'esquiver au bon moment).
## Une parade l'arrête, mais ne le renvoie pas comme une boule : il vient du sol.
##
## Tout est fabriqué dans le code (pas de scène) : la rune (un carré posé au
## sol, dessiné par `rune_neant.gdshader`), le pilier (deux cylindres), une
## gerbe d'éclats et une lumière.

const SHADER_RUNE: Shader = preload("res://scenes/ennemis/mage_neant/rune_neant.gdshader")

## Le rayon du cercle dessiné au sol.
const RAYON: float = 1.7
## Le rayon de la zone qui touche : un peu plus petit que le cercle, parce que
## le corps du héros a lui-même une épaisseur. Un héros dont les pieds sont
## encore dans le cercle est touché ; un héros qui vient d'en sortir, non.
const RAYON_DE_TOUCHE: float = RAYON - 0.35
## Le temps entre l'apparition de la rune et le jaillissement.
const DUREE_ANNONCE: float = 0.8
## La rune apparaît en douceur pendant ce temps.
const DUREE_APPARITION: float = 0.15
## Le pilier monte en ce temps, puis s'efface en ce temps.
const DUREE_MONTEE: float = 0.08
const DUREE_EFFACEMENT: float = 0.5
const HAUTEUR_PILIER: float = 4.5
## Un peu au-dessus du sol, pour ne pas se mélanger avec lui.
const HAUTEUR_RUNE: float = 0.06
const COULEUR: Color = Color(0.55, 0.2, 1.0)
const COULEUR_COEUR: Color = Color(0.85, 0.7, 1.0)
## Le coup.
const MULTIPLICATEUR_DEGATS: float = 1.2
const RECUL: float = 7.0
const SECOUSSE: float = 0.3
## La lumière du jaillissement.
const ENERGIE_LUMIERE: float = 6.0
const NOMBRE_D_ECLATS: int = 36
## La couche du décor (le sol).
const MASQUE_MONDE: int = 1

var _degats: int = 1
var _lanceur: Node3D = null
var _rune: MeshInstance3D = null
var _matiere_rune: ShaderMaterial = null
var _pilier: Node3D = null
var _lumiere: OmniLight3D = null
var _temps: float = 0.0
var _a_jailli: bool = false


## Pose une rune à `position` (au sol) : le pilier jaillira DUREE_ANNONCE plus tard.
static func lancer(parent: Node, position_au_sol: Vector3, degats: int, lanceur: Node3D) -> PilierNeant:
	var pilier := PilierNeant.new()
	pilier._degats = maxi(1, roundi(degats * MULTIPLICATEUR_DEGATS))
	pilier._lanceur = lanceur
	pilier._fabriquer()
	parent.add_child(pilier)
	pilier.global_position = position_au_sol
	pilier._poser_au_sol()
	Sons.jouer("magie_tir", pilier.global_position)
	return pilier


## La créature qui l'a lancé, ou `null` si elle n'est plus là.
func lanceur() -> Node3D:
	return _lanceur if is_instance_valid(_lanceur) else null


func _physics_process(delta: float) -> void:
	if _a_jailli:
		return
	_temps += delta
	if _temps >= DUREE_ANNONCE:
		_jaillir()


func _process(_delta: float) -> void:
	if _a_jailli:
		return
	_matiere_rune.set_shader_parameter("progression", clampf(_temps / DUREE_ANNONCE, 0.0, 1.0))
	_matiere_rune.set_shader_parameter("opacite", clampf(_temps / DUREE_APPARITION, 0.0, 1.0))
	_lumiere.light_energy = 0.6 * clampf(_temps / DUREE_ANNONCE, 0.0, 1.0)


# Le héros sautait peut-être quand le sort est parti : la rune se pose sur le
# vrai sol, juste en dessous.
func _poser_au_sol() -> void:
	var depart: Vector3 = global_position + Vector3.UP * 0.5
	var rayon := PhysicsRayQueryParameters3D.create(depart, depart + Vector3.DOWN * 6.0, MASQUE_MONDE)
	var sol: Dictionary = get_world_3d().direct_space_state.intersect_ray(rayon)
	if not sol.is_empty():
		global_position = sol["position"]


# Le moment où le pilier sort du sol : le coup, puis la lumière et les éclats.
func _jaillir() -> void:
	_a_jailli = true
	_blesser()
	Sons.jouer("magie_impact", global_position)
	Rythme.secouer(SECOUSSE)
	OndeAuSol.lancer(get_parent(), global_position, COULEUR, RAYON * 1.6, 0.4)
	_lancer_les_eclats()

	_pilier.visible = true
	var montee: Tween = create_tween()
	montee.tween_property(_pilier, "scale", Vector3.ONE, DUREE_MONTEE) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	montee.tween_property(_pilier, "scale", Vector3(0.2, 1.15, 0.2), DUREE_EFFACEMENT) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var lumiere: Tween = create_tween()
	lumiere.tween_property(_lumiere, "light_energy", ENERGIE_LUMIERE, DUREE_MONTEE)
	lumiere.tween_property(_lumiere, "light_energy", 0.0, DUREE_EFFACEMENT)
	var rune: Tween = create_tween()
	rune.tween_method(func(valeur: float) -> void: _matiere_rune.set_shader_parameter("opacite", valeur),
			1.0, 0.0, DUREE_EFFACEMENT)
	rune.tween_callback(queue_free)


# Tout ce qui est dans le cercle (le héros, une ombre alliée) prend le coup.
func _blesser() -> void:
	for touche: Node3D in ZonesTouche.cercle(get_world_3d(), global_position, RAYON_DE_TOUCHE, ZonesTouche.MASQUE_HEROS):
		if not touche.has_method("recevoir_coup"):
			continue
		var coup: Coup = Coup.new()
		coup.degats = _degats
		var vers_dehors: Vector3 = touche.global_position - global_position
		vers_dehors.y = 0.0
		coup.direction = vers_dehors.normalized() if vers_dehors.length() > 0.05 else Vector3.FORWARD
		coup.force_recul = RECUL
		coup.attaquant = self
		coup.nom = &"MageNeant/pilier"
		touche.recevoir_coup(coup)


# --- La fabrication -----------------------------------------------------------

func _fabriquer() -> void:
	# La rune : un carré posé à plat, dessiné par le shader.
	_rune = MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2.ONE * RAYON * 2.0
	_rune.mesh = plan
	_matiere_rune = ShaderMaterial.new()
	_matiere_rune.shader = SHADER_RUNE
	_matiere_rune.set_shader_parameter("couleur", COULEUR)
	_matiere_rune.set_shader_parameter("opacite", 0.0)
	_rune.material_override = _matiere_rune
	_rune.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rune.position.y = HAUTEUR_RUNE
	add_child(_rune)

	# Le pilier : une gaine violette sombre, un coeur clair dedans. Il naît
	# écrasé (hauteur 0) et caché ; `_jaillir` le fait monter.
	_pilier = Node3D.new()
	_pilier.scale = Vector3(1.0, 0.01, 1.0)
	_pilier.visible = false
	add_child(_pilier)
	_pilier.add_child(_cylindre(RAYON * 0.85, Color(COULEUR, 0.4)))
	_pilier.add_child(_cylindre(RAYON * 0.4, Color(COULEUR_COEUR, 0.55)))

	_lumiere = OmniLight3D.new()
	_lumiere.light_color = COULEUR
	_lumiere.omni_range = 6.0
	_lumiere.light_energy = 0.0
	_lumiere.position.y = 1.0
	add_child(_lumiere)


func _cylindre(rayon: float, couleur: Color) -> MeshInstance3D:
	var forme := CylinderMesh.new()
	forme.top_radius = rayon * 0.7
	forme.bottom_radius = rayon
	forme.height = HAUTEUR_PILIER
	forme.radial_segments = 24
	forme.rings = 1
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	matiere.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	matiere.cull_mode = BaseMaterial3D.CULL_DISABLED
	matiere.albedo_color = couleur
	var morceau := MeshInstance3D.new()
	morceau.mesh = forme
	morceau.material_override = matiere
	morceau.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	morceau.position.y = HAUTEUR_PILIER * 0.5
	return morceau


# Des éclats de néant projetés vers le haut, posés dans la zone : ils
# survivent un instant au pilier.
func _lancer_les_eclats() -> void:
	var eclats := CPUParticles3D.new()
	eclats.one_shot = true
	eclats.explosiveness = 0.9
	eclats.amount = NOMBRE_D_ECLATS
	eclats.lifetime = 0.7
	eclats.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	eclats.emission_sphere_radius = RAYON * 0.6
	eclats.direction = Vector3.UP
	eclats.spread = 25.0
	eclats.initial_velocity_min = 5.0
	eclats.initial_velocity_max = 10.0
	eclats.gravity = Vector3(0.0, -9.0, 0.0)
	eclats.scale_amount_min = 0.5
	eclats.scale_amount_max = 1.0
	var forme := PrismMesh.new()
	forme.size = Vector3(0.08, 0.16, 0.08)
	eclats.mesh = forme
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = COULEUR_COEUR
	eclats.material_override = matiere
	get_parent().add_child(eclats)
	eclats.global_position = global_position + Vector3.UP * 0.2
	eclats.emitting = true
	get_tree().create_timer(eclats.lifetime + 0.3).timeout.connect(eclats.queue_free)

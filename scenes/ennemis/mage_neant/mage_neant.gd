extends Creature
class_name MageNeant
## MageNeant : il reste à distance et lance des sorts de néant.
##
## Ses différences avec une créature de base :
##   - `_vitesse_de_poursuite` : il veut rester entre 6 et 9 mètres de sa cible.
##     Trop près, il recule ; trop loin, il avance ; entre les deux, il attend.
##   - il attaque à distance : il prend un jeton DISTANCE (voir
##     `JetonsDAttaque`), donc un seul mage prépare un sort à la fois ;
##   - `_frapper` : au lieu de toucher une zone, il lance un de ses trois sorts.
##
## SES TROIS SORTS. Il en choisit un au début de chaque attaque, et chacun
## se reconnaît dès la préparation :
##   - la BOULE : une boule de néant grossit sur le cristal du bâton, puis
##     file droit sur le héros. On peut l'esquiver, se cacher derrière un
##     pilier, ou la renvoyer avec un contre ;
##   - la RAFALE : trois petites boules tournent autour du cristal, puis
##     partent en éventail. Un pas de côté ne suffit pas : il faut rouler à
##     travers, ou s'éloigner ;
##   - le PILIER : une rune se dessine sous les pieds du mage. Il abat son
##     bâton, la même rune apparaît sous le héros et se remplit ; quand elle
##     est pleine, un pilier de néant en jaillit (`PilierNeant`). Il faut
##     sortir du cercle.
## Dans tous les cas, des éclats de néant sont aspirés vers le cristal
## pendant la préparation.
##
## Comme toutes les créatures légères, un coup pendant sa préparation coupe
## son sort.

const SCENE_BOULE: PackedScene = preload("res://scenes/ennemis/mage_neant/boule_neant.tscn")
const SHADER_RUNE: Shader = preload("res://scenes/ennemis/mage_neant/rune_neant.gdshader")

enum Sort { BOULE, RAFALE, PILIER }

## Il veut rester à cette distance de sa cible (cahier des charges : 6 à 9).
const DISTANCE_MIN: float = 6.0
const DISTANCE_MAX: float = 9.0
## La boule vole à cette hauteur : celle de la poitrine du héros.
const HAUTEUR_TIR: float = 1.1
## Elle part un peu devant lui, pour ne pas naître dans son propre corps.
const AVANCE_TIR: float = 1.0
## L'os de la main qui tient le bâton, et où est le cristal quand le modèle a
## les bras en croix (en mètres, dans le repère du squelette).
const OS_DE_LA_MAIN: String = "DEF-hand.R"
const CRISTAL_BRAS_EN_CROIX: Vector3 = Vector3(-0.92, 1.34, 0.95)
## La taille de la boule qui grossit sur le cristal, à la fin de la préparation.
const TAILLE_DE_LA_CHARGE: float = 0.3
const COULEUR_DE_LA_CHARGE: Color = Color(0.5, 0.2, 1.0)
## Coincé contre un mur, il arrête de reculer pendant ce temps (en secondes).
const DUREE_ACCULE: float = 1.5

## La rafale : trois boules plus petites, en éventail.
const NOMBRE_RAFALE: int = 3
const ANGLE_RAFALE: float = deg_to_rad(13.0)
const TAILLE_RAFALE: float = 0.7
const DEGATS_RAFALE: float = 0.6
## Les trois petites boules tournent autour du cristal à cette distance et
## à cette vitesse (tours par seconde).
const RAYON_DES_PETITES_BOULES: float = 0.32
const TOURS_DES_PETITES_BOULES: float = 1.8
## Le pilier : seulement si le héros n'est pas trop près (il le verrait mal),
## et jamais deux fois de suite.
const DISTANCE_MIN_PILIER: float = 3.0
const TAILLE_RUNE_AUX_PIEDS: float = 1.2
## Les chances de chaque sort (sur 10).
const CHANCES: Dictionary = {Sort.BOULE: 5, Sort.RAFALE: 3, Sort.PILIER: 2}

## Après un sort, il attend ce temps de plus qu'une créature de corps à corps
## avant d'en préparer un autre : ses sorts touchent de loin, ils doivent
## rester rares pour que le héros ait le temps d'aller le chercher.
const PAUSE_EN_PLUS: float = 1.0

## Les éclats aspirés vers le cristal pendant la préparation.
const ECLATS_ASPIRES: int = 18
const RAYON_ASPIRATION: float = 0.7

var _temps_accule: float = 0.0
var _charge: MeshInstance3D = null     # La boule qui grossit sur le cristal.
var _lueur: OmniLight3D = null
var _aspiration: CPUParticles3D = null
var _petites_boules: Node3D = null     # Les trois boules de la rafale, autour du cristal.
var _rune_aux_pieds: MeshInstance3D = null
var _matiere_rune: ShaderMaterial = null
var _sort: Sort = Sort.BOULE
var _dernier_sort: Sort = Sort.BOULE


func _ready() -> void:
	super()
	_accrocher_la_charge()
	_poser_la_rune_aux_pieds()


func _process(delta: float) -> void:
	super(delta)
	if _charge == null:
		return
	# Pendant qu'il prépare son sort, la charge grossit sur le cristal.
	var part: float = 0.0
	if etat == Etat.PREPARATION:
		part = clampf(_temps_etat / maxf(0.05, duree_avertissement), 0.0, 1.0)
	var prepare: bool = part > 0.0
	_aspiration.emitting = prepare
	_lueur.visible = prepare
	_lueur.light_energy = part * 3.0
	# Elle tremble un peu : elle a l'air instable, prête à partir.
	var tremblement: float = 1.0 + sin(_temps_etat * 40.0) * 0.08
	_charge.visible = prepare and _sort != Sort.RAFALE
	_charge.scale = Vector3.ONE * maxf(0.01, part * tremblement)
	_petites_boules.visible = prepare and _sort == Sort.RAFALE
	if _petites_boules.visible:
		_petites_boules.scale = Vector3.ONE * maxf(0.01, part)
		_petites_boules.rotate_y(TAU * TOURS_DES_PETITES_BOULES * delta)
	_rune_aux_pieds.visible = prepare and _sort == Sort.PILIER
	if _rune_aux_pieds.visible:
		_matiere_rune.set_shader_parameter("progression", part)


func _changer_etat(nouvel_etat: Etat) -> void:
	if etat == Etat.ATTAQUE and nouvel_etat == Etat.POURSUITE:
		_pause_attaque += PAUSE_EN_PLUS
	if nouvel_etat == Etat.PREPARATION:
		_sort = _choisir_un_sort()
		_dernier_sort = _sort
	super(nouvel_etat)


## Le mage attaque à distance : il prend un jeton DISTANCE.
func _sorte_d_attaque() -> JetonsDAttaque.Sorte:
	return JetonsDAttaque.Sorte.DISTANCE


func _vitesse_de_poursuite(vers_cible: Vector3, distance: float) -> Vector3:
	_temps_accule -= get_physics_process_delta_time()
	if distance < DISTANCE_MIN:
		# Trop près : il recule. S'il bute contre un mur, il reste sur place et
		# se bat, au lieu de glisser le long du mur.
		if is_on_wall() and _temps_accule <= 0.0 and velocity.length() < vitesse * 0.5:
			_temps_accule = DUREE_ACCULE
		if _temps_accule > 0.0:
			return Vector3.ZERO
		return -vers_cible.normalized() * vitesse
	if distance > DISTANCE_MAX:
		return _direction_vers(cible.global_position) * vitesse
	return Vector3.ZERO


func _frapper() -> void:
	match _sort:
		Sort.BOULE:
			Sons.jouer("magie_tir", global_position)
			_lancer_une_boule(_direction_du_tir(), degats, 1.0)
		Sort.RAFALE:
			Sons.jouer("magie_tir", global_position)
			var milieu: Vector3 = _direction_du_tir()
			var degats_d_une_boule: int = maxi(1, roundi(degats * DEGATS_RAFALE))
			for i: int in NOMBRE_RAFALE:
				var angle: float = ANGLE_RAFALE * (i - (NOMBRE_RAFALE - 1) * 0.5)
				_lancer_une_boule(milieu.rotated(Vector3.UP, angle), degats_d_une_boule, TAILLE_RAFALE)
		Sort.PILIER:
			if is_instance_valid(cible):
				PilierNeant.lancer(get_parent(), cible.global_position, degats, self)


# --- Les sorts -------------------------------------------------------------

func _choisir_un_sort() -> Sort:
	var possibles: Array[Sort] = []
	for sort: Sort in CHANCES:
		if sort == Sort.PILIER and (_dernier_sort == Sort.PILIER or _distance_a_la_cible() < DISTANCE_MIN_PILIER):
			continue
		for _chance: int in CHANCES[sort]:
			possibles.append(sort)
	return possibles.pick_random()


func _distance_a_la_cible() -> float:
	if not is_instance_valid(cible):
		return INF
	return _a_plat(cible.global_position - global_position).length()


# D'où part une boule : du cristal du bâton, à hauteur de poitrine au moins.
func _depart_du_tir() -> Vector3:
	var depart: Vector3 = global_position + Vector3.UP * HAUTEUR_TIR + direction_regard() * AVANCE_TIR
	if _charge != null:
		depart = _charge.global_position
		depart.y = maxf(depart.y, 0.5)
	return depart


# Le cristal est sur le côté du mage : on vise la cible depuis le cristal,
# sinon la boule passerait à côté d'elle.
func _direction_du_tir() -> Vector3:
	var direction: Vector3 = direction_regard()
	if is_instance_valid(cible):
		var vers_la_cible: Vector3 = cible.global_position - _depart_du_tir()
		vers_la_cible.y = 0.0
		if vers_la_cible.length() > 0.5:
			direction = vers_la_cible.normalized()
	return direction


func _lancer_une_boule(direction: Vector3, degats_de_la_boule: int, taille: float) -> void:
	var boule: BouleNeant = SCENE_BOULE.instantiate()
	# La boule est accrochée à la zone, pas au mage : si le mage meurt, elle continue.
	get_parent().add_child(boule, true)
	boule.scale = Vector3.ONE * taille
	boule.global_position = _depart_du_tir()
	boule.viser_la_hauteur(global_position.y + HAUTEUR_TIR)
	boule.lancer(direction, degats_de_la_boule, recul_du_coup, self,
			nom_du_coup(&"rafale" if _sort == Sort.RAFALE else &"boule"))


# --- Ce qui se voit pendant la préparation ----------------------------------

# Accroche au cristal du bâton : la boule (cachée), sa lumière, les éclats
# aspirés et les trois petites boules de la rafale. Ils suivent la main : un
# `BoneAttachment3D` est un noeud qui suit un os.
func _accrocher_la_charge() -> void:
	var squelettes: Array[Node] = _modele.find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty():
		return
	var squelette: Skeleton3D = squelettes[0]
	var os_: int = squelette.find_bone(OS_DE_LA_MAIN)
	if os_ == -1:
		return
	var attache := BoneAttachment3D.new()
	squelette.add_child(attache)
	attache.bone_name = OS_DE_LA_MAIN
	# Le cristal, vu depuis la main : on passe du repère du squelette à celui de l'os.
	var cristal := Node3D.new()
	attache.add_child(cristal)
	cristal.position = squelette.get_bone_global_rest(os_).affine_inverse() * CRISTAL_BRAS_EN_CROIX

	_charge = _boule_lumineuse(TAILLE_DE_LA_CHARGE)
	cristal.add_child(_charge)
	_charge.visible = false

	_lueur = OmniLight3D.new()
	_lueur.light_color = COULEUR_DE_LA_CHARGE
	_lueur.omni_range = 5.0
	_lueur.visible = false
	cristal.add_child(_lueur)

	_petites_boules = Node3D.new()
	_petites_boules.visible = false
	cristal.add_child(_petites_boules)
	for i: int in NOMBRE_RAFALE:
		var petite: MeshInstance3D = _boule_lumineuse(TAILLE_DE_LA_CHARGE * 0.45)
		var angle: float = TAU * i / NOMBRE_RAFALE
		petite.position = Vector3(cos(angle), 0.0, sin(angle)) * RAYON_DES_PETITES_BOULES
		_petites_boules.add_child(petite)

	# Des éclats qui naissent autour du cristal et sont aspirés vers lui.
	_aspiration = CPUParticles3D.new()
	_aspiration.emitting = false
	_aspiration.amount = ECLATS_ASPIRES
	_aspiration.lifetime = 0.3
	_aspiration.local_coords = true
	_aspiration.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	_aspiration.emission_sphere_radius = RAYON_ASPIRATION
	_aspiration.gravity = Vector3.ZERO
	_aspiration.radial_accel_min = -14.0
	_aspiration.radial_accel_max = -10.0
	_aspiration.scale_amount_min = 0.6
	_aspiration.scale_amount_max = 1.0
	var forme := PrismMesh.new()
	forme.size = Vector3(0.04, 0.09, 0.04)
	_aspiration.mesh = forme
	_aspiration.material_override = _matiere_lumineuse(Color(0.8, 0.65, 1.0))
	cristal.add_child(_aspiration)


# Une petite rune sous les pieds du mage : il prépare le pilier.
func _poser_la_rune_aux_pieds() -> void:
	_rune_aux_pieds = MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2.ONE * TAILLE_RUNE_AUX_PIEDS * 2.0
	_rune_aux_pieds.mesh = plan
	_matiere_rune = ShaderMaterial.new()
	_matiere_rune.shader = SHADER_RUNE
	_matiere_rune.set_shader_parameter("couleur", COULEUR_DE_LA_CHARGE)
	_rune_aux_pieds.material_override = _matiere_rune
	_rune_aux_pieds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rune_aux_pieds.position.y = PilierNeant.HAUTEUR_RUNE
	_rune_aux_pieds.visible = false
	add_child(_rune_aux_pieds)


func _boule_lumineuse(rayon_de_la_boule: float) -> MeshInstance3D:
	var boule := MeshInstance3D.new()
	var forme := SphereMesh.new()
	forme.radius = rayon_de_la_boule
	forme.height = rayon_de_la_boule * 2.0
	boule.mesh = forme
	boule.material_override = _matiere_lumineuse(COULEUR_DE_LA_CHARGE)
	boule.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return boule


func _matiere_lumineuse(couleur: Color) -> StandardMaterial3D:
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = couleur
	return matiere

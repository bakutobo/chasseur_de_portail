extends Creature
class_name MageNeant
## MageNeant : il reste à distance et tire une boule de néant.
##
## Deux différences avec une créature de base :
##   - `_vitesse_de_poursuite` : il veut rester entre 6 et 9 mètres de sa cible.
##     Trop près, il recule ; trop loin, il avance ; entre les deux, il attend.
##   - `_frapper` : au lieu de toucher une zone, il lance une `BouleNeant` qui
##     vole tout droit. Le héros peut la renvoyer avec un contre.
##
## Son attaque, en images :
##   1. il lève son bâton : une boule de néant grossit sur le cristal
##      (`_charge`, une petite scène accrochée au bout du bâton) ;
##   2. il abat le bâton vers sa cible : la boule quitte le cristal et file.
##
## Il continue de viser pendant son avertissement (`vise_pendant_preparation`
## est coché dans sa scène) : passer dans son dos ne suffit pas, il faut
## esquiver la boule, se cacher derrière un obstacle, ou la renvoyer.

const SCENE_BOULE: PackedScene = preload("res://scenes/ennemis/mage_neant/boule_neant.tscn")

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
const CRISTAL_BRAS_EN_CROIX: Vector3 = Vector3(-0.83, 1.425, 1.12)
## La taille de la boule qui grossit sur le cristal, à la fin de la préparation.
const TAILLE_DE_LA_CHARGE: float = 0.3
const COULEUR_DE_LA_CHARGE: Color = Color(0.5, 0.2, 1.0)
## Coincé contre un mur, il arrête de reculer pendant ce temps (en secondes).
const DUREE_ACCULE: float = 1.5

var _temps_accule: float = 0.0
var _charge: MeshInstance3D = null     # La boule qui grossit sur le cristal.
var _lueur: OmniLight3D = null


func _ready() -> void:
	super()
	_accrocher_la_charge()


func _process(delta: float) -> void:
	super(delta)
	if _charge == null:
		return
	# Pendant qu'il prépare son coup, la boule grossit sur le cristal.
	var part: float = 0.0
	if etat == Etat.PREPARATION:
		part = clampf(_temps_etat / maxf(0.05, duree_avertissement), 0.0, 1.0)
	_charge.visible = part > 0.0
	_lueur.visible = part > 0.0
	# Elle tremble un peu : elle a l'air instable, prête à partir.
	var tremblement: float = 1.0 + sin(_temps_etat * 40.0) * 0.08
	_charge.scale = Vector3.ONE * maxf(0.01, part * tremblement)
	_lueur.light_energy = part * 3.0


# Accroche une boule (cachée) et une lumière au cristal du bâton. Elles
# suivent la main : un `BoneAttachment3D` est un noeud qui suit un os.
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

	_charge = MeshInstance3D.new()
	var forme := SphereMesh.new()
	forme.radius = TAILLE_DE_LA_CHARGE
	forme.height = TAILLE_DE_LA_CHARGE * 2.0
	_charge.mesh = forme
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = COULEUR_DE_LA_CHARGE
	_charge.material_override = matiere
	_charge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	attache.add_child(_charge)
	# Le cristal, vu depuis la main : on passe du repère du squelette à celui de l'os.
	_charge.position = squelette.get_bone_global_rest(os_).affine_inverse() * CRISTAL_BRAS_EN_CROIX
	_charge.visible = false

	_lueur = OmniLight3D.new()
	_lueur.light_color = COULEUR_DE_LA_CHARGE
	_lueur.omni_range = 5.0
	_lueur.visible = false
	_charge.add_child(_lueur)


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
	Sons.jouer("magie_tir", global_position)
	var boule: BouleNeant = SCENE_BOULE.instantiate()
	# La boule est accrochée à la zone, pas au mage : si le mage meurt, elle continue.
	get_parent().add_child(boule, true)
	# Elle naît sur le cristal du bâton, puis elle vole à hauteur de poitrine.
	var depart: Vector3 = global_position + Vector3.UP * HAUTEUR_TIR + direction_regard() * AVANCE_TIR
	if _charge != null:
		depart = _charge.global_position
		depart.y = maxf(depart.y, 0.5)
	boule.global_position = depart
	boule.viser_la_hauteur(global_position.y + HAUTEUR_TIR)
	# Le cristal est sur le côté du mage : on vise la cible depuis le cristal,
	# sinon la boule passerait à côté d'elle.
	var direction: Vector3 = direction_regard()
	if is_instance_valid(cible):
		var vers_la_cible: Vector3 = cible.global_position - depart
		vers_la_cible.y = 0.0
		if vers_la_cible.length() > 0.5:
			direction = vers_la_cible.normalized()
	boule.lancer(direction, degats, recul_du_coup, self)

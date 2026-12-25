extends Creature
class_name Souche
## Souche : elle attend, plantée dans le sol, parmi de vraies souches.
##
## CACHÉE (`plantee`), on ne voit que le haut de sa tête : une souche coupée, comme
## celles du décor. Elle ne bouge pas, on ne peut pas la viser. Elle sort de terre :
##   - quand le héros passe à moins de `distance_de_reveil` ;
##   - quand on la frappe. Le premier coup compte alors double et la sonne : celui
##     qui a l'œil est récompensé.
## Ce qui la trahit de près : une goutte de sève bat dans son écorce.
##
## DEBOUT, c'est une bête lourde aux longs bras de racines : lente, un grand coup
## de griffes, et il faut deux coups pour couper son attaque.
##
## Ses chiffres sont dans `souche.tscn` (panneau Inspecteur).

## Son premier coup vient vite après sa sortie : c'est une embuscade.
const PAUSE_APRES_LA_SORTIE: float = 0.35
const DUREE_DE_LA_SORTIE: float = 0.95
## La hauteur de son cou, dans le modèle : c'est là que s'arrête la terre.
const HAUTEUR_DU_COU: float = 1.27
const COUP_SURPRISE: int = 2
const SONNEE_PAR_SURPRISE: float = 1.6
const SECOUSSE: float = 0.25

@export var plantee: bool = false
@export var distance_de_reveil: float = 3.8

var _seve: ShaderMaterial = null
var _place_debout: Vector3 = Vector3.ZERO


func _ready() -> void:
	super()
	_seve = MatieresRonciere.habiller_une_bete(_modele)
	_place_debout = _position_du_modele
	if plantee:
		_se_planter()


## Vrai tant qu'elle se fait passer pour une souche.
func est_cachee() -> bool:
	return plantee


func _physics_process(delta: float) -> void:
	if plantee:
		if not is_on_floor():
			velocity.y -= GRAVITE * delta
			move_and_slide()
			return
		var heros: Node3D = get_tree().get_first_node_in_group(&"heros") as Node3D
		if heros != null and heros.get("est_mort") != true and heros.global_position.distance_to(global_position) < distance_de_reveil:
			sortir_de_terre(heros.global_position - global_position)
		return
	super(delta)


func _process(delta: float) -> void:
	super(delta)
	if plantee:
		# Un battement lent, presque éteint.
		_seve.set_shader_parameter(&"vie", 0.12 + 0.1 * maxf(0.0, sin(Time.get_ticks_msec() * 0.0016 + get_instance_id() % 9)))


func recevoir_coup(coup: Coup) -> bool:
	if plantee and not est_mort:
		sortir_de_terre(-coup.direction)
		coup.degats *= COUP_SURPRISE
		coup.etourdissement = maxf(coup.etourdissement, SONNEE_PAR_SURPRISE)
	return super(coup)


## Elle arrache ses racines du sol, face à `direction`.
func sortir_de_terre(direction: Vector3) -> void:
	if not plantee:
		return
	plantee = false
	add_to_group(&"ennemis")
	_retoucher_le_squelette(true)
	_seve.set_shader_parameter(&"vie", 1.0)
	reveiller(direction)
	_pause_attaque = PAUSE_APRES_LA_SORTIE
	Sons.jouer("casse_bois", global_position, 2.0)
	Sons.jouer("souche_eveil", global_position)
	Rythme.secouer(SECOUSSE)
	EclatsDeTerre.lancer(get_parent(), global_position, 1.0)
	var sortie: Tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	sortie.tween_property(self, "_position_du_modele", _place_debout, DUREE_DE_LA_SORTIE * 0.6)


func _se_planter() -> void:
	remove_from_group(&"ennemis")
	_retoucher_le_squelette(false)
	_jouer(&"cachee")
	_position_du_modele = _place_debout + Vector3.DOWN * HAUTEUR_DU_COU * _modele.get_node("Glb").scale.y


# Sous terre, rien ne doit chercher à poser ses pieds sur le sol.
func _retoucher_le_squelette(oui: bool) -> void:
	for retouche: Node in _squelette.get_children():
		if retouche is SkeletonModifier3D and not retouche is CorpsInerte:
			(retouche as SkeletonModifier3D).active = oui


# Elle ne sort pas d'un portail : elle reste sur place le temps de se dresser.
func _agir_en_apparition() -> void:
	if _temps_etat >= DUREE_DE_LA_SORTIE:
		_changer_etat(Etat.POURSUITE)


func _quand_mort(coup: Coup) -> void:
	var eteindre: Tween = create_tween()
	eteindre.tween_method(func(v: float) -> void: _seve.set_shader_parameter(&"vie", v), 1.0, 0.0, 0.8)
	super(coup)

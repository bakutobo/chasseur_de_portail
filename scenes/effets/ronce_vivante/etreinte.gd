extends Node3D
class_name Etreinte
## Etreinte : des racines sortent de terre, s'enroulent autour d'un ennemi et
## boivent sa force. Le nœud est accroché à l'ennemi.
##
##     var prise := Etreinte.enlacer(ennemi, 3.5, combat)          # jusqu'aux épaules
##     Etreinte.enlacer(ennemi, 3.0, combat, Etreinte.AUX_JAMBES)  # le passif
##     prise.boit.connect(...)       # une gorgée : elle fait mal, elle soigne
##     prise.lacher()                # les racines sèchent
##
## Tenu jusqu'aux épaules, un ennemi ne peut plus rien faire. Une grosse bête
## (Colosse, boss) est seulement ralentie. Tenu aux jambes, il est ralenti.

## Une gorgée de sa force vient d'être bue.
signal boit(ennemi: Ennemi)
## Elle ne tient plus rien (temps écoulé, ennemi mort, `lacher`).
signal finie

const GROUPE: StringName = &"etreintes"
const AUX_JAMBES: float = 0.52
const AUX_EPAULES: float = 1.0
const DUREE_POUR_ENLACER: float = 0.34
const DUREE_POUR_SECHER: float = 0.75
const LENTEUR: float = 0.5
const LENTEUR_LOURDE: float = 0.65
## Ce qu'elle boit : des points de vie par seconde.
const SOIF: float = 1.0
const RAYON_DU_TROU: float = 1.5
## Les racines sont faites pour un corps de cette largeur.
const RAYON_DU_CORPS: float = 0.42
const TAILLE_LA_PLUS_GRANDE: float = 2.6

var _ennemi: Ennemi = null
var _reste: float = 0.0
var _jusqu_ou: float = AUX_EPAULES
var _est_finie: bool = false
var _racines: BoisVivant = null


## L'étreinte qui tient `ennemi`, ou null.
static func sur(ennemi: Ennemi) -> Etreinte:
	for enfant: Node in ennemi.get_children():
		if enfant is Etreinte and not enfant._est_finie:
			return enfant
	return null


## Répond null si l'ennemi n'est plus là. S'il est déjà tenu, la prise dure plus
## longtemps, et monte s'il le faut.
static func enlacer(ennemi: Ennemi, duree: float, buveur: Node3D, jusqu_ou: float = AUX_EPAULES) -> Etreinte:
	if ennemi == null or ennemi.est_mort or ennemi.est_absente:
		return null
	var prise: Etreinte = sur(ennemi)
	if prise == null:
		prise = Etreinte.new()
		prise._ennemi = ennemi
		prise._jusqu_ou = jusqu_ou
		ennemi.add_child(prise)
	elif jusqu_ou > prise._jusqu_ou:
		prise._jusqu_ou = jusqu_ou
		prise._racines.jaillir(DUREE_POUR_ENLACER, jusqu_ou)
	prise._reste = maxf(prise._reste, duree)
	prise._tenir(duree)
	ennemi.saigner(SOIF, duree, buveur)
	return prise


## Vrai si cet ennemi peut être immobilisé (pas une grosse bête, pas un boss).
static func peut_tenir(ennemi: Ennemi) -> bool:
	return not (ennemi.est_lourde() or ennemi is Boss)


func _ready() -> void:
	add_to_group(GROUPE)
	_ennemi.blesse.connect(_quand_il_perd_de_la_vie)
	_ennemi.mort.connect(lacher)
	var taille: float = clampf(_largeur_de_l_ennemi() / RAYON_DU_CORPS, 1.0, TAILLE_LA_PLUS_GRANDE)
	var ici: Vector3 = _ennemi.global_position
	_racines = BoisVivant.planter(self, ici, BoisVivant.ETREINTE, randi())
	_racines.scale = Vector3.ONE * taille
	_racines.rotation.y = randf() * TAU
	_racines.jaillir(DUREE_POUR_ENLACER, _jusqu_ou)
	_racines.boire(true)
	RonceVivante.eclairer(_racines, ici + Vector3(0.0, 1.6, 0.0) + _ennemi.direction_regard() * 1.3, 1.6, 4.5, _reste + 0.6)
	var monde: Node = _ennemi.get_parent()
	TerreFendue.poser(monde, ici, RAYON_DU_TROU * taille * (0.7 + 0.3 * _jusqu_ou), 2.2)
	RonceVivante.crever_le_sol(monde, ici, 1.0 * taille, 0.55 if _jusqu_ou < AUX_EPAULES else 0.9)


func _physics_process(delta: float) -> void:
	if _est_finie:
		return
	_reste -= delta
	if _reste <= 0.0 or _ennemi.est_absente:
		lacher()


## Les racines lâchent prise, sèchent et tombent en miettes.
func lacher() -> void:
	if _est_finie:
		return
	_est_finie = true
	if not _ennemi.est_mort:
		_ennemi.liberer()
		_ennemi.saigner(0.0, 0.0)
	# Elles restent plantées là, même si l'ennemi s'en va.
	_racines.reparent(_ennemi.get_parent())
	_racines.boire(false)
	_racines.secher(DUREE_POUR_SECHER)
	RonceVivante.tomber_en_miettes(_ennemi.get_parent(), _racines.global_position, 0.9, 1.3 * _jusqu_ou, 16)
	finie.emit()
	queue_free()


# La zone s'en va avec l'ennemi : le fruit doit le savoir.
func _exit_tree() -> void:
	if not _est_finie:
		_est_finie = true
		finie.emit()


func _tenir(duree: float) -> void:
	if _jusqu_ou >= AUX_EPAULES and peut_tenir(_ennemi) and _ennemi.retenir(duree):
		return
	_ennemi.ralentir(LENTEUR if peut_tenir(_ennemi) else LENTEUR_LOURDE, duree)


func _quand_il_perd_de_la_vie(coup: Coup) -> void:
	if coup.est_sans_reaction and not _est_finie:
		boit.emit(_ennemi)


func _largeur_de_l_ennemi() -> float:
	for enfant: Node in _ennemi.get_children():
		var collision := enfant as CollisionShape3D
		if collision != null and collision.shape is CapsuleShape3D:
			return (collision.shape as CapsuleShape3D).radius
	return RAYON_DU_CORPS

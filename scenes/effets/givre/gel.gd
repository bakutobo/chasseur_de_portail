extends Node3D
class_name Gel
## Gel : le froid sur un ennemi (Fruit de Givre). Le nœud est accroché à
## l'ennemi. Deux étapes :
##
##     Gel.refroidir(ennemi)             # il blanchit et marche moins vite
##     Gel.geler(ennemi, 1.6)            # il est pris dans la glace, immobile
##     Gel.briser(ennemi)                # la glace casse ; vrai s'il était gelé
##
## Une grosse bête (Colosse, boss) ne gèle pas : elle est seulement refroidie,
## plus longtemps. Un ennemi qui sort de la glace ne regèle pas tout de suite
## (`REPIT`), sauf avec `meme_apres_un_repit` : on ne peut pas l'y garder sans fin.

const GROUPE: StringName = &"gels"
const SHADER: Shader = preload("res://scenes/effets/givre/corps_gele.gdshader")
const DUREE_DU_FROID: float = 3.0
const DUREE_DU_FROID_LOURDE: float = 4.5
const LENTEUR: float = 0.55
const LENTEUR_LOURDE: float = 0.7
const REPIT: float = 3.0
## Combien le corps blanchit : refroidi, puis pris dans la glace.
const PRISE_DU_FROID: float = 0.42
const PRISE_DU_GEL: float = 1.0
const VITESSE_DE_LA_PRISE: float = 5.0
const VITESSE_DE_LA_FONTE: float = 1.2
const HAUTEUR_DU_CORPS: float = 1.9
const TAILLE_SUR_UNE_LOURDE: float = 1.5

var _ennemi: Ennemi = null
var _reste_du_froid: float = 0.0
var _repit: float = 0.0
var _est_gele: bool = false
var _prise: float = 0.0
var _eclat: float = 0.0
var _matiere: ShaderMaterial = null
var _porteurs: Array[Material] = []          # Les voiles qui portent notre givre.
var _maillages: Array[MeshInstance3D] = []   # Ceux qui n'avaient pas de voile.
var _pied: Cristaux = null
var _flocons: GPUParticles3D = null


## Le froid sur `ennemi`, ou null.
static func sur(ennemi: Ennemi) -> Gel:
	for enfant: Node in ennemi.get_children():
		if enfant is Gel and not enfant.is_queued_for_deletion():
			return enfant
	return null


static func est_gele(ennemi: Ennemi) -> bool:
	return ennemi.est_gelee


static func refroidir(ennemi: Ennemi) -> Gel:
	if ennemi == null or ennemi.est_mort or ennemi.est_absente:
		return null
	var gel: Gel = sur(ennemi)
	if gel == null:
		gel = Gel.new()
		gel._ennemi = ennemi
		ennemi.add_child(gel)
	var est_lourde: bool = ennemi.est_lourde() or ennemi is Boss
	gel._reste_du_froid = DUREE_DU_FROID_LOURDE if est_lourde else DUREE_DU_FROID
	ennemi.ralentir(LENTEUR_LOURDE if est_lourde else LENTEUR, gel._reste_du_froid)
	return gel


## Répond vrai s'il est bien pris dans la glace.
static func geler(ennemi: Ennemi, duree: float, meme_apres_un_repit: bool = false) -> bool:
	var gel: Gel = refroidir(ennemi)
	if gel == null:
		return false
	gel._eclat = 0.5
	if gel._repit > 0.0 and not meme_apres_un_repit:
		return false
	if not ennemi.geler(duree):
		return false
	gel._prendre()
	return true


## Casse la glace. Répond vrai s'il était gelé.
static func briser(ennemi: Ennemi, elan: Vector3 = Vector3.ZERO) -> bool:
	var gel: Gel = sur(ennemi)
	if gel == null or not gel._est_gele:
		return false
	ennemi.degeler()
	gel._casser(elan)
	return true


## Une matière de givre neuve, à poser par-dessus un modèle.
static func nouvelle_matiere() -> ShaderMaterial:
	var matiere := ShaderMaterial.new()
	matiere.shader = SHADER
	matiere.set_shader_parameter(&"dessin", Givre.DESSIN)
	return matiere


func _ready() -> void:
	add_to_group(GROUPE)
	_matiere = nouvelle_matiere()
	var taille: float = TAILLE_SUR_UNE_LOURDE if _ennemi.est_lourde() else 1.0
	_matiere.set_shader_parameter(&"hauteur_du_corps", HAUTEUR_DU_CORPS * taille)
	_blanchir_le_modele()
	_flocons = Givre.flocons(10, 1.3, 0.45 * taille, 0.028)
	_flocons.position = Vector3.UP * 0.95 * taille
	add_child(_flocons)
	_ennemi.mort.connect(_quand_il_meurt)


# Le givre passe par-dessus le voile que la créature a déjà (celui qui la fait
# clignoter), sans le remplacer.
func _blanchir_le_modele() -> void:
	for maillage: MeshInstance3D in _ennemi.find_children("*", "MeshInstance3D", true, false):
		if maillage is Cristaux or maillage.name.begins_with("Franges") or maillage.skin == null:
			continue
		var voile: Material = maillage.material_overlay
		if voile == null:
			maillage.material_overlay = _matiere
			_maillages.append(maillage)
		elif not _porteurs.has(voile) and voile.next_pass == null:
			voile.next_pass = _matiere
			_porteurs.append(voile)


func _process(delta: float) -> void:
	var voulue: float = 0.0
	if _est_gele:
		voulue = PRISE_DU_GEL
	elif _reste_du_froid > 0.0:
		voulue = PRISE_DU_FROID
	_prise = move_toward(_prise, voulue, delta * (VITESSE_DE_LA_PRISE if voulue > _prise else VITESSE_DE_LA_FONTE))
	_eclat = move_toward(_eclat, 0.0, delta * 3.5)
	_matiere.set_shader_parameter(&"prise", _prise)
	_matiere.set_shader_parameter(&"eclat", _eclat * 0.8)
	_matiere.set_shader_parameter(&"pieds", _ennemi.global_position)
	_flocons.emitting = voulue > 0.0
	if voulue <= 0.0 and _prise <= 0.0 and _repit <= 0.0:
		queue_free()


func _physics_process(delta: float) -> void:
	_reste_du_froid -= delta
	_repit -= delta
	# La glace a tenu jusqu'au bout sans qu'on la casse.
	if _est_gele and not _ennemi.est_gelee:
		_casser(Vector3.ZERO)


func _prendre() -> void:
	_est_gele = true
	_eclat = 0.6
	if is_instance_valid(_pied):
		return
	var ou: Vector3 = _ennemi.global_position
	_pied = Cristaux.planter(self, ou, Cristaux.PIED, randi())
	_pied.rotation.y = randf() * TAU
	_pied.jaillir(0.16)
	SolGele.poser(_ennemi.get_parent(), ou, 1.3, 1.6, 0.25)
	Sons.jouer("givre_gele", ou, -3.0)


func _casser(elan: Vector3) -> void:
	_est_gele = false
	_repit = REPIT
	_prise = minf(_prise, PRISE_DU_FROID)
	if is_instance_valid(_pied):
		_pied.queue_free()
	_pied = null
	var ou: Vector3 = _ennemi.global_position
	Givre.casser(_ennemi.get_parent(), ou + Vector3.UP * 0.8, Vector3(0.35, 0.7, 0.35),
			34 if elan.is_zero_approx() else 60, elan)
	Sons.jouer("givre_brise", ou, -2.0 if not elan.is_zero_approx() else -8.0)


func _quand_il_meurt() -> void:
	if _est_gele:
		_casser(Vector3.ZERO)
	_reste_du_froid = 0.0


## Fait fondre tout de suite (le héros a changé de fruit).
func eteindre() -> void:
	if _est_gele:
		_ennemi.degeler()
		_casser(Vector3.ZERO)
	_reste_du_froid = 0.0
	_repit = 0.0


func _exit_tree() -> void:
	for voile: Material in _porteurs:
		if voile.next_pass == _matiere:
			voile.next_pass = null
	for maillage: MeshInstance3D in _maillages:
		if is_instance_valid(maillage) and maillage.material_overlay == _matiere:
			maillage.material_overlay = null

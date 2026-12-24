extends Node3D
class_name Brulure
## Brulure : un ennemi qui a pris feu (Fruit de Braise). Le nœud est accroché
## à l'ennemi : il montre les flammes et lui fait perdre des PV petit à petit.
##
##     Brulure.enflammer(ennemi, attaquant)          # il brûle, et le feu peut sauter
##     Brulure.enflammer(ennemi, attaquant, false)   # il brûle, c'est tout
##
## S'il meurt en brûlant, le feu saute sur ses voisins. Un feu qui a sauté ne
## saute pas une deuxième fois : pas de réaction en chaîne sans fin.
##
## Un ennemi n'a qu'un seul feu à la fois : l'enflammer encore remet seulement
## le temps à zéro (les dégâts ne s'ajoutent pas).

const GROUPE: StringName = &"brulures"
const DEGATS_PAR_MORSURE: int = 1
const INTERVALLE: float = 1.0
const DUREE: float = 4.0
## Jusqu'où le feu saute quand l'ennemi meurt.
const RAYON_DU_SAUT: float = 3.5
const DUREE_EXTINCTION: float = 0.6
## Une fois éteint, on laisse les dernières braises retomber.
const DELAI_DE_NETTOYAGE: float = 1.2
const HAUTEUR_DU_FOYER: float = 0.95
const FORCE_LUMIERE: float = 1.3
const PORTEE_LUMIERE: float = 4.5
## Une grosse bête a de plus grandes flammes.
const TAILLE_SUR_UNE_LOURDE: float = 1.45

## Vrai si ce feu saute sur les voisins à la mort de l'ennemi.
var peut_sauter: bool = true

var _ennemi: Ennemi = null
var _attaquant: Node3D = null
var _reste: float = DUREE
var _temps_avant_degats: float = INTERVALLE
var _est_eteinte: bool = false
var _force: float = 1.0
var _decalage: float = randf() * 100.0
var _flammes: GPUParticles3D = null
var _braises: GPUParticles3D = null
var _lampe: OmniLight3D = null


## Met le feu à `ennemi` (ou ranime le feu qu'il a déjà).
static func enflammer(ennemi: Ennemi, attaquant: Node3D, saute: bool = true) -> Brulure:
	if ennemi == null or ennemi.est_mort or ennemi.est_absente:
		return null
	var deja: Brulure = sur(ennemi)
	if deja != null:
		deja._reste = DUREE
		deja.peut_sauter = deja.peut_sauter or saute
		return deja
	var brulure := Brulure.new()
	brulure.peut_sauter = saute
	brulure._ennemi = ennemi
	brulure._attaquant = attaquant
	ennemi.add_child(brulure)
	Sons.jouer("braise_enflammer", ennemi.global_position, -4.0)
	return brulure


## Le feu qui brûle sur `ennemi`, ou null.
static func sur(ennemi: Ennemi) -> Brulure:
	for enfant: Node in ennemi.get_children():
		var brulure: Brulure = enfant as Brulure
		if brulure != null and not brulure._est_eteinte:
			return brulure
	return null


func _ready() -> void:
	add_to_group(GROUPE)
	position = Vector3.UP * HAUTEUR_DU_FOYER
	var taille: float = TAILLE_SUR_UNE_LOURDE if _ennemi.est_lourde() else 1.0
	_flammes = Feu.flammes(24, 0.75, Vector2(0.62, 1.05) * taille, 0.34 * taille, 3.2, 0.25, 0.28)
	var foyer: ParticleProcessMaterial = _flammes.process_material
	foyer.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	foyer.emission_box_extents = Vector3(0.22, 0.65, 0.22) * taille
	foyer.emission_shape_offset = Vector3.DOWN * 0.25 * taille   # Une flamme pousse vers le haut.
	add_child(_flammes)
	_braises = Feu.braises(12, 1.3, 0.35 * taille, 1.2)
	add_child(_braises)
	_lampe = Feu.lumiere(0.0, PORTEE_LUMIERE)
	add_child(_lampe)
	_ennemi.mort.connect(_quand_il_meurt)


func _process(_delta: float) -> void:
	_lampe.light_energy = FORCE_LUMIERE * _force * Feu.vacillement(_decalage)


func _physics_process(delta: float) -> void:
	if _est_eteinte:
		return
	_reste -= delta
	_temps_avant_degats -= delta
	if _temps_avant_degats <= 0.0:
		_temps_avant_degats += INTERVALLE
		_bruler()
	if _reste <= 0.0:
		eteindre()


## Le feu meurt doucement, puis le nœud s'en va.
func eteindre() -> void:
	if _est_eteinte:
		return
	_est_eteinte = true
	_flammes.emitting = false
	_braises.emitting = false
	var fin: Tween = create_tween()
	fin.tween_property(self, "_force", 0.0, DUREE_EXTINCTION)
	fin.tween_interval(DELAI_DE_NETTOYAGE)
	fin.tween_callback(queue_free)


# Une morsure du feu : des PV en moins, sans faire broncher (comme la Saignée).
func _bruler() -> void:
	var morsure: Coup = Coup.new()
	morsure.degats = DEGATS_PAR_MORSURE
	morsure.est_sans_reaction = true
	morsure.attaquant = _attaquant if is_instance_valid(_attaquant) else null
	_ennemi.recevoir_coup(morsure)
	Evenements.coup_porte.emit(morsure, _ennemi)


func _quand_il_meurt() -> void:
	if _est_eteinte:
		return
	if peut_sauter:
		for corps: Node3D in ZonesTouche.cercle(get_world_3d(), _ennemi.global_position,
				RAYON_DU_SAUT, ZonesTouche.MASQUE_ENNEMIS):
			var voisin: Ennemi = corps as Ennemi
			if voisin != null and voisin != _ennemi:
				Brulure.enflammer(voisin, _attaquant, false)
	eteindre()

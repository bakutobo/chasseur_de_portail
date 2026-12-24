extends StaticBody3D
class_name MurDeGlace
## MurDeGlace : la Muraille du Fruit de Givre (touche A). Un vrai mur : ni les
## ennemis ni leurs projectiles ne passent. Il fond tout seul au bout de
## `DUREE`, ou explose vers l'avant (`exploser`).
##
##     var mur := MurDeGlace.dresser(parent, position, direction)

## Il n'est plus là (fondu ou explosé).
signal tombe

const DUREE: float = 7.0
const DUREE_POUR_SORTIR: float = 0.3
const DUREE_DE_LA_FONTE: float = 0.7
const HAUTEUR: float = 2.4
const EPAISSEUR: float = 0.7
const COUCHE_DU_MONDE: int = 1

var direction: Vector3 = Vector3.FORWARD

var _reste: float = DUREE
var _est_tombe: bool = false
var _glace: Cristaux = null
var _brume: GPUParticles3D = null
var _collision: CollisionShape3D = null


static func dresser(parent: Node, ou: Vector3, vers: Vector3) -> MurDeGlace:
	var mur := MurDeGlace.new()
	mur.direction = vers
	parent.add_child(mur)
	mur.global_position = ou
	mur.global_basis = Basis.looking_at(vers)
	return mur


func _ready() -> void:
	collision_layer = COUCHE_DU_MONDE
	collision_mask = 0
	var boite := BoxShape3D.new()
	boite.size = Vector3(Cristaux.LARGEUR_DU_MUR, HAUTEUR, EPAISSEUR)
	_collision = CollisionShape3D.new()
	_collision.shape = boite
	_collision.position = Vector3.UP * HAUTEUR * 0.5
	add_child(_collision)
	_glace = Cristaux.planter(self, Vector3.ZERO, Cristaux.MUR)
	_glace.position = Vector3.ZERO
	_glace.jaillir(DUREE_POUR_SORTIR)
	_brume = Givre.brume(16, 2.2, 1.5, 0.35)
	var souffle: ParticleProcessMaterial = _brume.process_material
	souffle.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	souffle.emission_box_extents = Vector3(Cristaux.LARGEUR_DU_MUR * 0.5, 0.05, 0.5)
	_brume.position = Vector3.UP * 0.3
	add_child(_brume)
	var lampe: OmniLight3D = Givre.lumiere(0.7, 5.0)
	lampe.position = Vector3(0.0, 1.0, 0.0)
	add_child(lampe)
	_sortir_de_terre.call_deferred()


func _sortir_de_terre() -> void:
	SolGele.poser(get_parent(), global_position, Cristaux.LARGEUR_DU_MUR * 0.72, DUREE, 0.3)
	Givre.casser(get_parent(), global_position + Vector3.UP * 0.3,
			_etendue(Vector3(Cristaux.LARGEUR_DU_MUR * 0.5, 0.1, 0.3)), 46, Vector3.UP * 5.0, 0.09)


func _physics_process(delta: float) -> void:
	if _est_tombe:
		return
	_reste -= delta
	if _reste <= 0.0:
		fondre()


# La zone s'en va avec le mur encore debout : le fruit doit le savoir.
func _exit_tree() -> void:
	if not _est_tombe:
		_est_tombe = true
		tombe.emit()


## Rentre doucement sous terre.
func fondre() -> void:
	if not _tomber():
		return
	_brume.emitting = false
	_glace.fondre(DUREE_DE_LA_FONTE)
	get_tree().create_timer(DUREE_DE_LA_FONTE + 1.5).timeout.connect(queue_free)


## Éclate vers l'avant : les morceaux partent comme des couteaux.
func exploser() -> void:
	if not _tomber():
		return
	Givre.casser(get_parent(), global_position + Vector3.UP * 1.2,
			_etendue(Vector3(Cristaux.LARGEUR_DU_MUR * 0.48, 1.0, 0.25)), 170, direction * 19.0, 0.26)
	queue_free()


func _tomber() -> bool:
	if _est_tombe:
		return false
	_est_tombe = true
	_collision.disabled = true
	tombe.emit()
	return true


# Une taille du mur, tournée comme lui, dans le monde.
func _etendue(taille: Vector3) -> Vector3:
	var a: Vector3 = (global_basis.x * taille.x).abs()
	var b: Vector3 = (global_basis.z * taille.z).abs()
	return Vector3(a.x + b.x, taille.y, a.z + b.z)

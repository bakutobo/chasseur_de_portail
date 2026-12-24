extends Node3D
class_name LameArdente
## LameArdente : l'arme du héros en feu (« Lame ardente » du Fruit de Braise).
## Le métal rougit et des flammes courent le long de la lame. Elles restent
## collées à l'arme, même dans un coup rapide : pas de traînée derrière elle.
##
##     var feu := LameArdente.allumer(modele_de_l_arme)
##     feu.eteindre()

const SHADER: Shader = preload("res://scenes/effets/feu/lame_ardente.gdshader")
const PART_DU_MANCHE: float = 0.3
const DUREE_ALLUMAGE: float = 0.3
const DUREE_EXTINCTION: float = 0.4
const DELAI_DE_NETTOYAGE: float = 0.6
const FORCE_LUMIERE: float = 1.4
const PORTEE_LUMIERE: float = 5.0
const MONTEE: float = 0.7

var _maillages: Array[MeshInstance3D] = []
var _matieres: Array[ShaderMaterial] = []
var _flammes: GPUParticles3D = null
var _braises: GPUParticles3D = null
var _lampe: OmniLight3D = null
var _force: float = 0.0
var _decalage: float = randf() * 100.0
var _est_eteinte: bool = false


## Met le feu à une arme. `modele` : son nœud dans la main du héros. S'il est
## vide (les poings), c'est la main elle-même qui brûle.
static func allumer(modele: Node3D) -> LameArdente:
	var feu := LameArdente.new()
	modele.add_child(feu)
	feu._fabriquer(modele)
	return feu


func eteindre() -> void:
	if _est_eteinte:
		return
	_est_eteinte = true
	_flammes.emitting = false
	_braises.emitting = false
	var fin: Tween = create_tween()
	fin.tween_property(self, "_force", 0.0, DUREE_EXTINCTION)
	fin.tween_callback(_enlever_le_rouge)
	fin.tween_interval(DELAI_DE_NETTOYAGE)
	fin.tween_callback(queue_free)


func _exit_tree() -> void:
	_enlever_le_rouge()


func _process(_delta: float) -> void:
	var vacille: float = Feu.vacillement(_decalage)
	_lampe.light_energy = FORCE_LUMIERE * _force * vacille
	for matiere: ShaderMaterial in _matieres:
		matiere.set_shader_parameter(&"force", _force * (0.8 + 0.2 * vacille))
	# Les flammes vivent dans le repère de l'arme (elles la suivent), mais un
	# feu monte toujours vers le ciel : on retourne le « haut » à chaque image.
	var haut: Vector3 = global_basis.orthonormalized().inverse() * Vector3.UP
	var mouvement: ParticleProcessMaterial = _flammes.process_material
	mouvement.direction = haut
	mouvement.gravity = haut * MONTEE * 3.0


func _fabriquer(modele: Node3D) -> void:
	var longueur: float = 0.12
	var epaisseur: float = 0.05
	for noeud: Node in modele.find_children("*", "MeshInstance3D", true, false):
		_maillages.append(noeud as MeshInstance3D)
	if not _maillages.is_empty():
		var lame: Lame = Lame.creer(modele, PART_DU_MANCHE, 0.05)
		_rougir(modele, lame)
		var trajet: Vector3 = lame.pointe_locale - lame.pied_local
		longueur = trajet.length()
		epaisseur = 0.015
		position = (lame.pied_local + lame.pointe_locale) * 0.5
		if not trajet.is_zero_approx():
			basis = Basis(Quaternion(Vector3.UP, trajet.normalized()))
	var nombre: int = clampi(roundi(longueur * 38.0), 12, 46)
	_flammes = Feu.flammes(nombre, 0.42, Vector2(0.3, 0.46), 0.05, 3.4, 0.0, 0.3)
	_flammes.local_coords = true
	var foyer: ParticleProcessMaterial = _flammes.process_material
	foyer.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	foyer.emission_box_extents = Vector3(epaisseur, longueur * 0.48, epaisseur)
	add_child(_flammes)
	_braises = Feu.braises(8, 0.8, 0.1, 0.5, 0.02)
	add_child(_braises)
	_lampe = Feu.lumiere(0.0, PORTEE_LUMIERE)
	add_child(_lampe)
	create_tween().tween_property(self, "_force", 1.0, DUREE_ALLUMAGE)


# Le métal chauffé au rouge : une matière posée par-dessus chaque morceau.
func _rougir(modele: Node3D, lame: Lame) -> void:
	for maillage: MeshInstance3D in _maillages:
		var vers_modele: Transform3D = Transform3D.IDENTITY
		var parent: Node = maillage
		while parent != modele:
			vers_modele = (parent as Node3D).transform * vers_modele
			parent = parent.get_parent()
		var vers_maillage: Transform3D = vers_modele.affine_inverse()
		var matiere := ShaderMaterial.new()
		matiere.shader = SHADER
		matiere.set_shader_parameter(&"bruit", Feu.bruit())
		matiere.set_shader_parameter(&"pied", vers_maillage * lame.pied_local)
		matiere.set_shader_parameter(&"pointe", vers_maillage * lame.pointe_locale)
		matiere.set_shader_parameter(&"force", 0.0)
		maillage.material_overlay = matiere
		_matieres.append(matiere)


# On n'enlève que sa propre matière : un autre feu a pu prendre la suite.
func _enlever_le_rouge() -> void:
	for numero: int in _matieres.size():
		if is_instance_valid(_maillages[numero]) \
				and _maillages[numero].material_overlay == _matieres[numero]:
			_maillages[numero].material_overlay = null

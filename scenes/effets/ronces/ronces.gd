extends Node3D
class_name Ronces
## Ronces : des épines de bois brûlé, veinées de cramoisi, qui jaillissent du
## sol, restent un moment, puis rentrent sous terre. Le Fruit de Ronce s'en
## sert pour son cercle (R) et pour sa Forêt de sang (V).
##
##     var ronces := Ronces.creer(parent, centre)
##     ronces.ajouter_epine(position, hauteur, penche, delai)
##     ronces.lancer(duree)

const COULEUR_BOIS: Color = Color(0.045, 0.028, 0.024)
const COULEUR_VEINES: Color = Color("c4283f")
const FORCE_VEINES: float = 2.2
const DUREE_POUSSE: float = 0.12
const DUREE_RETRAIT: float = 0.35
const SECTIONS: int = 6

var _epines: Array[Dictionary] = []
var _lueur: OmniLight3D = null
static var _matiere: ShaderMaterial = null


## Crée un groupe d'épines vide, posé au sol en `centre`.
static func creer(parent: Node, centre: Vector3) -> Ronces:
	var ronces := Ronces.new()
	parent.add_child(ronces)
	ronces.global_position = centre
	return ronces


## Ajoute une épine. `position` : son pied, au sol (dans le monde).
## `penche` : vers où elle se couche (une flèche, sa longueur = combien).
## `delai` : combien de temps après `lancer()` elle jaillit.
func ajouter_epine(position_du_pied: Vector3, hauteur: float, penche: Vector3, delai: float,
		epaisseur: float = 0.14) -> void:
	var forme := CylinderMesh.new()
	forme.top_radius = 0.0
	forme.bottom_radius = epaisseur
	forme.height = hauteur
	forme.radial_segments = SECTIONS
	forme.rings = 3
	forme.material = Ronces._matiere_du_bois()
	var epine := MeshInstance3D.new()
	epine.mesh = forme
	add_child(epine)
	var pied: Vector3 = position_du_pied - global_position
	# Couchée dans le sens de `penche` : on tourne autour de l'axe en travers.
	if not penche.is_zero_approx():
		var axe: Vector3 = Vector3.UP.cross(penche).normalized()
		epine.basis = Basis(axe, penche.length())
	epine.position = pied + epine.basis.y * (-hauteur * 0.5)
	_epines.append({"noeud": epine, "pied": pied, "hauteur": hauteur, "delai": delai})


## Fait jaillir toutes les épines, puis les fait rentrer après `duree` secondes.
func lancer(duree: float) -> void:
	_lueur = OmniLight3D.new()
	_lueur.light_color = COULEUR_VEINES
	_lueur.omni_range = 6.0
	_lueur.light_energy = 0.0
	_lueur.position = Vector3.UP * 1.0
	add_child(_lueur)
	var allume: Tween = create_tween()
	allume.tween_property(_lueur, "light_energy", 2.2, 0.1)
	allume.tween_interval(duree)
	allume.tween_property(_lueur, "light_energy", 0.0, DUREE_RETRAIT)

	var plus_tard: float = 0.0
	for fiche: Dictionary in _epines:
		var epine: MeshInstance3D = fiche["noeud"]
		var hauteur: float = fiche["hauteur"]
		var dehors: Vector3 = fiche["pied"] + epine.basis.y * (hauteur * 0.45)
		var pousse: Tween = epine.create_tween()
		pousse.tween_interval(fiche["delai"])
		pousse.tween_property(epine, "position", dehors, DUREE_POUSSE) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		pousse.tween_interval(duree)
		pousse.tween_property(epine, "position", fiche["pied"] - epine.basis.y * hauteur * 0.5,
				DUREE_RETRAIT).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		plus_tard = maxf(plus_tard, fiche["delai"])
	get_tree().create_timer(plus_tard + DUREE_POUSSE + duree + DUREE_RETRAIT + 0.2).timeout \
			.connect(queue_free)


# Une seule matière pour toutes les épines : bois brûlé presque noir, avec des
# veines cramoisies qui battent (voir ronce.gdshader).
static func _matiere_du_bois() -> ShaderMaterial:
	if _matiere != null:
		return _matiere
	_matiere = ShaderMaterial.new()
	_matiere.shader = preload("res://scenes/effets/ronces/ronce.gdshader")
	_matiere.set_shader_parameter(&"bois", COULEUR_BOIS)
	_matiere.set_shader_parameter(&"veines", COULEUR_VEINES)
	_matiere.set_shader_parameter(&"force_veines", FORCE_VEINES)
	return _matiere

extends CPUParticles3D
class_name PointeQuiRacle
## PointeQuiRacle : les petites étincelles quand la pointe de l'épée du boss
## traîne sur les dalles (quand il marche, ou qu'un coup rase le sol).
##
## Elle demande à `LameEtMurs` où est la pointe à l'écran. Trop haute ou presque
## immobile : plus d'étincelles.

## La pointe racle si elle est à moins de ça du sol (en mètres).
const HAUTEUR_MAX: float = 0.16
## ... et si elle avance au moins aussi vite (m/s).
const VITESSE_MIN: float = 0.6

var _lame: LameEtMurs = null
var _porteur: CharacterBody3D = null
var _avant: Vector3 = Vector3.ZERO


static func installer(lame: LameEtMurs, porteur: CharacterBody3D, couleur: Color) -> PointeQuiRacle:
	var pointe := PointeQuiRacle.new()
	pointe._lame = lame
	pointe._porteur = porteur
	pointe._fabriquer(couleur)
	porteur.add_child(pointe)
	return pointe


func _process(delta: float) -> void:
	var ici: Vector3 = _lame.pointe
	var vitesse: float = (ici - _avant).length() / maxf(delta, 0.001)
	_avant = ici
	global_position = Vector3(ici.x, _porteur.global_position.y + 0.03, ici.z)
	emitting = _porteur.is_on_floor() and vitesse > VITESSE_MIN \
			and ici.y - _porteur.global_position.y < HAUTEUR_MAX


func _fabriquer(couleur: Color) -> void:
	emitting = false
	amount = 14
	lifetime = 0.35
	randomness = 1.0
	local_coords = false
	direction = Vector3.UP
	spread = 65.0
	initial_velocity_min = 0.8
	initial_velocity_max = 2.6
	gravity = Vector3(0.0, -9.0, 0.0)
	scale_amount_min = 0.4
	var etincelle := BoxMesh.new()
	etincelle.size = Vector3(0.025, 0.025, 0.025)
	var matiere := StandardMaterial3D.new()
	matiere.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matiere.albedo_color = couleur * 1.6
	etincelle.material = matiere
	mesh = etincelle

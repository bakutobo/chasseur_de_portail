extends Node3D
class_name OiseauxDuCiel
## OiseauxDuCiel : des hirondelles qui tournent haut dans le ciel de la ville.
##
## Chacune suit un grand cercle qui dérive lentement, monte et descend, bat
## des ailes par séries puis plane. Le modèle (`assets/modeles/animaux/oiseau.glb`)
## a les ailes ouvertes au repos : on les fait seulement battre (`rotation.z`).

const MODELE: PackedScene = preload("res://assets/modeles/animaux/oiseau.glb")
const NOMBRE: int = 7
const HAUTEUR: Vector2 = Vector2(16.0, 30.0)
const RAYON: Vector2 = Vector2(10.0, 26.0)
const VITESSE: Vector2 = Vector2(6.0, 10.0)
const BATTEMENTS_PAR_SECONDE: float = 11.0
const AMPLEUR_BATTEMENT: float = 0.75
## Elles battent des ailes pendant une partie du temps, et planent le reste.
const PART_DE_BATTEMENT: float = 0.45
const TAILLE: float = 1.25

var _oiseaux: Array[Dictionary] = []
var _temps: float = 0.0


func _ready() -> void:
	for i: int in NOMBRE:
		var modele: Node3D = MODELE.instantiate() as Node3D
		modele.scale = Vector3.ONE * TAILLE
		add_child(modele)
		_oiseaux.append({
			"noeud": modele,
			"ailes": [modele.find_child("AileGauche", true, false), modele.find_child("AileDroite", true, false)],
			"hauteur": randf_range(HAUTEUR.x, HAUTEUR.y),
			"rayon": randf_range(RAYON.x, RAYON.y),
			"vitesse": randf_range(VITESSE.x, VITESSE.y) * (1.0 if randf() < 0.7 else -1.0),
			"phase": randf() * TAU,
			"centre": Vector3(randf_range(-12, 12), 0.0, randf_range(-12, 12)),
		})


func _process(delta: float) -> void:
	_temps += delta
	for oiseau: Dictionary in _oiseaux:
		var noeud: Node3D = oiseau["noeud"]
		var phase: float = oiseau["phase"]
		var rayon: float = oiseau["rayon"]
		var vitesse: float = oiseau["vitesse"]
		var angle: float = _temps * vitesse / rayon + phase
		var centre: Vector3 = oiseau["centre"] + Vector3(sin(_temps * 0.05 + phase), 0.0, cos(_temps * 0.04 + phase)) * 8.0
		var hauteur: float = oiseau["hauteur"] + sin(_temps * 0.3 + phase) * 3.0
		var ici: Vector3 = centre + Vector3(cos(angle) * rayon, hauteur, sin(angle) * rayon)
		var ecart: Vector3 = ici - noeud.position
		noeud.position = ici
		if ecart.length() > 0.0001:
			# Le modèle regarde +Z (comme tous les animaux de la ville).
			noeud.look_at(noeud.global_position + ecart, Vector3.UP, true)
			# Elle penche dans les virages.
			noeud.rotate_object_local(Vector3.BACK, -signf(vitesse) * 0.45)
		var bat: bool = fposmod(_temps * 0.25 + phase, 1.0) < PART_DE_BATTEMENT
		var battement: float = sin(_temps * TAU * BATTEMENTS_PAR_SECONDE + phase) * AMPLEUR_BATTEMENT if bat else 0.08
		var ailes: Array = oiseau["ailes"]
		(ailes[0] as Node3D).rotation.z = battement
		(ailes[1] as Node3D).rotation.z = -battement

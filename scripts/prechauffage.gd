extends RefCounted
class_name Prechauffage
## Prechauffage : montre une fois, au chargement d'une zone, les effets qui
## apparaissent pendant les combats (étincelles, traces de coup, chiffres).
##
## Pourquoi : la première fois que la carte graphique dessine un effet,
## Godot prépare son « shader » (le petit programme qui le dessine). Ça
## prenait jusqu'à 75 ms : une image figée, en plein combat, à la première
## créature qui disparaissait. En les montrant une fois au chargement (tout
## petits, juste devant la caméra, pendant une image), on paie ce prix
## pendant que l'écran charge, pas pendant le combat.
##
## Une zone qui a ses propres effets (la poussière d'un pilier qui casse...) les
## ajoute avec une fonction `montrer_ses_effets(devant: Vector3) -> Array[Node3D]` :
## elle les pose, tout petits, à `devant`, et ils sont effacés d'ici.

const EFFETS: Array[PackedScene] = [
	preload("res://scenes/effets/impact/impact.tscn"),
	preload("res://scenes/effets/trace_coup/trace_coup.tscn"),
	preload("res://scenes/effets/texte_volant/texte_volant.tscn"),
]
const IMAGES_A_MONTRER: int = 3

static var _ecoute: bool = false


## Préchauffe à chaque changement de zone (à appeler une fois).
static func ecouter() -> void:
	if _ecoute:
		return
	_ecoute = true
	Evenements.zone_changee.connect(prechauffer)


static func prechauffer(zone: Node) -> void:
	var arbre: SceneTree = zone.get_tree()
	await arbre.process_frame
	# On a pu repartir ailleurs entre-temps.
	if not is_instance_valid(zone) or not zone.is_inside_tree():
		return
	var camera: Camera3D = zone.get_viewport().get_camera_3d()
	if camera == null:
		return
	var devant: Vector3 = camera.global_position - camera.global_basis.z * 3.0
	var essais: Array[Node3D] = []
	for scene: PackedScene in EFFETS:
		var effet: Node3D = scene.instantiate()
		zone.add_child(effet)
		effet.global_position = devant
		effet.scale = Vector3.ONE * 0.01
		if effet is Impact:
			(effet as Impact).lancer(Color(1, 1, 1, 0.01), 4)
		elif effet.has_method("lancer") and effet is TexteVolant:
			(effet as TexteVolant).lancer("+0123456789 or", Color(1, 1, 1, 0.01), 64, 0.1)
		essais.append(effet)
	# L'onde au sol (créatures du château, boss) : un tout petit anneau.
	OndeAuSol.lancer(zone, devant, Color(1, 1, 1, 0.02), 0.05, 0.1)
	if zone.has_method(&"montrer_ses_effets"):
		essais.append_array(zone.call(&"montrer_ses_effets", devant))
	for _image: int in IMAGES_A_MONTRER:
		await arbre.process_frame
	for effet: Node3D in essais:
		if is_instance_valid(effet):
			effet.queue_free()

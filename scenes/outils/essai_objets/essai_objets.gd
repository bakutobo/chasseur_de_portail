extends Node
## EssaiObjets : essaie les objets de la ville dans le vrai jeu.
##   1. images par seconde, la caméra du héros au départ (8 s) ;
##   2. le héros marche dans un pot de fleurs : le pot doit bouger, le héros passer ;
##   3. le héros prend son épée et frappe un tonneau : il doit se casser.
## Pour filmer : godot --path . --write-movie captures/objets.avi --fixed-fps 30 res://scenes/outils/essai_objets/essai_objets.tscn

func _ready() -> void:
	var jeu: Node = (load("res://scenes/principal/principal.tscn") as PackedScene).instantiate()
	add_child(jeu)
	await get_tree().create_timer(2.0).timeout
	var heros: Heros = get_tree().get_first_node_in_group(&"heros") as Heros
	var images: int = 0
	var debut: int = Time.get_ticks_usec()
	while Time.get_ticks_usec() - debut < 8_000_000:
		await get_tree().process_frame
		images += 1
	print("[essai] images par seconde : %.1f" % (images / 8.0))
	var objets: Array[Node] = get_tree().get_nodes_in_group(&"objets_physiques")
	print("[essai] objets physiques : %d (cassables : %d)" % [objets.size(),
			objets.filter(func(o: Node) -> bool: return (o as ObjetPhysique).est_cassable()).size()])
	if objets.is_empty():
		get_tree().quit()
		return
	# 2. Le héros pousse un pot.
	var pot: ObjetPhysique = objets.filter(func(o: Node) -> bool: return (o as ObjetPhysique).sorte == "pot")[0]
	var depart_pot: Vector3 = pot.global_position
	heros.teleporter(depart_pot + Vector3(0, 0.1, -1.6), Vector3.BACK)
	await get_tree().create_timer(0.3).timeout
	# On fait marcher le héros droit sur le pot (comme le joueur le ferait).
	heros.set_physics_process(false)
	for _image: int in 72:
		heros.velocity = Vector3(0.0, -1.0, 3.0)
		heros.move_and_slide()
		await get_tree().physics_frame
	heros.set_physics_process(true)
	await get_tree().create_timer(0.5).timeout
	print("[essai] le pot a bougé de %.2f m ; le héros est passé à %.2f m de son départ" % [
			pot.global_position.distance_to(depart_pot), heros.global_position.distance_to(depart_pot)])
	# 3. Le héros frappe un tonneau à l'épée.
	var tonneaux: Array = get_tree().get_nodes_in_group(&"objets_physiques").filter(
			func(o: Node) -> bool: return (o as ObjetPhysique).sorte == "tonneau")
	var tonneau: ObjetPhysique = tonneaux[0]
	var ou: Vector3 = tonneau.global_position
	_appuyer(&"equiper_katana")
	heros.teleporter(ou + Vector3(1.4, 0.1, 0.0), Vector3.LEFT)
	await get_tree().create_timer(1.2).timeout
	for _coup: int in 3:
		_appuyer(&"attaquer")
		await get_tree().create_timer(0.6).timeout
	print("[essai] le tonneau est cassé : ", not is_instance_valid(tonneau))
	await get_tree().create_timer(5.0).timeout
	# 4. Les habitants contournent-ils les objets ? On regarde 20 s la plus
	# petite distance entre un habitant qui marche et un objet.
	var habitants: Array = get_tree().root.find_children("*", "Node3D", true, false).filter(
			func(n: Node) -> bool: return n is Habitant and n.chemin != null)
	var plus_pres: float = INF
	var temps: float = 0.0
	while temps < 20.0:
		await get_tree().process_frame
		temps += get_process_delta_time()
		for habitant: Node3D in habitants:
			for objet: Node in get_tree().get_nodes_in_group(&"objets_physiques"):
				var ecart: Vector3 = (objet as Node3D).global_position - habitant.global_position
				ecart.y = 0.0
				plus_pres = minf(plus_pres, ecart.length())
	print("[essai] en 20 s, un habitant est passé au plus près à %.2f m du centre d'un objet" % plus_pres)
	get_tree().quit()


# Une touche appuyée puis relâchée, comme si le joueur l'avait fait.
func _appuyer(action: StringName) -> void:
	for appuye: bool in [true, false]:
		var evenement: InputEventAction = InputEventAction.new()
		evenement.action = action
		evenement.pressed = appuye
		Input.parse_input_event(evenement)

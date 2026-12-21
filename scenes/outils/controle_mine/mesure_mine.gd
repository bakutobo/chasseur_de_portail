extends Node
## MesureMine : les images par seconde en plein combat, dans la grande veine et
## dans le grand hall du château, avec exactement les mêmes neuf créatures.
##
##     godot --audio-driver Dummy --path . res://scenes/outils/controle_mine/mesure_mine.tscn
##
## En fenêtre (la carte graphique doit vraiment dessiner), en 1920 × 1080, sans
## synchronisation verticale. Le héros frappe sans arrêt ; lui et les créatures
## sont rendus increvables, pour que le combat dure toute la mesure.
## SUR BATTERIE, le portable bride les jeux vers 30 images/s : ne regarder alors
## que le travail de la carte graphique (en ms).

const LIEUX: Array[Array] = [
	["château, grand hall", "res://scenes/zones/chateau/chateau.tscn", Vector3(0, 0.1, -49)],
	["mine, grande veine", "res://scenes/zones/mine/mine.tscn", Vector3(24, -19.9, -118)],
]
const EQUIPE: Array[PackedScene] = [Mine.COLOSSE, Mine.MAGE_NEANT, Mine.PORTE_LANTERNE, Mine.OMBRE_RAPIDE,
		Mine.PIOCHEUR, Mine.PIOCHEUR, Mine.PIOCHEUR, Mine.RODEUR, Mine.RODEUR]
const DUREE: float = 12.0

var _durees: Array[float] = []
var _gpu: float = 0.0
var _avant: int = 0
var _note: bool = false
var _heros: Heros


func _process(_delta: float) -> void:
	var maintenant: int = Time.get_ticks_usec()
	if _note and _avant > 0:
		_durees.append((maintenant - _avant) / 1000.0)
		var vue: RID = get_viewport().get_viewport_rid()
		_gpu += RenderingServer.viewport_get_measured_render_time_gpu(vue)
	_avant = maintenant


func _ready() -> void:
	add_child((load("res://scenes/principal/principal.tscn") as PackedScene).instantiate())
	await _attendre(2.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	get_window().size = Vector2i(1920, 1080)
	for lieu: Array in LIEUX:
		Partie.changer_zone(lieu[1])
		await _attendre(6.0)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_heros = get_tree().get_first_node_in_group(&"heros") as Heros
		_heros.points_de_vie_max = 999999
		_heros.points_de_vie = 999999
		_heros.combat().equiper(1)
		# On ne veut que nos neuf créatures : on enlève celles des salles.
		for enfant: Node in Partie.zone_actuelle.get_children():
			if enfant is SalleChateau:
				enfant.queue_free()
		for noeud: Node in get_tree().get_nodes_in_group(&"ennemis"):
			noeud.queue_free()
		_heros.teleporter(lieu[2], Vector3.FORWARD)
		await _attendre(2.0)
		print("[mesure] %s, sans combat : %s" % [lieu[0], await _periode(5.0)])
		for i: int in EQUIPE.size():
			var creature: Creature = EQUIPE[i].instantiate()
			Partie.zone_actuelle.add_child(creature)
			var angle: float = PI + PI * (i + 0.5) / EQUIPE.size()
			creature.global_position = lieu[2] + Vector3(cos(angle), 0.0, sin(angle)) * 6.0
			creature.renforcer(500.0, 0.1)
		await _attendre(3.0)
		print("[mesure] %s, 9 créatures : %s" % [lieu[0], await _periode(DUREE, true)])
	get_tree().quit()


func _periode(duree: float, frappe: bool = false) -> String:
	_durees.clear()
	_gpu = 0.0
	_note = true
	var t: float = 0.0
	while t < duree:
		await _attendre(0.15)
		t += 0.15
		if frappe:
			for est_appuye: bool in [true, false]:
				var appui := InputEventAction.new()
				appui.action = &"attaquer"
				appui.pressed = est_appuye
				Input.parse_input_event(appui)
	_note = false
	var triees: Array[float] = _durees.duplicate()
	triees.sort()
	var somme: float = 0.0
	for d: float in triees:
		somme += d
	var lentes: int = triees.filter(func(d: float) -> bool: return d > 20.0).size()
	return "%.0f images/s en moyenne, 1 %% les plus lentes à %.0f images/s, pire image %.1f ms, %d de plus de 20 ms ; carte graphique %.1f ms" % [
			1000.0 * triees.size() / somme, 1000.0 / triees[floori(triees.size() * 0.99)], triees[-1], lentes, _gpu / triees.size()]


func _attendre(secondes: float) -> void:
	await get_tree().create_timer(secondes, true, false, true).timeout

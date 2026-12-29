## Photos des trophées, pour les regarder.
## godot --audio-driver Dummy --windowed --resolution 960x960 --path . -s res://trophies/tests/preview.gd -- dossier_de_sortie
extends SceneTree

const Trophy := preload("res://trophies/trophy.gd")
## Couleurs d'essai proches de celles des ligues.
const COLORS := {
	"val1": [Color("2a4bd7"), Color("f2f2f2")], "val2": [Color("1c9c8a"), Color("f2c14e")],
	"kel1": [Color("c8262f"), Color("e8e8e8")], "sol1": [Color("7a1f5c"), Color("e08a12")],
	"cup": [Color("c8262f"), Color("2a4bd7")], "continental": [Color("2438a8"), Color("39b6d8")],
	"nations": [Color("0f7a4a"), Color("c8262f")],
}


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var world := Node3D.new()
	root.add_child(world)
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.55, 0.60, 0.72)
	sky_material.sky_horizon_color = Color(1.0, 0.96, 0.90)
	sky_material.ground_horizon_color = Color(0.62, 0.55, 0.48)
	sky_material.ground_bottom_color = Color(0.16, 0.14, 0.13)
	var sky := Sky.new()
	sky.sky_material = sky_material
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.045, 0.075)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.2
	env.glow_hdr_threshold = 1.8
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	world.add_child(world_env)
	# Éclairage de studio : une principale, un contre-jour, deux boîtes à lumière pour les reflets.
	_light(world, Vector3(-38, -35, 0), 1.2, Color(1.0, 0.95, 0.88), true)
	_light(world, Vector3(-20, 150, 0), 1.0, Color(0.65, 0.78, 1.0), false)
	for x in [-2.2, 2.2]:
		var panel := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.6, 2.2)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1, 1, 1)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		quad.material = mat
		panel.mesh = quad
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(panel)
		panel.position = Vector3(x, 0.9, 1.6)
		panel.look_at(Vector3(0, 0.3, 0))
	var probe := ReflectionProbe.new()
	probe.size = Vector3(8, 6, 8)
	probe.position.y = 0.4
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	world.add_child(probe)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(12, 12)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.05, 0.055, 0.07)
	floor_mat.roughness = 0.45
	plane.material = floor_mat
	floor_mesh.mesh = plane
	world.add_child(floor_mesh)
	var camera := Camera3D.new()
	camera.fov = 28
	world.add_child(camera)
	camera.make_current()
	root.msaa_3d = Viewport.MSAA_4X

	var line: Array[Node3D] = []
	for id in Trophy.IDS:
		var trophy := Trophy.make(id, COLORS[id][0], COLORS[id][1])
		world.add_child(trophy)
		line.append(trophy)
	# Gros plans, un par un.
	for i in line.size():
		for other in line:
			other.visible = false
		line[i].visible = true
		camera.position = Vector3(0.33, 0.66, 1.52)
		camera.look_at(Vector3(0, 0.335, 0))
		await _shot(out.path_join(Trophy.IDS[i] + ".png"))
	# Tous ensemble sur deux rangs.
	for i in line.size():
		line[i].visible = true
		var back := i < 4
		line[i].position = Vector3((i - 1.5) * 0.40 if back else (i - 5.0) * 0.40, 0.0, -0.30 if back else 0.30)
	camera.fov = 34
	camera.position = Vector3(0, 1.25, 3.0)
	camera.look_at(Vector3(0, 0.25, 0))
	await _shot(out.path_join("ensemble.png"))
	# La libération en vrai rendu ne doit rien signaler.
	for trophy in line:
		trophy.queue_free()
	await process_frame
	await process_frame
	quit()


func _light(world: Node3D, angles: Vector3, energy: float, color: Color, shadow: bool) -> void:
	var light := DirectionalLight3D.new()
	light.rotation_degrees = angles
	light.light_energy = energy
	light.light_color = color
	light.shadow_enabled = shadow
	light.directional_shadow_max_distance = 6.0
	world.add_child(light)


func _shot(path: String) -> void:
	for i in 12:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)

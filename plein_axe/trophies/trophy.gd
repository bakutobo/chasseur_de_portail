## Les trophées de Plein Axe, fabriqués par tools/blender_trophies/make_trophies.py.
extends RefCounted

const IDS: Array[String] = ["val1", "val2", "kel1", "sol1", "cup", "continental", "nations"]


## Trophée posé sur son socle : origine au pied, face avant vers +Z.
## c1 et c2 colorent les émaux, les gemmes et les rubans.
static func make(trophy_id: String, c1: Color, c2: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Trophy_" + trophy_id
	if not IDS.has(trophy_id):
		push_error("Trophée inconnu : " + trophy_id)
		return root
	var scene: PackedScene = load("res://assets/trophies/%s.glb" % trophy_id)
	var model := scene.instantiate()
	root.add_child(model)
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh_node := node as MeshInstance3D
		for i in mesh_node.mesh.get_surface_count():
			var source := mesh_node.mesh.surface_get_material(i) as BaseMaterial3D
			var color: Color
			match source.resource_name:
				"accent1":
					color = c1
				"accent2":
					color = c2
				_:
					continue
			# Copie : le matériau du fichier est partagé entre tous les exemplaires.
			var tinted := source.duplicate() as BaseMaterial3D
			tinted.albedo_color = color
			mesh_node.set_surface_override_material(i, tinted)
	return root

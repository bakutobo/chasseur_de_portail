## godot --headless --audio-driver Dummy --path . -s res://trophies/tests/trophy_test.gd
extends SceneTree

const Trophy := preload("res://trophies/trophy.gd")
const MAX_TRIANGLES := 80000

var failures := 0


func _init() -> void:
	for id in Trophy.IDS:
		_test(id)
	var unknown := Trophy.make("inconnu", Color.RED, Color.BLUE)
	_check(unknown.get_child_count() == 0, "un identifiant inconnu donne un nœud vide")
	unknown.free()
	print("TROPHÉES : %s" % ("tout passe" if failures == 0 else "%d échec(s)" % failures))
	quit(1 if failures else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		printerr("ÉCHEC : " + what)


func _meshes(trophy: Node3D) -> Array[Node]:
	return trophy.find_children("*", "MeshInstance3D", true, false)


func _test(id: String) -> void:
	var a := Trophy.make(id, Color.RED, Color.GREEN)
	var b := Trophy.make(id, Color.BLUE, Color.WHITE)
	var box := AABB()
	var triangles := 0
	var seen := {}
	var first := true
	for node in _meshes(a):
		var m := node as MeshInstance3D
		var xform := Transform3D.IDENTITY
		var parent: Node = m
		while parent != a:
			xform = (parent as Node3D).transform * xform
			parent = parent.get_parent()
		var local := xform * m.get_aabb()
		box = local if first else box.merge(local)
		first = false
		for i in m.mesh.get_surface_count():
			triangles += (m.mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			var mat := m.get_active_material(i) as BaseMaterial3D
			seen[m.mesh.surface_get_material(i).resource_name] = mat.albedo_color
	var height := box.size.y
	var center := box.get_center()
	print("%-12s hauteur %.3f m, largeur %.3f m, %d triangles, %d matériaux" % [id, height,
		maxf(box.size.x, box.size.z), triangles, seen.size()])
	_check(height >= 0.3 and height <= 0.7, id + " : hauteur hors de 0,3 à 0,7 m")
	_check(absf(box.position.y) < 0.002, id + " : l'origine n'est pas au pied")
	_check(Vector2(center.x, center.z).length() < 0.03, id + " : pas centré")
	_check(triangles > 2000 and triangles < MAX_TRIANGLES, id + " : nombre de triangles")
	_check(seen.get("accent1") == Color.RED, id + " : première couleur non appliquée")
	_check(seen.get("accent2") == Color.GREEN, id + " : seconde couleur non appliquée")
	# Le second exemplaire ne doit pas avoir repeint le premier.
	for pair in [[a, Color.RED], [b, Color.BLUE]]:
		for node in _meshes(pair[0]):
			var m := node as MeshInstance3D
			for i in m.mesh.get_surface_count():
				if m.mesh.surface_get_material(i).resource_name == "accent1":
					_check((m.get_active_material(i) as BaseMaterial3D).albedo_color == pair[1],
						id + " : couleurs partagées entre deux exemplaires")
	a.free()
	b.free()

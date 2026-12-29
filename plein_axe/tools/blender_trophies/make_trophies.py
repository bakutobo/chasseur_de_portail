"""Fabrique les 7 trophées originaux de Plein Axe.

blender.exe -b --factory-startup --python make_trophies.py -- [identifiant ...]

Unités en mètres, origine au pied, face avant vers -Y (devient +Z dans Godot).
Les matériaux « accent1 » et « accent2 » sont recolorés par trophies/trophy.gd.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

OUT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "trophies"))
TAU = math.tau

# Couleurs linéaires, métal, rugosité, émission.
MATERIALS = {
	"gold": ((1.0, 0.70, 0.28), 1.0, 0.22, 0.0),
	"gold_satin": ((0.92, 0.62, 0.24), 1.0, 0.42, 0.0),
	"silver": ((0.90, 0.91, 0.93), 1.0, 0.18, 0.0),
	"silver_satin": ((0.72, 0.74, 0.78), 1.0, 0.40, 0.0),
	"iron": ((0.11, 0.11, 0.125), 1.0, 0.44, 0.0),
	"marble": ((0.012, 0.014, 0.020), 0.0, 0.12, 0.0),
	"stone": ((0.085, 0.082, 0.078), 0.0, 0.70, 0.0),
	"wood": ((0.060, 0.022, 0.009), 0.0, 0.28, 0.0),
	"glow": ((1.0, 0.62, 0.20), 0.0, 0.10, 1.6),
	"crystal": ((0.62, 0.80, 0.95), 0.75, 0.04, 0.12),
	"accent1": ((0.02, 0.08, 0.60), 0.35, 0.20, 0.0),
	"accent2": ((0.80, 0.55, 0.05), 0.35, 0.20, 0.0),
}
parts = []


def mat(name):
	m = bpy.data.materials.get(name)
	if m:
		return m
	color, metal, rough, emit = MATERIALS[name]
	m = bpy.data.materials.new(name)
	m.use_nodes = True
	bsdf = m.node_tree.nodes["Principled BSDF"]
	bsdf.inputs["Base Color"].default_value = (*color, 1.0)
	bsdf.inputs["Metallic"].default_value = metal
	bsdf.inputs["Roughness"].default_value = rough
	if emit:
		bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
		bsdf.inputs["Emission Strength"].default_value = emit
	return m


def add(verts, faces, material, sharp=35.0, bevel=0.0):
	mesh = bpy.data.meshes.new("part")
	mesh.from_pydata([tuple(v) for v in verts], [], faces)
	bm = bmesh.new()
	bm.from_mesh(mesh)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	bm.to_mesh(mesh)
	bm.free()
	mesh.materials.append(mat(material))
	ob = bpy.data.objects.new("part", mesh)
	bpy.context.collection.objects.link(ob)
	if bevel:
		mod = ob.modifiers.new("bevel", "BEVEL")
		mod.width = bevel
		mod.segments = 2
		mod.limit_method = "ANGLE"
		mod.angle_limit = math.radians(30)
		bpy.context.view_layer.objects.active = ob
		bpy.ops.object.modifier_apply(modifier=mod.name)
		mesh = ob.data
	for p in mesh.polygons:
		p.use_smooth = True
	mesh.set_sharp_from_angle(angle=math.radians(sharp))
	parts.append(ob)
	return ob


def lathe(profile, material, n=80, radial=None, twist=None, phase=0.0, sharp=35.0, bevel=0.0):
	"""Solide de révolution. profile : liste (rayon, hauteur) de bas en haut."""
	verts, rings = [], []
	for r, z in profile:
		if r < 1e-6:
			rings.append([len(verts)])
			verts.append((0.0, 0.0, z))
			continue
		ring = []
		for i in range(n):
			a = TAU * i / n
			rr = r * (radial(a, z) if radial else 1.0)
			b = a + phase + (twist(z) if twist else 0.0)
			ring.append(len(verts))
			verts.append((rr * math.cos(b), rr * math.sin(b), z))
		rings.append(ring)
	faces = []
	for a, b in zip(rings, rings[1:]):
		for i in range(n):
			j = (i + 1) % n
			if len(a) == 1 and len(b) == 1:
				break
			if len(a) == 1:
				faces.append((a[0], b[j], b[i]))
			elif len(b) == 1:
				faces.append((a[i], a[j], b[0]))
			else:
				faces.append((a[i], a[j], b[j], b[i]))
	return add(verts, faces, material, sharp, bevel)


def tube(points, radius, material, sides=10, flat=1.0, closed=False, up=None, sharp=50.0):
	"""Tube balayé. radius : nombre ou fonction de t ; flat : épaisseur / largeur."""
	pts = [Vector(p) for p in points]
	count = len(pts)
	verts, faces = [], []
	normal = None
	for i, p in enumerate(pts):
		nxt = pts[(i + 1) % count] if closed else pts[min(i + 1, count - 1)]
		prv = pts[(i - 1) % count] if closed else pts[max(i - 1, 0)]
		t = (nxt - prv).normalized()
		if up:
			normal = Vector(up(p))
		elif normal is None:
			normal = Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))
		normal = (normal - t * normal.dot(t)).normalized()
		side = t.cross(normal)
		r = radius(i / max(count - 1, 1)) if callable(radius) else radius
		for k in range(sides):
			a = TAU * k / sides
			verts.append(p + side * (math.cos(a) * r) + normal * (math.sin(a) * r * flat))
	for i in range(count if closed else count - 1):
		a, b = i * sides, ((i + 1) % count) * sides
		for k in range(sides):
			j = (k + 1) % sides
			faces.append((a + k, a + j, b + j, b + k))
	if not closed:
		faces.append(tuple(range(sides))[::-1])
		faces.append(tuple(range((count - 1) * sides, count * sides)))
	return add(verts, faces, material, sharp)


def ring(radius, z, thick, material, n=80, sides=10):
	return tube([(radius * math.cos(TAU * i / n), radius * math.sin(TAU * i / n), z) for i in range(n)],
				thick, material, sides=sides, closed=True, up=lambda p: (0, 0, 1))


def bezier(p0, p1, p2, p3, n=40):
	p0, p1, p2, p3 = map(Vector, (p0, p1, p2, p3))
	out = []
	for i in range(n + 1):
		t = i / n
		u = 1 - t
		out.append(p0 * u**3 + p1 * 3 * u * u * t + p2 * 3 * u * t * t + p3 * t**3)
	return out


def polar(r, a, z):
	return Vector((r * math.cos(a), r * math.sin(a), z))


def ball(center, r, material, sub=3, squash=1.0, facet=False):
	bm = bmesh.new()
	bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
	bm.verts.ensure_lookup_table()
	bm.verts.index_update()
	verts = [Vector((v.co.x, v.co.y, v.co.z * squash)) + Vector(center) for v in bm.verts]
	faces = [tuple(v.index for v in f.verts) for f in bm.faces]
	bm.free()
	return add(verts, faces, material, 1.0 if facet else 60.0)


def box(center, size, material, rz=0.0, bevel=0.001):
	sx, sy, sz = (s / 2 for s in size)
	m = Matrix.Rotation(rz, 3, "Z")
	verts = [Vector(center) + m @ Vector((x * sx, y * sy, z * sz))
			for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
	faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
	return add(verts, faces, material, 35.0, bevel)


def text(line, width, max_size, location, material):
	curve = bpy.data.curves.new("text", "FONT")
	curve.body = line
	curve.size = max_size
	curve.align_x = "CENTER"
	curve.align_y = "CENTER"
	curve.extrude = 0.0006
	curve.offset = max_size * 0.012
	curve.resolution_u = 3
	ob = bpy.data.objects.new("text", curve)
	bpy.context.collection.objects.link(ob)
	bpy.context.view_layer.update()
	scale = min(1.0, width / max(ob.dimensions.x, 1e-6))
	mesh = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
	bpy.data.objects.remove(ob)
	mesh.transform(Matrix.Translation(location) @ Matrix.Rotation(math.pi / 2, 4, "X") @ Matrix.Scale(scale, 4))
	mesh.materials.clear()
	mesh.materials.append(mat(material))
	out = bpy.data.objects.new("text", mesh)
	bpy.context.collection.objects.link(out)
	parts.append(out)


def plinth(r, h, body="marble", trim="gold", lines=None, sides=8):
	"""Socle à pans coupés, une face plane devant. Renvoie la hauteur du dessus."""
	phase = -math.pi / 2 - math.pi / sides
	opts = {"n": sides, "phase": phase, "sharp": 25.0, "bevel": 0.0022}
	foot = h * 0.16
	lathe([(0, 0), (r * 1.14, 0), (r * 1.14, foot * 0.7), (r * 1.08, foot), (0, foot)], body, **opts)
	lathe([(0, foot), (r * 1.06, foot), (r * 1.06, foot + 0.007), (0, foot + 0.007)], trim, **opts)
	top = h - 0.022
	lathe([(0, foot + 0.007), (r, foot + 0.007), (r, top), (0, top)], body, **opts)
	lathe([(0, top), (r * 1.035, top), (r * 1.035, top + 0.007), (0, top + 0.007)], "accent1", **opts)
	lathe([(0, top + 0.007), (r * 1.02, top + 0.007), (r * 1.02, top + 0.010), (0, top + 0.010)], "accent2", **opts)
	lathe([(0, top + 0.010), (r * 0.98, top + 0.010), (r * 0.94, h - 0.004), (r * 0.90, h), (0, h)], trim, **opts)
	apothem = r * math.cos(math.pi / sides)
	face_w = 2 * r * math.sin(math.pi / sides)
	mid = (foot + 0.007 + top) / 2
	tall = (top - foot - 0.007) * 0.80
	box((0, -apothem - 0.001, mid), (face_w * 0.92, 0.004, tall), trim, bevel=0.0012)
	if lines:
		step = tall / (len(lines) + 0.25)
		for i, line in enumerate(lines):
			z = mid + step * ((len(lines) - 1) / 2 - i)
			text(line, face_w * 0.82, step * 0.98, (0, -apothem - 0.0034, z), "silver_satin" if trim == "iron" else "marble")
	else:
		# Écusson sans texte : un losange émaillé entre deux filets.
		s = tall * 0.36
		y = -apothem - 0.004
		add([(0, y - 0.004, mid), (-s, y, mid), (0, y, mid + s), (s, y, mid), (0, y, mid - s)],
			[(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1)], "accent1", 10.0)
		for side in (-1, 1):
			box((side * face_w * 0.28, y, mid), (face_w * 0.20, 0.0016, 0.003), "accent2", bevel=0.0004)
	return h


# ---------------------------------------------------------------- Le Grand Phare
def val1():
	z0 = plinth(0.118, 0.115, lines=["LE GRAND", "PHARE"])
	# Trois vagues émaillées qui s'enroulent au pied de la tour.
	for k in range(3):
		a0 = TAU * k / 3
		for offset, material, width in ((0.0, "accent1", 0.015), (0.34, "silver", 0.006)):
			pts = []
			for i in range(51):
				t = i / 50
				a = a0 + offset + t * 3.4
				pts.append(polar(0.092 - 0.048 * t, a, z0 + 0.004 + 0.105 * t**1.7 + 0.012 * math.sin(t * math.pi)))
			tube(pts, lambda t, w=width: 0.0015 + w * math.sin(math.pi * min(t * 0.92 + 0.04, 1)), material, flat=0.45,
				up=lambda p: (p.x, p.y, 0.6 * math.hypot(p.x, p.y)))
	lathe([(0, z0), (0.072, z0), (0.064, z0 + 0.014), (0.050, z0 + 0.024)], "silver_satin")
	bottom, top = z0 + 0.024, 0.455
	lathe([(0.050 - 0.020 * (i / 12), bottom + (top - bottom) * i / 12) for i in range(13)], "silver",
		n=160, radial=lambda a, z: 1.0 - 0.055 * abs(math.sin(a * 8)) ** 0.5, sharp=50)
	# Escalier en ruban d'or autour du fût.
	pts = []
	for i in range(151):
		t = i / 150
		pts.append(polar(0.052 - 0.020 * t, -1.2 + t * TAU * 2.25, bottom + 0.008 + (top - bottom - 0.03) * t))
	tube(pts, 0.0052, "gold", flat=0.35, up=lambda p: (p.x, p.y, 0))
	for z in (bottom + 0.004, top - 0.006):
		ring(0.053 - 0.021 * (z - bottom) / (top - bottom), z, 0.0045, "gold")
	# Galerie et garde-corps.
	lathe([(0.030, top), (0.050, top + 0.010), (0.052, top + 0.018), (0, top + 0.018)], "gold")
	g = top + 0.018
	for i in range(20):
		p = polar(0.047, TAU * i / 20, g)
		tube([p, p + Vector((0, 0, 0.020))], 0.0017, "gold", sides=6)
	ring(0.047, g + 0.021, 0.0028, "gold")
	lathe([(0, g), (0.027, g), (0.027, g + 0.058), (0, g + 0.058)], "glow", n=32)
	for i in range(8):
		p = polar(0.0295, TAU * i / 8, g)
		tube([p, p + Vector((0, 0, 0.060))], 0.0025, "gold", sides=8)
	ring(0.0295, g + 0.030, 0.0017, "gold")
	c = g + 0.058
	lathe([(0.026, c), (0.043, c + 0.003), (0.043, c + 0.008), (0.034, c + 0.018), (0.022, c + 0.034),
		(0.009, c + 0.044), (0.005, c + 0.050), (0, c + 0.052)], "accent1", n=8, sharp=25)
	for i in range(8):
		a = TAU * i / 8
		tube([polar(r, a, z) for r, z in ((0.0435, c + 0.007), (0.0345, c + 0.018), (0.0225, c + 0.034), (0.009, c + 0.045))],
			0.0017, "gold", sides=6)
	ball((0, 0, c + 0.060), 0.011, "gold")
	lathe([(0.0045, c + 0.068), (0.0015, c + 0.092), (0, c + 0.105)], "gold", n=16)


# ---------------------------------------------------------------- La Lanterne
def val2():
	z0 = plinth(0.100, 0.085, body="wood", trim="silver", lines=["LA LANTERNE"])
	lathe([(0, z0), (0.050, z0), (0.036, z0 + 0.012), (0.018, z0 + 0.022)], "silver")
	hexa = {"n": 6, "phase": -math.pi / 2 - math.pi / 6, "sharp": 25.0}
	lathe([(0.018 - 0.004 * math.sin(math.pi * i / 16), z0 + 0.022 + 0.060 * i / 16) for i in range(17)],
		"silver", twist=lambda z: (z - z0) * 30, **hexa)
	b = z0 + 0.082
	ring(0.020, b, 0.005, "accent2")
	lathe([(0.016, b), (0.040, b + 0.012), (0.062, b + 0.018), (0.064, b + 0.028), (0.055, b + 0.031), (0, b + 0.031)],
		"silver", bevel=0.0012, **hexa)
	lo, hi = b + 0.031, b + 0.151
	lathe([(0.030 + 0.020 * math.sin(math.pi * (0.12 + 0.76 * i / 12)), lo + (hi - lo) * i / 12) for i in range(13)],
		"glow", **hexa)
	for k in range(6):
		a = hexa["phase"] + TAU * k / 6
		post = bezier(polar(0.054, a, lo - 0.002), polar(0.078, a, lo + 0.035), polar(0.070, a, hi - 0.030),
					polar(0.050, a, hi + 0.002))
		tube(post, 0.0046, "silver")
		ball(post[20], 0.0068, "accent1", sub=2)
	for z, r in ((lo + 0.030, 0.0495), (hi - 0.030, 0.0495)):
		lathe([(r, z), (r + 0.003, z + 0.002), (r, z + 0.004)], "silver", **hexa)
	# Toit en pagode à six pans.
	lathe([(0, hi), (0.052, hi), (0.078, hi + 0.004), (0.080, hi + 0.010), (0.056, hi + 0.018), (0.034, hi + 0.034),
		(0.020, hi + 0.050), (0.016, hi + 0.058), (0, hi + 0.058)], "silver", bevel=0.001, **hexa)
	lathe([(0.0805, hi + 0.005), (0.0825, hi + 0.008), (0.0805, hi + 0.0105)], "accent1", **hexa)
	for k in range(6):
		a = hexa["phase"] + TAU * k / 6
		ball(polar(0.079, a, hi + 0.002), 0.0062, "accent2", sub=2)
	ball((0, 0, hi + 0.066), 0.011, "silver")
	cz = hi + 0.099
	tube([Vector((0.026 * math.cos(TAU * i / 48), 0, cz + 0.026 * math.sin(TAU * i / 48))) for i in range(48)],
		0.0048, "silver", closed=True, up=lambda p: (0, 1, 0))


# ---------------------------------------------------------------- La Couronne de Fer
def kel1():
	z0 = plinth(0.122, 0.110, body="stone", trim="iron", lines=["LA COURONNE", "DE FER"])
	lathe([(0, z0), (0.070, z0), (0.066, z0 + 0.012), (0.040, z0 + 0.020), (0, z0 + 0.022)], "iron", bevel=0.001)
	band = 0.305
	# Trois bras de forge torsadés portent la couronne.
	for k in range(3):
		a = -math.pi / 2 + TAU * k / 3
		path = bezier(polar(0.042, a + 0.9, z0 + 0.012), polar(0.000, a + 0.6, z0 + 0.080),
					polar(0.020, a, band - 0.070), polar(0.100, a, band), 48)
		for strand in (0.0, math.pi):
			pts = []
			for i, p in enumerate(path):
				w = strand + i * 0.34
				radial = Vector((math.cos(a), math.sin(a), 0))
				side = Vector((-math.sin(a), math.cos(a), 0))
				pts.append(p + (side * math.cos(w) + radial * math.sin(w)) * 0.0055)
			tube(pts, 0.0060, "iron", sides=8)
		ball(path[-1], 0.012, "silver")
	ring(0.031, z0 + 0.088, 0.007, "silver")
	inner, outer = 0.098, 0.108
	lathe([(inner, band), (outer, band), (outer, band + 0.052), (inner, band + 0.052), (inner, band)], "iron",
		n=120, bevel=0.0012)
	ring(outer, band + 0.003, 0.0055, "silver", n=120)
	ring(outer, band + 0.050, 0.0055, "silver", n=120)
	points = 10
	for k in range(points):
		a = -math.pi / 2 + TAU * k / points
		tall = 0.092 if k % 2 == 0 else 0.056
		w = 0.020 if k % 2 == 0 else 0.015
		out = Vector((math.cos(a), math.sin(a), 0))
		side = Vector((-math.sin(a), math.cos(a), 0))
		base = out * 0.103 + Vector((0, 0, band + 0.052))
		# Pointe en fer de lance, avec arête centrale, légèrement évasée.
		shape = [(-w, 0.0), (-w * 0.35, tall * 0.45), (-w * 0.75, tall * 0.68), (0.0, tall),
				(w * 0.75, tall * 0.68), (w * 0.35, tall * 0.45), (w, 0.0)]
		lean = lambda h: out * (0.16 * h * h / 0.092)
		verts = [base + side * x + Vector((0, 0, h)) + lean(h) for x, h in shape]
		n = len(verts)
		for sign in (1, -1):
			verts.append(base + out * (0.0075 * sign) + Vector((0, 0, tall * 0.42)) + lean(tall * 0.42))
		faces = []
		for i in range(n):
			faces.append((i, (i + 1) % n, n))
			faces.append(((i + 1) % n, i, n + 1))
		add(verts, faces, "iron", 20.0, 0.0008)
		if k % 2 == 0:
			ball(base + Vector((0, 0, tall + 0.004)) + lean(tall), 0.0085, "silver")
		# Gemmes et rivets sur le bandeau.
		ball(out * 0.110 + Vector((0, 0, band + 0.027)), 0.0125 if k % 2 == 0 else 0.0090,
			"accent1" if k % 2 == 0 else "accent2", sub=1, squash=1.25, facet=True)
		b = a + math.pi / points
		ball(polar(0.1085, b, band + 0.027), 0.0042, "silver", sub=2)


# ---------------------------------------------------------------- L'Amphore d'Or
def sol1():
	z0 = plinth(0.112, 0.105, lines=["L'AMPHORE", "D'OR"])
	lathe([(0, z0), (0.058, z0), (0.060, z0 + 0.008), (0.040, z0 + 0.018), (0.022, z0 + 0.034), (0.020, z0 + 0.052),
		(0.030, z0 + 0.060)], "gold")
	ring(0.024, z0 + 0.048, 0.006, "accent1")
	b = z0 + 0.060
	belly = [(0.030, b), (0.052, b + 0.020), (0.076, b + 0.055), (0.090, b + 0.095), (0.093, b + 0.128)]
	lathe(belly, "gold", n=192, radial=lambda a, z: 1.0 - 0.045 * (1 - abs(math.sin(a * 12)) ** 0.6), sharp=50)
	s = b + 0.128
	lathe([(0.093, s), (0.096, s + 0.004), (0.093, s + 0.008)], "gold")
	lathe([(0.093, s + 0.008), (0.090, s + 0.030), (0.080, s + 0.052)], "accent1", sharp=60)
	lathe([(0.080, s + 0.052), (0.082, s + 0.056), (0.078, s + 0.060), (0.058, s + 0.080), (0.038, s + 0.098),
		(0.031, s + 0.118), (0.033, s + 0.140), (0.046, s + 0.162), (0.060, s + 0.172), (0.061, s + 0.180),
		(0.052, s + 0.182), (0.040, s + 0.168), (0.027, s + 0.140), (0.0, s + 0.130)], "gold")
	ring(0.0595, s + 0.177, 0.0042, "gold")
	ring(0.033, s + 0.122, 0.0045, "accent2")
	# Frise de chevrons sur l'épaule.
	for i in range(28):
		a = TAU * i / 28
		p, q, r = polar(0.0935, a, s + 0.014), polar(0.0915, a + TAU / 56, s + 0.033), polar(0.0935, a + TAU / 28, s + 0.014)
		tube([p, q, r], 0.0021, "accent2", sides=6, sharp=70)
	# Anses en volute.
	for side in (-1, 1):
		path = bezier((side * 0.033, 0, s + 0.150), (side * 0.100, 0, s + 0.205), (side * 0.160, 0, s + 0.100),
					(side * 0.091, 0, s + 0.022))
		tube(path, lambda t: 0.0085 - 0.0022 * math.sin(math.pi * t), "gold", sides=14, flat=0.72, up=lambda p: (0, 1, 0))
		ball(path[-1], 0.0125, "gold")
	# Soleil de Solvarra en façade.
	cz, y = b + 0.098, -0.092
	ball((0, y, cz), 0.020, "accent2", sub=3)
	for i in range(16):
		a = TAU * i / 16
		length = 0.046 if i % 2 == 0 else 0.035
		tube([Vector((math.cos(a) * 0.022, y - 0.004, cz + math.sin(a) * 0.022)),
			Vector((math.cos(a) * length, y + 0.002 + length * length * 2.6, cz + math.sin(a) * length))],
			lambda t: 0.0040 * (1 - t) + 0.0004, "gold_satin", sides=6)


# ---------------------------------------------------------------- Coupe nationale
def cup():
	z0 = plinth(0.110, 0.100, body="wood", trim="silver")
	lathe([(0, z0), (0.062, z0), (0.058, z0 + 0.010), (0.030, z0 + 0.024), (0.016, z0 + 0.040)], "silver")
	s = z0 + 0.040
	lathe([(0.016, s), (0.012, s + 0.035), (0.012, s + 0.095), (0.020, s + 0.120)], "silver")
	# Nœud de trèfle doré au milieu du pied.
	knot = []
	for i in range(150):
		t = TAU * i / 150
		knot.append(Vector((math.sin(t) + 2 * math.sin(2 * t), math.cos(t) - 2 * math.cos(2 * t), -math.sin(3 * t))) * 0.0135
					+ Vector((0, 0, s + 0.064)))
	tube(knot, 0.0072, "gold", sides=12, closed=True)
	b = s + 0.116
	rim = b + 0.190
	spiral = lambda z: (z - b) * 5.5
	profile = [(0.020, b), (0.052, b + 0.018), (0.072, b + 0.050), (0.078, b + 0.090), (0.082, b + 0.130),
			(0.096, b + 0.170), (0.112, rim)]
	# Calice à huit pans vrillés : des sections rapprochées gardent les arêtes lisses.
	fine = []
	# Courbe de Catmull-Rom : les filets d'or suivent le galbe sans cassure.
	ctrl = [Vector((r, h)) for r, h in profile]
	ctrl = [ctrl[0] * 2 - ctrl[1]] + ctrl + [ctrl[-1] * 2 - ctrl[-2]]
	for p0, p1, p2, p3 in zip(ctrl, ctrl[1:], ctrl[2:], ctrl[3:]):
		for i in range(5):
			t = i / 5
			q = (p1 * 2 + (p2 - p0) * t + (p0 * 2 - p1 * 5 + p2 * 4 - p3) * t * t + (p1 * 3 - p0 - p2 * 3 + p3) * t**3) / 2
			fine.append((q.x, q.y))
	fine.append(profile[-1])
	lathe(fine + [(0.103, rim + 0.001), (0.088, b + 0.165), (0.070, b + 0.110), (0.0, b + 0.090)], "silver",
		n=8, twist=spiral, sharp=28)
	for k in range(8):
		a = TAU * k / 8
		tube([polar(r, a + spiral(z), z) for r, z in fine], 0.0022, "gold", sides=8)
		ball(polar(0.112, a + spiral(rim), rim), 0.0075, "gold", sub=2)
	corners = [polar(0.112, TAU * k / 8 + spiral(rim), rim) for k in range(8)]
	tube([corners[k].lerp(corners[(k + 1) % 8], i / 8) for k in range(8) for i in range(8)], 0.0045, "gold",
		closed=True, up=lambda p: (0, 0, 1))
	ring(0.022, b + 0.002, 0.0062, "accent1")
	# Deux rubans aux couleurs choisies, enroulés autour du pied.
	for k, material in enumerate(("accent1", "accent2")):
		pts = []
		for i in range(71):
			t = i / 70
			pts.append(polar(0.052 + 0.040 * t**2, k * math.pi - 0.5 - t * 4.2,
							b + 0.008 - 0.140 * t + 0.008 * math.sin(t * 9)))
		tube(pts, lambda t: 0.004 + 0.010 * math.sin(math.pi * min(t * 0.85 + 0.08, 1)), material, flat=0.16,
			up=lambda p: (p.x, p.y, 0))


# ---------------------------------------------------------------- Coupe continentale
def continental():
	z0 = plinth(0.120, 0.110, trim="silver")
	lathe([(0, z0), (0.066, z0), (0.060, z0 + 0.012), (0.026, z0 + 0.040), (0.015, z0 + 0.110), (0.012, z0 + 0.200),
		(0.022, z0 + 0.218), (0.0, z0 + 0.228)], "silver")
	for k in range(3):
		a = -math.pi / 2 + TAU * k / 3
		fin = bezier(polar(0.064, a, z0 + 0.008), polar(0.020, a, z0 + 0.040), polar(0.012, a, z0 + 0.100),
					polar(0.052, a, z0 + 0.232))
		tube(fin, lambda t: 0.012 * (1 - t) + 0.003, "gold", flat=0.35,
			up=lambda p, a=a: (-math.sin(a), math.cos(a), 0))
		ball(fin[-1], 0.007, "accent1", sub=2)
	c = Vector((0, 0, z0 + 0.375))

	def circle(r, tilt, turn, n=112):
		rot = Matrix.Rotation(turn, 3, "Z") @ Matrix.Rotation(tilt, 3, "Y")
		return [c + rot @ Vector((r * math.cos(TAU * i / n), 0, r * math.sin(TAU * i / n))) for i in range(n)]

	tube(circle(0.142, 0, 0), 0.0085, "gold", sides=14, closed=True, up=lambda p: (0, 1, 0))
	tube(circle(0.128, 0, 0), 0.0028, "silver", closed=True, up=lambda p: (0, 1, 0))
	for i in range(48):
		a = TAU * i / 48
		d = Vector((math.cos(a), 0, math.sin(a)))
		tube([c + d * 0.129, c + d * (0.138 if i % 6 == 0 else 0.135)], 0.0022 if i % 6 == 0 else 0.0012, "silver", sides=6)

	# Rose des vents à huit branches, facettée des deux côtés.
	def star(long, waist, depth, turn, material):
		verts = []
		for i in range(8):
			a = math.pi / 2 + turn + TAU * i / 8
			r = long if i % 2 == 0 else waist
			verts.append(c + Vector((math.cos(a) * r, 0, math.sin(a) * r)))
		verts += [c + Vector((0, -depth, 0)), c + Vector((0, depth, 0))]
		faces = []
		for i in range(8):
			faces.append((i, (i + 1) % 8, 8))
			faces.append(((i + 1) % 8, i, 9))
		add(verts, faces, material, 8.0)

	star(0.090, 0.026, 0.020, math.pi / 4, "silver")
	star(0.124, 0.028, 0.030, 0.0, "gold")
	for y in (-1, 1):
		ball(c + Vector((0, y * 0.027, 0)), 0.020, "accent1", sub=2, facet=True)
		tube([c + Vector((0.027 * math.cos(TAU * i / 48), y * 0.022, 0.027 * math.sin(TAU * i / 48))) for i in range(48)],
			0.0036, "gold", closed=True, up=lambda p: (0, 1, 0))
	tube(circle(0.165, math.radians(24), math.radians(38)), 0.0042, "accent2", closed=True)
	# Le mât porte l'anneau par en dessous, une flèche le couronne.
	lathe([(0.012, z0 + 0.222), (0.016, c.z - 0.143), (0.008, c.z - 0.122)], "gold")
	lathe([(0.007, c.z + 0.148), (0.011, c.z + 0.160), (0.002, c.z + 0.185), (0, c.z + 0.190)], "gold", n=24)


# ---------------------------------------------------------------- Trophée des nations
def nations():
	z0 = plinth(0.122, 0.105)
	lathe([(0, z0), (0.080, z0), (0.078, z0 + 0.010), (0.052, z0 + 0.022), (0, z0 + 0.024)], "gold", bevel=0.001)
	ring(0.066, z0 + 0.018, 0.005, "accent1")
	count = 12
	for k in range(count):
		a = TAU * k / count - math.pi / 2
		tall = k % 2 == 0
		material = "gold" if tall else "silver"
		if tall:
			path = bezier(polar(0.052, a, z0 + 0.018), polar(-0.004, a + 0.35, z0 + 0.150),
						polar(0.085, a + 0.75, z0 + 0.330), polar(0.128, a + 0.95, z0 + 0.470), 48)
		else:
			path = bezier(polar(0.058, a, z0 + 0.018), polar(0.008, a + 0.30, z0 + 0.120),
						polar(0.068, a + 0.60, z0 + 0.250), polar(0.104, a + 0.75, z0 + 0.335), 48)

		# Lame en feuille : fine au pied, large aux deux tiers, pointue au bout.
		def width(t, tall=tall):
			return 0.004 + (0.022 if tall else 0.016) * math.sin(math.pi * t**1.4) * (1 - t * 0.2)

		tube(path, width, material, sides=12, flat=0.20, up=lambda p: (p.x, p.y, 0), sharp=60)
		rib = [p + Vector((p.x, p.y, 0)).normalized() * (width(i / 48) * 0.20 + 0.0008) for i, p in enumerate(path)]
		tube(rib[3:44], lambda t: 0.0008 + 0.0026 * math.sin(math.pi * t), "accent1" if tall else "accent2", sides=6)
		ball(path[-1], 0.0085 if tall else 0.0065, material, sub=3)
	# Cristal taillé porté par une aiguille au cœur de la corolle.
	lathe([(0.020, z0 + 0.022), (0.009, z0 + 0.060), (0.005, z0 + 0.230), (0.016, z0 + 0.262), (0, z0 + 0.268)], "gold")
	core = z0 + 0.335
	lathe([(0, core - 0.075), (0.052, core - 0.012), (0.058, core + 0.006), (0.040, core + 0.052), (0, core + 0.076)],
		"crystal", n=10, sharp=12)
	ring(0.059, core - 0.002, 0.0038, "gold")


TROPHIES = {"val1": val1, "val2": val2, "kel1": kel1, "sol1": sol1, "cup": cup,
			"continental": continental, "nations": nations}


def build(name):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	parts.clear()
	TROPHIES[name]()
	# Un seul maillage, une surface par matériau : peu d'appels de dessin.
	bpy.ops.object.select_all(action="DESELECT")
	for ob in parts:
		ob.select_set(True)
	bpy.context.view_layer.objects.active = parts[0]
	bpy.ops.object.join()
	ob = bpy.context.view_layer.objects.active
	ob.name = ob.data.name = name
	zs = [v.co.z for v in ob.data.vertices]
	tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
	os.makedirs(OUT, exist_ok=True)
	bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), export_format="GLB",
							use_selection=True, export_apply=True, export_texcoords=False)
	print("TROPHY %-12s hauteur %.3f..%.3f m, %d triangles, %d surfaces"
		% (name, min(zs), max(zs), tris, len(ob.data.materials)))


args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
for name in args or list(TROPHIES):
	build(name)

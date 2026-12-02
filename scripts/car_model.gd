class_name CarModel
extends RefCounted
## Procedural 80s Japanese vehicles. Each kind is a lofted side profile (lower body + glasshouse)
## with framed glass panels, dark wheel arches, flush wheels with chrome rims, ribbed tail lamps and
## chrome/rubber bumpers. All face -Z.
## kinds: 0 hero coupe, 1 sedan, 2 taxi, 3 minivan, 4 box truck

enum Kind { COUPE, SEDAN, TAXI, VAN, TRUCK }

static var _mats := {}


static func spec(kind: int) -> Dictionary:
	match kind:
		Kind.COUPE:
			return {
				"body": [Vector2(-2.3, 0.30), Vector2(-2.36, 0.41), Vector2(-2.37, 0.55), Vector2(-2.27, 0.61), Vector2(-0.98, 0.86),
					Vector2(1.55, 0.93), Vector2(2.28, 0.93), Vector2(2.34, 0.80), Vector2(2.31, 0.30)],
				"house": [Vector2(-0.98, 0.86), Vector2(-0.12, 1.27), Vector2(0.5, 1.28), Vector2(1.98, 0.935)],
				"hw": 0.87, "hw_top": 0.64, "wheel_z": [-1.42, 1.36], "wr": 0.335,
				"side_windows": [[Vector2(-0.84, 0.9), Vector2(-0.14, 1.225), Vector2(0.15, 1.235), Vector2(0.15, 0.9)],
					[Vector2(0.25, 0.9), Vector2(0.25, 1.235), Vector2(0.48, 1.24), Vector2(1.5, 0.98), Vector2(1.5, 0.93)]],
				"lamp_y": [0.6, 0.79], "rear_z": 2.335, "front_z": -2.37, "head_y": [0.5, 0.64], "rr": 0.05, "rf": 0.2,
			}
		Kind.SEDAN, Kind.TAXI:
			return {
				"body": [Vector2(-2.3, 0.30), Vector2(-2.34, 0.6), Vector2(-2.26, 0.74), Vector2(-0.95, 0.88),
					Vector2(1.5, 0.92), Vector2(2.25, 0.92), Vector2(2.3, 0.8), Vector2(2.28, 0.30)],
				"house": [Vector2(-0.95, 0.88), Vector2(-0.3, 1.38), Vector2(0.95, 1.4), Vector2(1.5, 0.92)],
				"hw": 0.85, "hw_top": 0.68, "wheel_z": [-1.38, 1.38], "wr": 0.3,
				"side_windows": [[Vector2(-0.82, 0.93), Vector2(-0.3, 1.33), Vector2(0.2, 1.34), Vector2(0.2, 0.93)],
					[Vector2(0.3, 0.93), Vector2(0.3, 1.34), Vector2(0.9, 1.35), Vector2(1.32, 0.95)]],
				"lamp_y": [0.62, 0.8], "rear_z": 2.31, "front_z": -2.35, "head_y": [0.55, 0.7],
			}
		Kind.VAN:
			return {
				"body": [Vector2(-2.15, 0.32), Vector2(-2.22, 0.7), Vector2(-2.0, 0.98), Vector2(2.25, 0.98),
					Vector2(2.28, 0.32)],
				"house": [Vector2(-2.0, 0.98), Vector2(-1.2, 1.85), Vector2(2.22, 1.88), Vector2(2.25, 0.98)],
				"hw": 0.86, "hw_top": 0.8, "wheel_z": [-1.35, 1.45], "wr": 0.31,
				"side_windows": [[Vector2(-1.75, 1.02), Vector2(-1.15, 1.75), Vector2(-0.5, 1.76), Vector2(-0.5, 1.02)],
					[Vector2(-0.4, 1.05), Vector2(-0.4, 1.76), Vector2(0.9, 1.77), Vector2(0.9, 1.05)],
					[Vector2(1.0, 1.05), Vector2(1.0, 1.77), Vector2(2.0, 1.78), Vector2(2.0, 1.05)]],
				"lamp_y": [0.62, 0.95], "rear_z": 2.29, "front_z": -2.23, "head_y": [0.58, 0.72],
			}
		_:
			return {
				"body": [Vector2(-3.3, 0.4), Vector2(-3.34, 0.85), Vector2(3.3, 0.85), Vector2(3.32, 0.4)],
				"house": [Vector2(-3.3, 0.85), Vector2(-3.1, 2.15), Vector2(-1.8, 2.2), Vector2(-1.8, 0.85)],
				"cargo": [Vector2(-1.65, 0.85), Vector2(-1.65, 3.0), Vector2(3.3, 3.0), Vector2(3.3, 0.85)],
				"hw": 1.05, "hw_top": 1.0, "wheel_z": [-2.4, 2.1], "wr": 0.42,
				"side_windows": [[Vector2(-3.12, 1.35), Vector2(-3.05, 2.0), Vector2(-2.1, 2.02), Vector2(-2.1, 1.35)]],
				"lamp_y": [0.5, 0.75], "rear_z": 3.34, "front_z": -3.36, "head_y": [0.55, 0.72],
			}


static func _mat(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m: Material
	match key:
		"glass":
			var g = ShaderMaterial.new()
			g.shader = load("res://scripts/glass.gdshader")
			m = g
		"chrome":
			m = Highway.toon(Color(0.78, 0.84, 1.0), 0.12, 0.9)
		"trim":
			m = Highway.glow(Color(0.5, 0.6, 0.9), 0.55)
		"black":
			m = Highway.toon(Color(0.015, 0.015, 0.025), 0.8)
		"arch":
			m = Highway.glow(Color(0.004, 0.004, 0.01), 0.0)
		"dish":
			m = Highway.toon(Color(0.42, 0.46, 0.56), 0.3, 0.8)
		"tire":
			m = Highway.toon(Color(0.015, 0.015, 0.02), 0.9)
		"tail":
			m = Highway.glow(Color(1.0, 0.035, 0.03), 5.0)
		"tail2":
			m = Highway.glow(Color(0.85, 0.02, 0.03), 2.6)
		"tail_dim":
			m = Highway.glow(Color(0.35, 0.02, 0.03), 0.7)
		"reverse":
			m = Highway.glow(Color(0.7, 0.72, 0.75), 0.25)
		"amber":
			m = Highway.glow(Color(1.0, 0.45, 0.05), 1.2)
		"head":
			m = Highway.glow(Color(1.0, 0.96, 0.86), 3.0)
		"plate":
			m = Highway.glow(Color(0.8, 0.85, 0.82), 0.22)
		"andon":
			m = Highway.glow(Color(1.0, 0.62, 0.2), 4.0)
		"halo_red":
			m = Highway.make_halo_mat(1.0, 0.85, 0.0, 0.05)
		"streak_red":
			var st = Highway.make_halo_mat(0.5, 0.45, 0.0, 0.05)
			st.set_shader_parameter("stretch", 7.0)
			m = st
		"halo_white":
			m = Highway.make_halo_mat(0.3, 0.3, 0.0, 0.02)
		"floor_red":
			var f = ShaderMaterial.new()
			f.shader = load("res://scripts/floor_glow.gdshader")
			f.set_shader_parameter("col", Color(1.0, 0.05, 0.02))
			f.set_shader_parameter("intensity", 0.3)
			m = f
		"shadow":
			var sh = ShaderMaterial.new()
			sh.shader = load("res://scripts/contact_shadow.gdshader")
			m = sh
		"floor_white":
			var f2 = ShaderMaterial.new()
			f2.shader = load("res://scripts/floor_glow.gdshader")
			f2.set_shader_parameter("col", Color(0.9, 0.92, 1.0))
			f2.set_shader_parameter("intensity", 0.15)
			m = f2
	_mats[key] = m
	return m


static func body_mat(col: Color) -> Material:
	var key = "body_%s" % col.to_html()
	if _mats.has(key):
		return _mats[key]
	var m = ShaderMaterial.new()
	m.shader = load("res://scripts/car_paint.gdshader")
	m.set_shader_parameter("col", col)
	_mats[key] = m
	return m


static func _hwy(y: float, y0: float, y1: float, hb: float, ht: float) -> float:
	var t = 0.0 if y1 - y0 < 1e-4 else clamp((y - y0) / (y1 - y0), 0.0, 1.0)
	return lerp(hb, ht, t)


## Loft a closed side profile (z, y) across the width; the half width tapers from hb to ht with height.
static func _loft(prof: Array, hb: float, ht: float, mat: Material) -> MeshInstance3D:
	var ys = prof.map(func(v): return v.y)
	var y0 = ys.min()
	var y1 = ys.max()
	var vl = []
	var vr = []
	for v in prof:
		var h = _hwy(v.y, y0, y1, hb, ht)
		vl.append(Vector3(-h, v.y, v.x))
		vr.append(Vector3(h, v.y, v.x))
	var center = Vector3.ZERO
	for v in vl + vr:
		center += v
	center /= float(vl.size() * 2)
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tris = Geometry2D.triangulate_polygon(PackedVector2Array(prof))
	for side in [vl, vr]:
		for k in range(0, tris.size(), 3):
			_tri(st, side[tris[k]], side[tris[k + 1]], side[tris[k + 2]], center)
	var n = prof.size()
	for k in range(n):
		_tri(st, vl[k], vl[(k + 1) % n], vr[(k + 1) % n], center)
		_tri(st, vl[k], vr[(k + 1) % n], vr[k], center)
	var mi = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, center: Vector3) -> void:
	var nrm = (b - a).cross(c - a).normalized()
	if nrm == Vector3.ZERO:
		return
	if nrm.dot((a + b + c) / 3.0 - center) < 0.0:
		nrm = -nrm
		var t = b
		b = c
		c = t
	st.set_normal(nrm)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)


static func _poly(st: SurfaceTool, pts: Array, nrm: Vector3) -> void:
	# convex polygon fan (materials using it are double sided)
	for k in range(1, pts.size() - 1):
		st.set_normal(nrm)
		st.add_vertex(pts[0])
		st.add_vertex(pts[k])
		st.add_vertex(pts[k + 1])


static func _box(parent: Node3D, mat: Material, size: Vector3, pos: Vector3) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


static func _halo(parent: Node3D, key: String, pos: Vector3, col: Color) -> void:
	var mi = MeshInstance3D.new()
	var q = QuadMesh.new()
	var arr = q.get_mesh_arrays()
	var cols = PackedColorArray()
	for i in range(arr[Mesh.ARRAY_VERTEX].size()):
		cols.append(col)
	arr[Mesh.ARRAY_COLOR] = cols
	var am = ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mi.mesh = am
	mi.material_override = _mat(key)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	parent.add_child(mi)


static func _floor_glow(parent: Node3D, key: String, pos: Vector3, size: Vector2, yaw := 0.0) -> void:
	var mi = MeshInstance3D.new()
	var q = PlaneMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = _mat(key)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation.y = yaw
	parent.add_child(mi)


static func build(col: Color, kind := Kind.COUPE, hero := false) -> Node3D:
	var sp = spec(kind)
	var root = Node3D.new()
	var body = Node3D.new()
	body.name = "body"
	root.add_child(body)
	var bm = body_mat(col)
	var hw: float = sp.hw
	var house: Array = sp.house
	var sculpt = kind != Kind.TRUCK
	var shp = null
	if sculpt:
		shp = CarSculpt.make_shape(sp)
		var bmi = MeshInstance3D.new()
		bmi.mesh = CarSculpt.body_mesh(shp)
		bmi.material_override = bm
		body.add_child(bmi)
		var gmi = MeshInstance3D.new()
		gmi.mesh = CarSculpt.glass_mesh(shp, sp.side_windows)
		gmi.material_override = _mat("glass")
		body.add_child(gmi)
		# door mirrors at the base of the A-pillars
		var hz = house[0].x + 0.22
		var g = shp.gh(hz)
		for sx in [-1.0, 1.0]:
			_box(body, bm, Vector3(0.1, 0.09, 0.15), Vector3(sx * (g[2] + 0.09), g[0] + 0.1, hz))
			_box(body, _mat("black"), Vector3(0.06, 0.03, 0.05), Vector3(sx * (g[2] + 0.03), g[0] + 0.06, hz + 0.02))
	else:
		body.add_child(_loft(sp.body, hw, hw - 0.02, bm))
		body.add_child(_loft(house, hw - 0.05, sp.hw_top, bm))
	if sp.has("cargo"):
		body.add_child(_loft(sp.cargo, hw + 0.08, hw + 0.08, Highway.toon(Color(0.3, 0.33, 0.4), 0.8)))
		# livery stripes and a dark roller-door frame so the box isn't a blank slab
		for yy in [[1.35, 0.16, Color(0.75, 0.12, 0.1)], [1.58, 0.06, Color(0.9, 0.6, 0.15)]]:
			_box(body, Highway.toon(yy[2], 0.7), Vector3(hw * 2.0 + 0.2, yy[1], 4.7), Vector3(0, yy[0], 0.83))
		_box(body, _mat("black"), Vector3(hw * 2.0 + 0.1, 2.0, 0.04), Vector3(0, 1.95, 3.32))
		_box(body, Highway.toon(Color(0.35, 0.38, 0.45), 0.8), Vector3(hw * 2.0 - 0.15, 1.85, 0.05), Vector3(0, 1.95, 3.33))
	if not sculpt:
		var hy0 = house.map(func(v): return v.y).min()
		var hy1 = house.map(func(v): return v.y).max()
		var gst = SurfaceTool.new()
		gst.begin(Mesh.PRIMITIVE_TRIANGLES)
		for sx in [-1.0, 1.0]:
			for win in sp.side_windows:
				var pts = []
				for v in win:
					var h = _hwy(v.y, hy0, hy1, hw - 0.05, sp.hw_top) + 0.006
					pts.append(Vector3(sx * h, v.y, v.x))
				_poly(gst, pts, Vector3(sx, 0.15, 0))
		_poly(gst, [Vector3(-0.85, 1.35, -3.32), Vector3(0.85, 1.35, -3.32), Vector3(0.82, 2.0, -3.18), Vector3(-0.82, 2.0, -3.18)], Vector3(0, 0.2, -1).normalized())
		var gmi2 = MeshInstance3D.new()
		gmi2.mesh = gst.commit()
		gmi2.material_override = _mat("glass")
		body.add_child(gmi2)
	# --- trim: rocker, side moulding
	var L: float = sp.rear_z
	var F: float = sp.front_z
	_box(body, _mat("black"), Vector3(hw * 2.0 + 0.012, 0.12, (L - F) * 0.8), Vector3(0, 0.37, (L + F) * 0.5))
	_box(body, _mat("trim"), Vector3(hw * 2.0 + 0.03, 0.026, (L - F) * 0.84), Vector3(0, 0.6 if kind != Kind.TRUCK else 0.7, (L + F) * 0.5))
	# --- rear: ribbed lamp clusters, plate, bumper
	var ly: Array = sp.lamp_y
	var lh = ly[1] - ly[0]
	var lc = (ly[0] + ly[1]) * 0.5
	var lw = hw * 0.66 if kind != Kind.TRUCK else 0.35
	for sx in [-1.0, 1.0]:
		var x_out = sx * (hw - lw * 0.5 - 0.075)
		_box(body, _mat("tail"), Vector3(lw * 0.58, lh, 0.05), Vector3(x_out + sx * lw * 0.2, lc, L))
		_box(body, _mat("tail2"), Vector3(lw * 0.3, lh, 0.05), Vector3(x_out - sx * lw * 0.24, lc, L))
		_box(body, _mat("reverse"), Vector3(lw * 0.12, lh, 0.05), Vector3(x_out - sx * lw * 0.45, lc, L))
		for rib in [0.33, 0.66]:
			_box(body, _mat("black"), Vector3(lw + 0.02, 0.012, 0.06), Vector3(x_out, ly[0] + lh * rib, L + 0.002))
		_halo(body, "halo_red", Vector3(x_out + sx * lw * 0.15, lc, L + 0.08), Color(1.0, 0.08, 0.05, 1.0 if hero else 1.15))
	if kind != Kind.TRUCK:
		_box(body, _mat("black"), Vector3(hw * 2.0 - 0.2, lh + 0.05, 0.04), Vector3(0, lc, L - 0.012))
		_box(body, _mat("black"), Vector3(0.5, 0.17, 0.03), Vector3(0, ly[0] - 0.1, L - 0.005))
		_box(body, _mat("plate"), Vector3(0.4, 0.12, 0.02), Vector3(0, ly[0] - 0.1, L + 0.008))
	else:
		_box(body, _mat("plate"), Vector3(0.4, 0.15, 0.03), Vector3(0, 0.58, L + 0.01))
	# urethane bumpers: black, inset at the corners, a fine chrome strip
	var bwr = hw * 2.0 - 0.1 if kind != Kind.TRUCK else hw * 2.0 + 0.04
	_box(body, _mat("black"), Vector3(bwr, 0.14, 0.14), Vector3(0, 0.4, L - 0.02))
	_box(body, _mat("chrome"), Vector3(bwr - 0.04, 0.018, 0.02), Vector3(0, 0.44, L + 0.055))
	# --- front: headlamps with amber corners, slatted grille, bumper
	var hy: Array = sp.head_y
	var hc = (hy[0] + hy[1]) * 0.5
	var hh = hy[1] - hy[0]
	if kind == Kind.COUPE:
		# slim fixed lamps set into a black nose band, amber corners, closed-pod shut lines on the bonnet
		var nw = (hw - 0.21) * 2.0
		_box(body, _mat("black"), Vector3(nw, 0.1, 0.012), Vector3(0, 0.485, F - 0.008))
		for sx in [-1.0, 1.0]:
			_box(body, _mat("head"), Vector3(0.3, 0.05, 0.01), Vector3(sx * (hw - 0.45), 0.488, F - 0.016))
			_box(body, _mat("amber"), Vector3(0.07, 0.05, 0.01), Vector3(sx * (hw - 0.26), 0.488, F - 0.016))
			_halo(body, "halo_white", Vector3(sx * (hw - 0.45), 0.49, F - 0.1), Color(1.0, 0.95, 0.85, 0.35))
	else:
		for sx in [-1.0, 1.0]:
			_box(body, _mat("head"), Vector3(0.38, hh, 0.04), Vector3(sx * (hw - 0.32), hc, F))
			_box(body, _mat("amber"), Vector3(0.1, hh, 0.05), Vector3(sx * (hw - 0.06), hc, F + 0.03))
			_halo(body, "halo_white", Vector3(sx * (hw - 0.32), hc, F - 0.08), Color(1.0, 0.95, 0.85, 1.0))
		for k in range(3):
			_box(body, _mat("black"), Vector3(hw * 2.0 - 0.95, hh * 0.18, 0.04), Vector3(0, hy[0] + hh * (0.2 + 0.3 * k), F))
	var bwf = hw * 2.0 - 0.14 if kind != Kind.TRUCK else hw * 2.0 + 0.04
	_box(body, _mat("black"), Vector3(bwf, 0.14, 0.12), Vector3(0, 0.39, F + 0.05))
	_box(body, _mat("chrome"), Vector3(bwf - 0.04, 0.018, 0.02), Vector3(0, 0.44, F - 0.015))
	if kind == Kind.TAXI:
		_box(body, _mat("andon"), Vector3(0.32, 0.12, 0.18), Vector3(0, 1.46, 0.3))
	if kind == Kind.COUPE:
		_box(body, bm, Vector3(hw * 2.0 - 0.1, 0.035, 0.22), Vector3(0, 0.96, 2.2))
	# --- wheels: flush tyres, chrome rims with dark spokes, dark arches behind
	var wheels = Node3D.new()
	wheels.name = "wheels"
	root.add_child(wheels)
	var wr: float = sp.wr
	var ast = SurfaceTool.new()
	ast.begin(Mesh.PRIMITIVE_TRIANGLES)
	for wz in sp.wheel_z:
		for sx in [-1.0, 1.0]:
			var c = Vector3(sx * (hw + 0.014), wr, wz)
			var ar = wr + 0.09
			for k in range(16):
				var a0 = PI * float(k) / 16.0
				var a1 = PI * float(k + 1) / 16.0
				_poly(ast, [c, c + Vector3(0, sin(a0), cos(a0)) * ar, c + Vector3(0, sin(a1), cos(a1)) * ar], Vector3(sx, 0, 0))
			var hub = Node3D.new()
			hub.position = Vector3(sx * (hw - 0.09), wr, wz)
			var spin = Node3D.new()
			hub.add_child(spin)
			var w = MeshInstance3D.new()
			var cm = CylinderMesh.new()
			cm.top_radius = wr
			cm.bottom_radius = wr
			cm.height = 0.2
			cm.radial_segments = 28
			w.mesh = cm
			w.material_override = _mat("tire")
			w.rotation = Vector3(0, 0, PI * 0.5)
			spin.add_child(w)
			var rim = MeshInstance3D.new()
			var rc = CylinderMesh.new()
			rc.top_radius = wr * 0.7
			rc.bottom_radius = wr * 0.7
			rc.height = 0.205
			rc.radial_segments = 20
			rim.mesh = rc
			rim.material_override = _mat("chrome")
			rim.rotation = Vector3(0, 0, PI * 0.5)
			spin.add_child(rim)
			var dish = MeshInstance3D.new()
			var dc = CylinderMesh.new()
			dc.top_radius = wr * 0.6
			dc.bottom_radius = wr * 0.6
			dc.height = 0.21
			dc.radial_segments = 20
			dish.mesh = dc
			dish.material_override = _mat("dish")
			dish.rotation = Vector3(0, 0, PI * 0.5)
			spin.add_child(dish)
			var cap = MeshInstance3D.new()
			var cc = CylinderMesh.new()
			cc.top_radius = wr * 0.14
			cc.bottom_radius = wr * 0.14
			cc.height = 0.215
			cc.radial_segments = 12
			cap.mesh = cc
			cap.material_override = _mat("chrome")
			cap.rotation = Vector3(0, 0, PI * 0.5)
			spin.add_child(cap)
			for k in range(8):
				var ang = TAU * k / 8.0
				var bl = MeshInstance3D.new()
				var bb = BoxMesh.new()
				bb.size = Vector3(0.01, 0.022, wr * 0.34)
				bl.mesh = bb
				bl.material_override = _mat("chrome")
				bl.position = Vector3(sx * 0.106, sin(ang), cos(ang)) * Vector3(1, wr * 0.32, wr * 0.32)
				bl.rotation.x = -ang + 0.35
				spin.add_child(bl)
			wheels.add_child(hub)
	var ami = MeshInstance3D.new()
	ami.mesh = ast.commit()
	ami.material_override = _mat("arch")
	ami.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ami)
	# light spilling onto the asphalt behind (red) and ahead (white)
	for sx in [-1.0, 1.0]:
		_floor_glow(root, "floor_red", Vector3(sx * (hw - lw * 0.5) * 0.85, 0.035, L - 0.35 + 1.3), Vector2(1.3, 2.6))
	_floor_glow(root, "shadow", Vector3(0, 0.025, (L + F) * 0.5), Vector2(hw * 2.0 + 0.5, (L - F) + 0.5))
	if hero:
		_floor_glow(root, "floor_white", Vector3(0, 0.03, F - 0.1 - 7.0), Vector2(3.4, 14.0), PI)
		var spot = SpotLight3D.new()
		spot.position = Vector3(0, 0.75, F - 0.1)
		spot.rotation = Vector3(-0.09, 0, 0)
		spot.light_color = Color(1.0, 0.95, 0.85)
		spot.light_energy = 2.6
		spot.spot_range = 70.0
		spot.spot_angle = 30.0
		spot.spot_attenuation = 1.2
		root.add_child(spot)
	return root

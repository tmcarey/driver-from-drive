class_name CarSculpt
extends RefCounted
## Sculpted car bodies. Instead of extruding a side profile, the body is lofted through
## cross-sections taken every few cm along the car: rounded plan-view corners, a tucked sill, a
## slight flank bulge, a crisp shoulder crease and a crowned deck. The glasshouse is a second loft
## with tumblehome (it leans in toward the roof). Glass is laid onto those surfaces so it conforms.
## Profiles come from CarModel.spec: "body" (closed side polygon) and "house" (belt -> roof -> belt).

const DZ := 0.035


static func envelope(poly: Array, z: float) -> Vector2:
	var lo = INF
	var hi = -INF
	var n = poly.size()
	for k in range(n):
		var a: Vector2 = poly[k]
		var b: Vector2 = poly[(k + 1) % n]
		if (z - a.x) * (z - b.x) <= 0.0 and abs(b.x - a.x) > 1e-6:
			var y = lerp(a.y, b.y, (z - a.x) / (b.x - a.x))
			lo = min(lo, y)
			hi = max(hi, y)
	return Vector2(lo, hi)


static func _poly_y(line: Array, z: float) -> float:
	if z <= line[0].x:
		return line[0].y
	for k in range(line.size() - 1):
		var a: Vector2 = line[k]
		var b: Vector2 = line[k + 1]
		if z <= b.x:
			return lerp(a.y, b.y, (z - a.x) / max(b.x - a.x, 1e-6))
	return line[line.size() - 1].y


## Roof height, softened so the windscreen header and the fastback break read as curves.
static func roof(house: Array, z: float) -> float:
	var acc = 0.0
	var wsum = 0.0
	for k in range(-4, 5):
		var w = 1.0 - abs(k) / 5.0
		acc += _poly_y(house, clamp(z + k * 0.04, house[0].x, house[house.size() - 1].x)) * w
		wsum += w
	return acc / wsum


class Shape:
	var poly: Array
	var house: Array
	var F: float
	var L: float
	var hw: float
	var hw_top: float
	var rf: float
	var rr: float

	func plan(z: float) -> float:
		var r = 0.0
		var d = 0.0
		if z - F < rf:
			r = rf
			d = rf - (z - F)
		elif L - z < rr:
			r = rr
			d = rr - (L - z)
		var w = hw * (1.0 - 0.018 * pow((z - (F + L) * 0.5) / ((L - F) * 0.5), 2.0))
		if r > 0.0:
			w -= r - sqrt(max(r * r - d * d, 0.0))
		return w

	func deck(z: float) -> Vector2:
		return CarSculpt.envelope(poly, z)

	## glasshouse frame at z: belt y, roof y, half width at belt, at roof, roof-edge radius
	func gh(z: float) -> Array:
		var w = plan(z)
		var yb = deck(z).y - 0.012
		var yt = max(CarSculpt.roof(house, z), yb)
		var h = yt - yb
		var wb = w - 0.07
		var wt = hw_top * w / hw
		var rr_ = min(0.055, h * 0.4)
		return [yb, yt, wb, wt, rr_, h]

	func gx(z: float, y: float) -> float:
		var g = gh(z)
		var t = clamp((y - g[0]) / max(g[1] - g[4] - g[0], 1e-4), 0.0, 1.0)
		return lerp(g[2], g[3], t)


static func make_shape(sp: Dictionary) -> Shape:
	var s = Shape.new()
	s.poly = sp.body
	s.house = sp.house
	var zs = sp.body.map(func(v): return v.x)
	s.F = zs.min()
	s.L = zs.max()
	s.hw = sp.hw
	s.hw_top = sp.hw_top
	s.rf = sp.get("rf", 0.22)
	s.rr = sp.get("rr", 0.1)
	return s


## Right-half section of the lower body, bottom centre -> top centre. Repeated points are creases.
static func _body_half(w: float, ys: float, yd: float) -> Array:
	var hg = max(yd - ys, 0.001)
	var sh = yd - min(0.075, hg * 0.24)
	return [Vector2(0.0, ys), Vector2(w - 0.09, ys), Vector2(w - 0.03, ys + min(0.05, hg * 0.2)),
		Vector2(w - 0.004, ys + hg * 0.38), Vector2(w + 0.004, ys + hg * 0.64), Vector2(w, sh), Vector2(w, sh),
		Vector2(w - 0.04, yd - 0.004), Vector2(w * 0.55, yd + 0.012), Vector2(0.0, yd + 0.016)]


static func _gh_half(g: Array) -> Array:
	var yb: float = g[0]
	var yt: float = g[1]
	var wb: float = g[2]
	var wt: float = g[3]
	var rr: float = g[4]
	var cr = 0.016 * clamp(g[5] / 0.2, 0.0, 1.0)
	var ye = yt - rr
	return [Vector2(wb, yb), Vector2(lerp(wb, wt, 0.5), lerp(yb, ye, 0.5)), Vector2(wt, ye),
		Vector2(wt - rr * 0.65, yt - rr * 0.12), Vector2(wt * 0.55, yt + cr * 0.8), Vector2(0.0, yt + cr)]


static func _ring(half: Array) -> Array:
	# full ring: right half bottom->top, then the left half top->bottom (mirror, skipping centre)
	var out = half.duplicate()
	for k in range(half.size() - 2, -1, -1):
		out.append(Vector2(-half[k].x, half[k].y))
	return out


static func _grid_mesh(st: SurfaceTool, rows: Array, zs: Array, center_y: float) -> void:
	# rows[i] = ring of Vector2 at zs[i]; per-vertex normals from finite differences, creases where
	# a ring repeats a point (the duplicate gets one-sided differences)
	var n = rows.size()
	var m = rows[0].size()
	var P = []
	for i in range(n):
		var r = []
		for j in range(m):
			r.append(Vector3(rows[i][j].x, rows[i][j].y, zs[i]))
		P.append(r)
	var N = []
	for i in range(n):
		var r = []
		for j in range(m):
			var p: Vector3 = P[i][j]
			var du_f = P[i][j + 1] - p if j + 1 < m else Vector3.ZERO
			var du_b = p - P[i][j - 1] if j > 0 else Vector3.ZERO
			var du: Vector3
			if du_f.length() < 1e-5:
				du = du_b
			elif du_b.length() < 1e-5:
				du = du_f
			else:
				du = du_f.normalized() + du_b.normalized()
			var dz_f = P[i + 1][j] - p if i + 1 < n else Vector3.ZERO
			var dz_b = p - P[i - 1][j] if i > 0 else Vector3.ZERO
			var dz = dz_f + dz_b
			if dz.length() < 1e-6:
				dz = Vector3(0, 0, 1)
			var nr = du.cross(dz).normalized()
			if nr == Vector3.ZERO:
				nr = Vector3(sign(p.x), 0.3, 0).normalized()
			if nr.dot(p - Vector3(0.0, center_y, p.z)) < 0.0:
				nr = -nr
			r.append(nr)
		N.append(r)
	for i in range(n - 1):
		for j in range(m - 1):
			var a = P[i][j]
			var b = P[i][j + 1]
			var c = P[i + 1][j + 1]
			var d = P[i + 1][j]
			if a.distance_to(b) < 1e-5 and d.distance_to(c) < 1e-5:
				continue
			var na = N[i][j]
			var nb = N[i][j + 1]
			var nc = N[i + 1][j + 1]
			var nd = N[i + 1][j]
			emit(st, a, b, c, na, nb, nc)
			emit(st, a, c, d, na, nc, nd)


## Godot front faces wind clockwise: emit so that cross(v1-v0, v2-v0) points against the normal.
static func emit(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	if (b - a).cross(c - a).dot(na + nb + nc) > 0.0:
		var t = b
		b = c
		c = t
		var tn = nb
		nb = nc
		nc = tn
	st.set_normal(na)
	st.add_vertex(a)
	st.set_normal(nb)
	st.add_vertex(b)
	st.set_normal(nc)
	st.add_vertex(c)


static func _cap(st: SurfaceTool, ring: Array, z: float, nz: float) -> void:
	var c = Vector2.ZERO
	for v in ring:
		c += v
	c /= float(ring.size())
	for k in range(ring.size() - 1):
		var a = Vector3(ring[k].x, ring[k].y, z)
		var b = Vector3(ring[k + 1].x, ring[k + 1].y, z)
		var cc = Vector3(c.x, c.y, z)
		var nn = Vector3(0, 0, nz)
		emit(st, a, b, cc, nn, nn, nn)


static func body_mesh(s: Shape) -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zs = []
	var n = int(ceil((s.L - s.F - 0.01) / DZ))
	for i in range(n + 1):
		zs.append(lerp(s.F + 0.005, s.L - 0.005, float(i) / n))
	var rows = []
	var cy = 0.0
	for z in zs:
		var e = s.deck(z)
		rows.append(_ring(_body_half(s.plan(z), e.x, e.y)))
		cy += (e.x + e.y) * 0.5
	cy /= zs.size()
	_grid_mesh(st, rows, zs, cy)
	_cap(st, rows[0], zs[0], -1.0)
	_cap(st, rows[rows.size() - 1], zs[zs.size() - 1], 1.0)
	# glasshouse
	var hz0 = s.house[0].x
	var hz1 = s.house[s.house.size() - 1].x
	var gz = []
	var gn = int(ceil((hz1 - hz0) / DZ))
	for i in range(gn + 1):
		gz.append(lerp(hz0, hz1, float(i) / gn))
	var grows = []
	for z in gz:
		grows.append(_ring(_gh_half(s.gh(z))))
	_grid_mesh(st, grows, gz, s.deck(0.0).y)
	return st.commit()


## Glass laid on the glasshouse: side windows (polygons in z/y), windscreen and rear glass.
static func glass_mesh(s: Shape, side_windows: Array, rear_glass := true) -> ArrayMesh:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for win in side_windows:
		var tris = Geometry2D.triangulate_polygon(PackedVector2Array(win))
		for sx in [-1.0, 1.0]:
			for k in range(0, tris.size(), 3):
				_sub_tri(st, s, win[tris[k]], win[tris[k + 1]], win[tris[k + 2]], sx, 5)
	var h = s.house
	_top_glass(st, s, h[0].x + 0.05, h[1].x - 0.07, -1.0)
	if rear_glass:
		_top_glass(st, s, h[2].x + 0.1, h[3].x - 0.1, 1.0)
	return st.commit()


static func _side_pt(s: Shape, p: Vector2, sx: float) -> Vector3:
	return Vector3(sx * (s.gx(p.x, p.y) + 0.007), p.y, p.x)


static func _sub_tri(st: SurfaceTool, s: Shape, a: Vector2, b: Vector2, c: Vector2, sx: float, n: int) -> void:
	var pts = {}
	for i in range(n + 1):
		for j in range(n + 1 - i):
			var u = float(i) / n
			var v = float(j) / n
			pts[Vector2i(i, j)] = _side_pt(s, a + (b - a) * u + (c - a) * v, sx)
	var nrm = Vector3(sx, 0.25, 0).normalized()
	for i in range(n):
		for j in range(n - i):
			var tl = [[pts[Vector2i(i, j)], pts[Vector2i(i + 1, j)], pts[Vector2i(i, j + 1)]]]
			if i + j + 1 < n:
				tl.append([pts[Vector2i(i + 1, j)], pts[Vector2i(i + 1, j + 1)], pts[Vector2i(i, j + 1)]])
			for t in tl:
				var fn = (t[1] - t[0]).cross(t[2] - t[0])
				var o = [0, 1, 2] if fn.dot(nrm) < 0.0 else [0, 2, 1]
				for k in o:
					st.set_normal(nrm)
					st.add_vertex(t[k])


static func _top_y(g: Array, x: float) -> float:
	var half = _gh_half(g)
	x = abs(x)
	for k in range(half.size() - 1, 2, -1):
		var a: Vector2 = half[k]
		var b: Vector2 = half[k - 1]
		if x <= b.x:
			return lerp(a.y, b.y, (x - a.x) / max(b.x - a.x, 1e-5))
	return half[3].y


static func _top_glass(st: SurfaceTool, s: Shape, z0: float, z1: float, nz: float) -> void:
	var nzs = 14
	var nx = 10
	var grid = []
	for i in range(nzs + 1):
		var z = lerp(z0, z1, float(i) / nzs)
		var g = s.gh(z)
		var hx = (g[3] - g[4] * 0.65) - 0.06
		var row = []
		for j in range(nx + 1):
			var x = lerp(-hx, hx, float(j) / nx)
			row.append(Vector3(x, _top_y(g, x) + 0.01, z))
		grid.append(row)
	for i in range(nzs):
		for j in range(nx):
			var a = grid[i][j]
			var b = grid[i][j + 1]
			var c = grid[i + 1][j + 1]
			var d = grid[i + 1][j]
			var fn = (b - a).cross(d - a).normalized()
			if fn.y < 0.0:
				fn = -fn
			for t in [[a, b, c], [a, c, d]]:
				var f2 = (t[1] - t[0]).cross(t[2] - t[0])
				var o = [0, 1, 2] if f2.dot(fn) < 0.0 else [0, 2, 1]
				for k in o:
					st.set_normal(fn)
					st.add_vertex(t[k])

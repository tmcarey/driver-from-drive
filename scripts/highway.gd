class_name Highway
extends Node3D
## Endless elevated expressway. The main road is a turtle-generated centreline (sample every STEP m)
## with eased curvature and eased grades; it streams chunks of deck, parapets, pillars and lamps in
## front of the player and frees them behind. Satellite roads give the skyline its layered
## interchanges: "parallel" routes that run alongside at a distance, and "flyovers" that cross high
## above the main deck. Satellites are finite, fully generated when spawned, and purely visual.

const STEP := 4.0
const LANE_W := 3.7
const LANES := 3
const SHOULDER := 1.7
const HW := LANE_W * LANES * 0.5 + SHOULDER   # 7.25 m deck half width (to the parapet face)
const WALL_H := 1.05
const WALL_T := 0.32
const SLAB := 1.5
const CHUNK := 16                              # samples per chunk (64 m)
const LAMP_EVERY := 8                          # 32 m; left side offset by half
const H_MIN := 24.0
const H_MAX := 56.0
const FLY_H := 74.0
const GEN_AHEAD := 2600.0
const BUILD_AHEAD := 1900.0
const KEEP_BEHIND := 220.0
const GRID := 32.0
const UV_WRAP := 3072.0

class Road:
	var id := 0
	var kind := 0              # 0 main, 1 parallel, 2 flyover
	var pts := PackedVector3Array()
	var ths := PackedFloat32Array()
	var base := 0              # logical index of pts[0]
	var curv := 0.0
	var curv_target := 0.0
	var seg_left := 0.0
	var grade := 0.0
	var grade_target := 0.0
	var vseg_left := 0.0
	var h_lo := H_MIN
	var h_hi := H_MAX
	var heading0 := 0.0
	var side := 1.0            # parallel roads: which side of the main road they live on
	var gap := 300.0           # parallel roads: preferred lateral distance from the main road
	var chunks := {}
	var cars := []             # phantom traffic: [s, speed, dir]
	var mm: MultiMesh = null   # phantom traffic lights
	var finished := false
	func count() -> int:
		return base + pts.size()
	func end_s() -> float:
		return float(count() - 1) * STEP

var rng := RandomNumberGenerator.new()
var main: Road
var sats: Array = []
var grid := {}                 # Vector2i (absolute coords) -> Array of [road, logical idx]
var origin := Vector3.ZERO     # accumulated rebase offset (absolute = world + origin)
var _next_id := 0
var _next_sat_s := 900.0
var _sat_flip := 1.0
var _fly_n := 0
var _pending: Road = null
var last_chunk_frame := -100
var last_chunk_kind := 0
var _pending_len := 0.0
const SAT_BUDGET_US := 2500
const SIGN_NAMES = [["湾岸線", "BAYSHORE ROUTE"], ["都心環状", "INNER CIRCULAR"], ["出口 3km", "EXIT  3 km"],
	["芝浦", "SHIBAURA"], ["羽田", "HANEDA  AIRPORT"], ["横浜", "YOKOHAMA  24 km"], ["深夜", "MIDNIGHT  LINE"]]


## A Label3D carrying every sign string, for rendering once at startup so the font's glyph cache is
## filled before driving (otherwise each new sign generates its glyphs mid-drive: a visible hitch).
func glyph_warmer() -> Label3D:
	var txt = ""
	for nm in SIGN_NAMES:
		txt += nm[0] + " " + nm[1] + "\n"
	var lbl = Label3D.new()
	lbl.text = txt
	lbl.font_size = 96
	lbl.font = sign_font
	lbl.pixel_size = 0.0068
	lbl.shaded = false
	return lbl

var road_mat: ShaderMaterial
var wall_mat: StandardMaterial3D
var slab_mat: StandardMaterial3D
var pillar_mat: StandardMaterial3D
var fascia_mat: StandardMaterial3D
var lamp_mat: StandardMaterial3D
var pole_mat: StandardMaterial3D
var halo_mat: ShaderMaterial
var bead_mat: ShaderMaterial
var refl_mat: ShaderMaterial
var sign_mat: StandardMaterial3D
var unit_box: BoxMesh
var sign_font: SystemFont
var quad: QuadMesh


static func dir(th: float) -> Vector3:
	return Vector3(sin(th), 0.0, -cos(th))


static func rgt(th: float) -> Vector3:
	return Vector3(cos(th), 0.0, sin(th))


static func lane_lat(l: int) -> float:
	return (float(l) - (LANES - 1) * 0.5) * LANE_W


static func toon(col: Color, rough := 0.7, metal := 0.0) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	return m


static func glow(col: Color, energy: float) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	return m


static func make_halo_mat(size: float, intensity: float, min_k: float, pull := 1.5) -> ShaderMaterial:
	var m = ShaderMaterial.new()
	m.shader = load("res://scripts/halo.gdshader")
	m.set_shader_parameter("pull", pull)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("intensity", intensity)
	m.set_shader_parameter("min_k", min_k)
	return m


func init(seed_val: int) -> void:
	rng.seed = seed_val
	road_mat = ShaderMaterial.new()
	road_mat.shader = load("res://scripts/road.gdshader")
	wall_mat = toon(Color(0.36, 0.45, 0.64), 0.85)
	slab_mat = toon(Color(0.05, 0.065, 0.13), 0.9)
	slab_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wall_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pillar_mat = toon(Color(0.12, 0.15, 0.28), 0.9)
	fascia_mat = glow(Color(0.35, 0.75, 1.0), 2.4)
	fascia_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	lamp_mat = glow(Color(0.85, 0.93, 1.0), 3.5)
	pole_mat = toon(Color(0.42, 0.5, 0.66), 0.5, 0.4)
	halo_mat = make_halo_mat(1.25, 0.95, 0.0058, 0.25)
	halo_mat.set_shader_parameter("near_fade", 40.0)
	bead_mat = make_halo_mat(1.1, 1.6, 0.0062, 0.3)
	refl_mat = make_halo_mat(0.5, 0.9, 0.0016, 0.1)
	sign_mat = toon(Color(0.05, 0.32, 0.2), 0.6)
	sign_mat.emission_enabled = true
	sign_mat.emission = Color(0.05, 0.35, 0.22)
	sign_mat.emission_energy_multiplier = 0.35
	sign_font = SystemFont.new()
	sign_font.font_names = PackedStringArray(["Hiragino Sans", "Yu Gothic", "Meiryo", "MS Gothic", "Helvetica Neue", "Arial"])
	sign_font.font_weight = 600
	sign_font.multichannel_signed_distance_field = true
	sign_font.generate_mipmaps = true
	unit_box = BoxMesh.new()
	unit_box.size = Vector3.ONE
	quad = QuadMesh.new()
	quad.size = Vector2(1, 1)
	main = _new_road(0, Vector3(0, 40.0, 0), 0.0)
	main.heading0 = 0.0
	extend(main, GEN_AHEAD)


func _new_road(kind: int, start: Vector3, th: float) -> Road:
	var r = Road.new()
	r.id = _next_id
	_next_id += 1
	r.kind = kind
	r.pts.append(start)
	r.ths.append(th)
	r.heading0 = th
	_register(r, 0)
	return r


# ------------------------------------------------------------------ generation

func extend(r: Road, upto_s: float) -> void:
	var guard = 0
	while r.end_s() < upto_s and guard < 4000:
		_step(r)
		guard += 1


func _step(r: Road) -> void:
	if r.seg_left <= 0.0:
		_new_program(r)
	var n = r.pts.size()
	var th0: float = r.ths[n - 1]
	var p0: Vector3 = r.pts[n - 1]
	# keep the general direction so the road never loops back over itself
	var dev = wrapf(th0 - r.heading0, -PI, PI)
	var lim = 0.95 if r.kind == 0 else 1.1
	if abs(dev) > lim:
		r.curv_target = -sign(dev) * 0.0016
	if r.kind == 1:
		_steer_parallel(r, p0, th0)
	var rate = 0.000045 if r.kind == 0 else (0.00012 if r.kind == 2 else 0.00006)
	r.curv = move_toward(r.curv, r.curv_target, rate * STEP)
	var th = th0 + r.curv * STEP
	var pos = p0 + dir(th) * STEP
	pos.y = _next_height(r, p0.y)
	r.pts.append(pos)
	r.ths.append(th)
	r.seg_left -= STEP
	_register(r, r.count() - 1)


func _new_program(r: Road) -> void:
	r.seg_left = rng.randf_range(160.0, 520.0)
	if r.kind == 2:
		r.curv_target = (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(0.0012, 0.0026)
		return
	if rng.randf() < 0.28:
		r.curv_target = 0.0
	else:
		var radius = rng.randf_range(380.0, 1100.0)
		r.curv_target = (1.0 if rng.randf() < 0.5 else -1.0) / radius


func _steer_parallel(r: Road, p0: Vector3, th0: float) -> void:
	# hold a lateral band beside the main road (signed offset from the nearest main sample)
	var q = project(main, p0)
	if q.x < 0.0:
		return
	var off: float = q.y * r.side
	var mh = heading_at(main, q.x)
	var want: float
	if off < r.gap * 0.6:
		want = mh + r.side * 0.22
	elif off > r.gap * 1.5:
		want = mh - r.side * 0.15
	else:
		return
	r.curv_target = clamp(wrapf(want - th0, -PI, PI) * 0.005, -0.0011, 0.0011)


func _next_height(r: Road, y0: float) -> float:
	if r.kind == 2:
		return y0
	if r.vseg_left <= 0.0:
		r.vseg_left = rng.randf_range(150.0, 420.0)
		if rng.randf() < 0.3:
			r.grade_target = 0.0
		else:
			var sgn = 1.0 if rng.randf() < 0.5 else -1.0
			if y0 > r.h_hi - 12.0:
				sgn = -1.0
			elif y0 < r.h_lo + 12.0:
				sgn = 1.0
			r.grade_target = sgn * rng.randf_range(0.015, 0.05)
	r.grade = move_toward(r.grade, r.grade_target, 0.00035 * STEP)
	r.vseg_left -= STEP
	var y = y0 + r.grade * STEP
	if (y > r.h_hi - 6.0 and r.grade > 0.0) or (y < r.h_lo + 6.0 and r.grade < 0.0):
		r.grade_target = 0.0
		r.vseg_left = max(r.vseg_left, 50.0)
	return clamp(y, r.h_lo, r.h_hi)


# ------------------------------------------------------------------ spatial index

func _cell(p: Vector3) -> Vector2i:
	return Vector2i(floori((p.x + origin.x) / GRID), floori((p.z + origin.z) / GRID))


func _register(r: Road, li: int) -> void:
	var k = _cell(r.pts[li - r.base])
	if not grid.has(k):
		grid[k] = []
	grid[k].append([r, li])


func _unregister(r: Road, li: int) -> void:
	var k = _cell(r.pts[li - r.base])
	if grid.has(k):
		var a: Array = grid[k]
		for j in range(a.size() - 1, -1, -1):
			if a[j][0] == r and a[j][1] == li:
				a.remove_at(j)
		if a.is_empty():
			grid.erase(k)


## Every `every`-th road sample (any road) within a square of half-size `half` around world xz `c`,
## as xz points. One sweep over the grid; callers then measure distances against this short list.
func points_near(c: Vector2, half: float, every := 4) -> PackedVector2Array:
	var out = PackedVector2Array()
	var k0 = Vector2i(floori((c.x - half + origin.x) / GRID), floori((c.y - half + origin.z) / GRID))
	var k1 = Vector2i(floori((c.x + half + origin.x) / GRID), floori((c.y + half + origin.z) / GRID))
	for kx in range(k0.x, k1.x + 1):
		for kz in range(k0.y, k1.y + 1):
			var k = Vector2i(kx, kz)
			if not grid.has(k):
				continue
			for e in grid[k]:
				if e[1] % every != 0:
					continue
				var rr: Road = e[0]
				var i: int = e[1] - rr.base
				if i < 0 or i >= rr.pts.size():
					continue
				out.append(Vector2(rr.pts[i].x, rr.pts[i].z))
	return out


## Is any road deck within `rad` metres (horizontal) of world point p? Returns the highest deck
## height found nearby, or -INF.
func deck_near(p: Vector3, rad: float) -> float:
	var c = _cell(p)
	var reach = int(ceil(rad / GRID)) + 1
	var best = -INF
	var r2 = rad * rad
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var k = c + Vector2i(dx, dz)
			if not grid.has(k):
				continue
			for e in grid[k]:
				var rr: Road = e[0]
				var i: int = e[1] - rr.base
				if i < 0 or i >= rr.pts.size():
					continue
				var q: Vector3 = rr.pts[i]
				var d = Vector2(q.x - p.x, q.z - p.z)
				if d.length_squared() < r2:
					best = max(best, q.y)
	return best


## Nearest sample on road r to world point p, as Vector2(s, signed lateral). x < 0 if not found.
func project(r: Road, p: Vector3) -> Vector2:
	var c = _cell(p)
	var best = INF
	var bi = -1
	for dx in range(-3, 4):
		for dz in range(-3, 4):
			var k = c + Vector2i(dx, dz)
			if not grid.has(k):
				continue
			for e in grid[k]:
				if e[0] != r:
					continue
				var i: int = e[1] - r.base
				if i < 0 or i >= r.pts.size():
					continue
				var q: Vector3 = r.pts[i]
				var d = Vector2(q.x - p.x, q.z - p.z).length_squared()
				if d < best:
					best = d
					bi = i
	if bi < 0:
		# far away: brute force over a coarse stride
		for i in range(0, r.pts.size(), 8):
			var q: Vector3 = r.pts[i]
			var d = Vector2(q.x - p.x, q.z - p.z).length_squared()
			if d < best:
				best = d
				bi = i
		if bi < 0:
			return Vector2(-1, 0)
	var q2: Vector3 = r.pts[bi]
	var lat = (p - q2).dot(rgt(r.ths[bi]))
	return Vector2(float(bi + r.base) * STEP, lat)


# ------------------------------------------------------------------ sampling

func _fi(r: Road, s: float) -> Vector2:
	var f = s / STEP - float(r.base)
	var i = clampi(int(floor(f)), 0, r.pts.size() - 2)
	return Vector2(i, clamp(f - float(i), 0.0, 1.0))


func pos_at(r: Road, s: float, lat := 0.0) -> Vector3:
	var it = _fi(r, s)
	var i = int(it.x)
	var p = r.pts[i].lerp(r.pts[i + 1], it.y)
	var th = lerp_angle(r.ths[i], r.ths[i + 1], it.y)
	return p + rgt(th) * lat


func heading_at(r: Road, s: float) -> float:
	var it = _fi(r, s)
	var i = int(it.x)
	return lerp_angle(r.ths[i], r.ths[i + 1], it.y)


func grade_at(r: Road, s: float) -> float:
	var it = _fi(r, s)
	var i = int(it.x)
	return (r.pts[i + 1].y - r.pts[i].y) / STEP


func curv_at(r: Road, s: float) -> float:
	var it = _fi(r, s)
	var i = int(it.x)
	return wrapf(r.ths[i + 1] - r.ths[i], -PI, PI) / STEP


# ------------------------------------------------------------------ streaming

func update(player_s: float, player_pos: Vector3, cam_pos: Vector3) -> void:
	extend(main, player_s + GEN_AHEAD)
	# trim the main road behind the player
	var keep_from = int((player_s - KEEP_BEHIND - 200.0) / STEP)
	keep_from = (keep_from / CHUNK) * CHUNK
	if keep_from > main.base + CHUNK:
		var drop = keep_from - main.base
		for li in range(main.base, keep_from):
			_unregister(main, li)
		main.pts = main.pts.slice(drop)
		main.ths = main.ths.slice(drop)
		main.base = keep_from
	_stream_road(main, player_s - KEEP_BEHIND, player_s + BUILD_AHEAD)
	# satellites: generated a slice per frame, then meshed a chunk at a time under a time budget,
	# so no single frame pays for a whole 2 km road
	var t0 = Time.get_ticks_usec()
	if _pending == null and player_s + 2000.0 > _next_sat_s:
		_begin_satellite(_next_sat_s)
		_next_sat_s += rng.randf_range(350.0, 750.0)
	if _pending != null:
		_continue_satellite()
	for i in range(sats.size() - 1, -1, -1):
		var r: Road = sats[i]
		var near_dist = _road_dist(r, cam_pos)
		if r.finished and near_dist > 2600.0 and _behind(r, player_s):
			_free_road(r)
			sats.remove_at(i)
			continue
	for r in sats:
		if Time.get_ticks_usec() - t0 > SAT_BUDGET_US:
			break
		_stream_sat(r, t0)


func _behind(r: Road, player_s: float) -> bool:
	var q = project(main, r.pts[r.pts.size() - 1])
	return q.x >= 0.0 and q.x < player_s - 300.0


func _road_dist(r: Road, p: Vector3) -> float:
	var best = INF
	for i in range(0, r.pts.size(), 16):
		best = min(best, Vector2(r.pts[i].x - p.x, r.pts[i].z - p.z).length())
	return best


func _stream_road(r: Road, s0: float, s1: float) -> void:
	var c0 = max(int(floor(s0 / STEP / CHUNK)), int(ceil(float(r.base) / CHUNK)))
	var c1 = int(floor(s1 / STEP / CHUNK))
	for c in r.chunks.keys():
		if c < c0 or c > c1 + 1:
			r.chunks[c].queue_free()
			r.chunks.erase(c)
	for c in range(c0, c1 + 1):
		if r.chunks.has(c):
			continue
		if (c + 1) * CHUNK >= r.count():
			break
		r.chunks[c] = _build_chunk(r, c)


func _stream_sat(r: Road, t0: int) -> void:
	# satellites are built whole (they are finite), nearest-first is unnecessary: the fog hides
	# the far end while the rest fills in over a few frames
	var n_chunks = (r.count() - 1) / CHUNK
	for c in range(n_chunks):
		if r.chunks.has(c):
			continue
		if Time.get_ticks_usec() - t0 > SAT_BUDGET_US:
			return
		r.chunks[c] = _build_chunk(r, c)


func _free_road(r: Road) -> void:
	for c in r.chunks.keys():
		r.chunks[c].queue_free()
	r.chunks.clear()
	for li in range(r.base, r.count()):
		_unregister(r, li)


func _begin_satellite(at_s: float) -> void:
	extend(main, at_s + 2800.0)
	var th = heading_at(main, at_s)
	var p = pos_at(main, at_s)
	var r: Road
	if rng.randf() < 0.3:
		# flyover: crosses high above the main deck at a steep angle
		var cross = (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(1.1, 1.45)
		var th2 = th + cross
		var start = p - dir(th2) * rng.randf_range(800.0, 1000.0)
		_fly_n += 1
		start.y = FLY_H + 12.0 * float(_fly_n % 2)
		r = _new_road(2, start, th2)
		r.heading0 = th2
		r.h_lo = start.y
		r.h_hi = start.y
		_pending_len = 1900.0
	else:
		_sat_flip = -_sat_flip
		var side = _sat_flip
		var gap = rng.randf_range(110.0, 300.0)
		var start = p + rgt(th) * side * gap - dir(th) * 200.0
		start.y = rng.randf_range(14.0, 56.0)
		r = _new_road(1, start, th + side * rng.randf_range(-0.08, 0.15))
		r.heading0 = th
		r.side = side
		r.gap = gap
		r.h_lo = 12.0
		r.h_hi = 60.0
		_pending_len = rng.randf_range(1800.0, 2600.0)
	_pending = r


func _continue_satellite() -> void:
	var r: Road = _pending
	extend(r, min(r.end_s() + 120.0, _pending_len))
	if r.end_s() >= _pending_len - 0.5:
		_finish_satellite(r)
		_pending = null


func _finish_satellite(r: Road) -> void:
	r.finished = true
	# keep satellites clear of the main deck: flyovers must clear it vertically wherever they cross,
	# parallel roads must stay horizontally clear. Trim a parallel road at its first conflict.
	if r.kind == 1:
		for i in range(r.pts.size()):
			var y = deck_near_road(main, r.pts[i], 2.0 * HW + 14.0)
			if y > -INF:
				r.pts = r.pts.slice(0, max(i - 4, 2))
				r.ths = r.ths.slice(0, max(i - 4, 2))
				break
	# a stub too short to ramp down at both ends would just float: drop it
	var ramp = 380.0 if r.kind == 1 else 640.0
	if r.end_s() < ramp * 2.0 + 300.0:
		_free_road(r)
		return
	# both ends dive down into the city like real on/off ramps instead of stopping in mid-air
	var n = r.pts.size()
	var rn = int(ramp / STEP)
	for i in range(n):
		var k = min(i, n - 1 - i)
		if k < rn:
			var t = float(k) / rn
			t = t * t * (3.0 - 2.0 * t)
			var q = r.pts[i]
			q.y = lerp(-4.0, q.y, t)
			r.pts[i] = q
	sats.append(r)
	_init_phantoms(r)


func deck_near_road(r: Road, p: Vector3, rad: float) -> float:
	var c = _cell(p)
	var reach = int(ceil(rad / GRID)) + 1
	var r2 = rad * rad
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var k = c + Vector2i(dx, dz)
			if not grid.has(k):
				continue
			for e in grid[k]:
				if e[0] != r:
					continue
				var i: int = e[1] - r.base
				if i < 0 or i >= r.pts.size():
					continue
				var q: Vector3 = r.pts[i]
				if Vector2(q.x - p.x, q.z - p.z).length_squared() < r2:
					return q.y
	return -INF


# ------------------------------------------------------------------ phantom traffic on satellites

func _init_phantoms(r: Road) -> void:
	var L = r.end_s()
	var n = int(L / 45.0)
	for k in range(n):
		var d = 1.0 if rng.randf() < 0.5 else -1.0
		r.cars.append([rng.randf_range(0.0, L), rng.randf_range(22.0, 34.0), d, rng.randf_range(1.8, 5.5) * d])
	var mm = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = n * 2
	var mmi = MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = make_halo_mat(1.3, 1.6, 0.0032)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
	add_child(mmi)
	r.mm = mm
	r.chunks[-1] = mmi


func update_phantoms(dt: float) -> void:
	for r in sats:
		if r.mm == null:
			continue
		var L = r.end_s() - 2.0
		for k in range(r.cars.size()):
			var c = r.cars[k]
			c[0] += c[1] * c[2] * dt
			if c[0] > L:
				c[0] -= L
			elif c[0] < 0.0:
				c[0] += L
			var p = pos_at(r, c[0], c[3])
			p.y += 0.7
			var th = heading_at(r, c[0])
			var lr = rgt(th) * 0.7
			# moving away from the viewer shows taillights, toward shows headlights: we colour by
			# travel direction so each carriageway reads as a red or white stream
			var col = Color(1.0, 0.12, 0.08, 1.0) if c[2] > 0.0 else Color(1.0, 0.92, 0.8, 1.0)
			r.mm.set_instance_transform(k * 2, Transform3D(Basis(), p - lr))
			r.mm.set_instance_transform(k * 2 + 1, Transform3D(Basis(), p + lr))
			r.mm.set_instance_color(k * 2, col)
			r.mm.set_instance_color(k * 2 + 1, col)


# ------------------------------------------------------------------ rebasing

func rebase(off: Vector3) -> void:
	origin += off
	for r in [main] + sats:
		for i in range(r.pts.size()):
			r.pts[i] -= off
	for ch in get_children():
		if ch is Node3D:
			ch.position -= off
	# phantom multimesh instances are absolute and rewritten every frame; their node shouldn't move
	for r in sats:
		if r.chunks.has(-1):
			r.chunks[-1].position = Vector3.ZERO


# ------------------------------------------------------------------ chunk building

func _build_chunk(r: Road, c: int) -> Node3D:
	last_chunk_frame = Engine.get_process_frames()
	last_chunk_kind = r.kind
	var root = Node3D.new()
	add_child(root)
	var i0 = c * CHUNK - r.base
	var i1 = i0 + CHUNK
	_build_deck(r, root, i0, i1)
	_build_supports(r, root, i0, i1)
	if r.kind == 0 and c % 13 == 5:
		_build_gantry(r, root, i0 + CHUNK / 2, c)
	return root


func _build_deck(r: Road, root: Node3D, i0: int, i1: int) -> void:
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var wall = SurfaceTool.new()
	wall.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slab = SurfaceTool.new()
	slab.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fas = SurfaceTool.new()
	fas.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(i0, i1):
		var a: Vector3 = r.pts[i]
		var b: Vector3 = r.pts[i + 1]
		var ra = rgt(r.ths[i])
		var rb = rgt(r.ths[i + 1])
		var sa = fmod(float(i + r.base) * STEP, UV_WRAP)
		var sb = sa + STEP
		# road surface
		var l0 = a - ra * HW
		var r0 = a + ra * HW
		var l1 = b - rb * HW
		var r1 = b + rb * HW
		_quad_uv(st, l0, r0, r1, l1, Vector2(-HW, sa), Vector2(HW, sa), Vector2(HW, sb), Vector2(-HW, sb))
		# parapets: inner face, top, outer face down to slab bottom
		for side in [-1.0, 1.0]:
			var pa = a + ra * side * HW
			var pb = b + rb * side * HW
			var oa = a + ra * side * (HW + WALL_T)
			var ob = b + rb * side * (HW + WALL_T)
			var up = Vector3.UP * WALL_H
			var dn = Vector3.DOWN * SLAB
			if side > 0:
				_quad(wall, pa, pb, pb + up, pa + up)
				_quad(wall, pa + up, pb + up, ob + up, oa + up)
				_quad(wall, oa + up, ob + up, ob + dn, oa + dn)
			else:
				_quad(wall, pb, pa, pa + up, pb + up)
				_quad(wall, pb + up, pa + up, oa + up, ob + up)
				_quad(wall, ob + up, oa + up, oa + dn, ob + dn)
			# glowing fascia strip on the outside, just under the parapet top
			var e = 0.02 * side
			var fa = oa + ra * e
			var fb = ob + rb * e
			var y0 = Vector3.UP * (WALL_H - 0.55)
			var y1 = Vector3.UP * (WALL_H - 0.36)
			if side > 0:
				_quad(fas, fb + y0, fa + y0, fa + y1, fb + y1)
			else:
				_quad(fas, fa + y0, fb + y0, fb + y1, fa + y1)
		# slab underside
		var ul0 = a - ra * (HW + WALL_T) + Vector3.DOWN * SLAB
		var ur0 = a + ra * (HW + WALL_T) + Vector3.DOWN * SLAB
		var ul1 = b - rb * (HW + WALL_T) + Vector3.DOWN * SLAB
		var ur1 = b + rb * (HW + WALL_T) + Vector3.DOWN * SLAB
		_quad(slab, ul0, ur0, ur1, ul1)
	_add_mesh(root, st, road_mat)
	_add_mesh(root, wall, wall_mat)
	_add_mesh(root, slab, slab_mat, false)
	_add_mesh(root, fas, fascia_mat, false)


func _build_supports(r: Road, root: Node3D, i0: int, i1: int) -> void:
	var lamps: Array = []
	var beads: Array = []
	var reflectors: Array = []
	for i in range(i0, i1):
		var li = i + r.base
		var p: Vector3 = r.pts[i]
		var th: float = r.ths[i]
		var basis = Basis(Vector3.UP, -th)
		if li % 10 == 0:
			# pillar + pier cap, unless it would land on another deck
			var under = _deck_below(r, p)
			# never plant a pier on another carriageway: the span just leaps over it
			var foot = 0.0
			var top = p.y - SLAB
			if under == -INF and top - foot > 3.0:
				var h = top - foot - 1.2
				_box(root, pillar_mat, Transform3D(basis * Basis.from_scale(Vector3(2.6, h, 1.8)), Vector3(p.x, foot + h * 0.5, p.z)))
				_box(root, pillar_mat, Transform3D(basis * Basis.from_scale(Vector3(2.0 * HW - 1.0, 1.2, 2.2)), Vector3(p.x, top - 0.6, p.z)))
		if r.kind != 0 and li % 2 == 0:
			for sd in [-1.0, 1.0]:
				beads.append(p + rgt(th) * sd * (HW + WALL_T * 0.5) + Vector3.UP * (WALL_H + 0.25))
		elif false and r.kind == 0:
			# amber delineators on the inner face of both parapets
			for sd in [-1.0, 1.0]:
				reflectors.append(p + rgt(th) * sd * (HW - 0.05) + Vector3.UP * (WALL_H * 0.55))
		if li % (LAMP_EVERY / 2) == 0:
			var side = 1.0 if (li / (LAMP_EVERY / 2)) % 2 == 0 else -1.0
			lamps.append([p, th, side])
	var halos: Array = []
	for L in lamps:
		var p: Vector3 = L[0]
		var th: float = L[1]
		var side: float = L[2]
		var rr = rgt(th) * side
		var basis = Basis(Vector3.UP, -th)
		var foot = p + rr * (HW + WALL_T * 0.5) + Vector3.UP * WALL_H
		var ph = 9.5
		_box(root, pole_mat, Transform3D(basis * Basis.from_scale(Vector3(0.15, ph, 0.15)), foot + Vector3.UP * ph * 0.5))
		var arm_end = foot + Vector3.UP * ph - rr * 2.6
		var mid = (foot + Vector3.UP * ph + arm_end) * 0.5
		_box(root, pole_mat, Transform3D(basis * Basis.from_scale(Vector3(2.7, 0.14, 0.14)), mid))
		var head = arm_end + Vector3.DOWN * 0.12
		_box(root, lamp_mat, Transform3D(basis * Basis.from_scale(Vector3(0.9, 0.16, 0.36)), head))
		halos.append(head + Vector3.DOWN * 0.05)
	if not reflectors.is_empty():
		var rm = MultiMesh.new()
		rm.transform_format = MultiMesh.TRANSFORM_3D
		rm.use_colors = true
		rm.mesh = quad
		rm.instance_count = reflectors.size()
		for k in range(reflectors.size()):
			rm.set_instance_transform(k, Transform3D(Basis(), reflectors[k]))
			rm.set_instance_color(k, Color(1.0, 0.55, 0.2, 0.45))
		var rmi = MultiMeshInstance3D.new()
		rmi.multimesh = rm
		rmi.material_override = refl_mat
		rmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(rmi)
	if not beads.is_empty():
		var bm = MultiMesh.new()
		bm.transform_format = MultiMesh.TRANSFORM_3D
		bm.use_colors = true
		bm.mesh = quad
		bm.instance_count = beads.size()
		for k in range(beads.size()):
			bm.set_instance_transform(k, Transform3D(Basis(), beads[k]))
			bm.set_instance_color(k, Color(0.7, 0.85, 1.0, 1.0))
		var bmi = MultiMeshInstance3D.new()
		bmi.multimesh = bm
		bmi.material_override = bead_mat
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bmi)
	if not halos.is_empty():
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = quad
		mm.instance_count = halos.size()
		for k in range(halos.size()):
			mm.set_instance_transform(k, Transform3D(Basis(), halos[k]))
			mm.set_instance_color(k, Color(0.75, 0.88, 1.0, 1.0))
		var mmi = MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = halo_mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)


func _deck_below(r: Road, p: Vector3) -> float:
	# highest other deck directly beneath p (pillars stop there instead of piercing it)
	var best = -INF
	for o in [main] + sats:
		if o == r:
			continue
		var y = deck_near_road(o, p, HW + 3.0)
		if y > -INF and y < p.y:
			best = max(best, y)
	return best


func _build_gantry(r: Road, root: Node3D, i: int, c: int) -> void:
	var p: Vector3 = r.pts[i]
	var th: float = r.ths[i]
	var basis = Basis(Vector3.UP, -th)
	var rr = rgt(th)
	var h = 7.2
	for side in [-1.0, 1.0]:
		var foot = p + rr * side * (HW + WALL_T * 0.5) + Vector3.UP * WALL_H
		_box(root, pole_mat, Transform3D(basis * Basis.from_scale(Vector3(0.35, h, 0.35)), foot + Vector3.UP * h * 0.5))
	_box(root, pole_mat, Transform3D(basis * Basis.from_scale(Vector3(2.0 * HW + 0.8, 0.35, 0.5)), p + Vector3.UP * (WALL_H + h)))
	var names = SIGN_NAMES
	var nm = names[(c / 13) % names.size()]
	for k in range(2):
		var off = rr * (-3.6 + 7.2 * k)
		var center = p + off + Vector3.UP * (WALL_H + h - 1.5)
		_box(root, sign_mat, Transform3D(basis * Basis.from_scale(Vector3(6.4, 2.4, 0.12)), center))
		# grey steel back so signs seen from ahead are not blank green boards
		_box(root, pole_mat, Transform3D(basis * Basis.from_scale(Vector3(6.5, 2.5, 0.06)), center + dir(th) * 0.09))
		var txt = nm if k == 0 else names[((c / 13) + 3) % names.size()]
		var lbl = Label3D.new()
		lbl.text = txt[0] + "\n" + txt[1]
		lbl.font_size = 96
		lbl.font = sign_font
		lbl.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		lbl.pixel_size = 0.0068
		lbl.modulate = Color(0.92, 0.97, 1.0)
		lbl.outline_size = 0
		lbl.shaded = false
		lbl.double_sided = false
		lbl.visibility_range_end = 150.0
		lbl.visibility_range_end_margin = 40.0
		lbl.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		lbl.transform = Transform3D(basis, center + dir(th) * -0.08)
		root.add_child(lbl)


# ------------------------------------------------------------------ mesh helpers

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	var n = (b - a).cross(d - a).normalized()
	if n == Vector3.ZERO:
		n = Vector3.UP
	n = -n
	st.set_normal(n)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)
	st.add_vertex(a)
	st.add_vertex(d)
	st.add_vertex(c)


func _quad_uv(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	st.set_normal(Vector3.UP)
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(uc); st.add_vertex(c)
	st.set_uv(ub); st.add_vertex(b)
	st.set_uv(ua); st.add_vertex(a)
	st.set_uv(ud); st.add_vertex(d)
	st.set_uv(uc); st.add_vertex(c)


func _add_mesh(root: Node3D, st: SurfaceTool, mat: Material, shadows := true) -> void:
	var mi = MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


func _box(root: Node3D, mat: Material, xf: Transform3D) -> void:
	var mi = MeshInstance3D.new()
	if mat == pole_mat or mat == lamp_mat:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = unit_box
	mi.material_override = mat
	mi.transform = xf
	root.add_child(mi)

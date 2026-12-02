class_name City
extends Node3D
## Night city sprawl below the deck, streamed in 512 m tiles of MultiMesh buildings. Buildings keep
## clear of every road deck (main and satellites); low-rise near the expressway, towers further out.
## Tall towers carry blinking red aviation lights.

const TILE := 512.0
const BLOCK := 64.0
const STREET := 14.0
const R_BUILD := 1700.0
const R_FREE := 2300.0

var hw: Highway
var last_build_frame := -100
var seed_base := 0
var tiles := {}
var mat: ShaderMaterial
var beacon_mat: ShaderMaterial
var box: BoxMesh
var sign_mat: ShaderMaterial
var clutter_mat: StandardMaterial3D
const NEON = [Color(1.0, 0.25, 0.6), Color(0.3, 0.85, 1.0), Color(1.0, 0.7, 0.25), Color(0.95, 0.95, 1.0), Color(0.5, 1.0, 0.7)]
var quad: QuadMesh
var ground: MeshInstance3D
var ground_mat: ShaderMaterial


func setup(p_hw: Highway, seed_val: int) -> void:
	hw = p_hw
	seed_base = seed_val * 7919 + 101
	mat = ShaderMaterial.new()
	mat.shader = load("res://scripts/building.gdshader")
	beacon_mat = Highway.make_halo_mat(2.0, 1.4, 0.0022)
	beacon_mat.set_shader_parameter("blink", 1.0)
	sign_mat = ShaderMaterial.new()
	sign_mat.shader = load("res://scripts/sign.gdshader")
	clutter_mat = Highway.toon(Color(0.05, 0.065, 0.14), 0.9)
	box = BoxMesh.new()
	box.size = Vector3.ONE
	quad = QuadMesh.new()
	ground = MeshInstance3D.new()
	var pm = PlaneMesh.new()
	pm.size = Vector2(9000, 9000)
	ground.mesh = pm
	ground_mat = ShaderMaterial.new()
	ground_mat.shader = load("res://scripts/ground.gdshader")
	ground.material_override = ground_mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)


const WATER_CELL := 1100.0
const WATER_T := 0.34


static func _ihash(x: int, y: int) -> float:
	var h = ((x * 73856093) ^ (y * 19349663)) & 0xffffffff
	h = (h ^ (h >> 13)) & 0xffffffff
	h = (h * 1274126177) & 0xffffffff
	return float((h >> 8) & 0xffff) / 65535.0


## 0..1 smooth noise in absolute coords; below WATER_T is open water (the bay).
static func water_n(ax: float, az: float) -> float:
	var fx = ax / WATER_CELL
	var fz = az / WATER_CELL
	var ix = floori(fx)
	var iz = floori(fz)
	var tx = fx - ix
	var tz = fz - iz
	tx = tx * tx * (3.0 - 2.0 * tx)
	tz = tz * tz * (3.0 - 2.0 * tz)
	var a = lerp(_ihash(ix, iz), _ihash(ix + 1, iz), tx)
	var b = lerp(_ihash(ix, iz + 1), _ihash(ix + 1, iz + 1), tx)
	return lerp(a, b, tz)


func _abs(p: Vector3) -> Vector3:
	return p + hw.origin


func update(cam_pos: Vector3) -> void:
	var ap = _abs(cam_pos)
	ground.global_position = Vector3(cam_pos.x, 0.0, cam_pos.z)
	ground_mat.set_shader_parameter("origin", hw.origin)
	ground_mat.set_shader_parameter("water_cell", WATER_CELL)
	ground_mat.set_shader_parameter("water_t", WATER_T)
	mat.set_shader_parameter("origin", hw.origin)
	var c = Vector2i(floori(ap.x / TILE), floori(ap.z / TILE))
	var reach = int(ceil(R_BUILD / TILE))
	var built = 0
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var k = c + Vector2i(dx, dz)
			if tiles.has(k):
				continue
			var center = Vector2((k.x + 0.5) * TILE, (k.y + 0.5) * TILE)
			if center.distance_to(Vector2(ap.x, ap.z)) > R_BUILD:
				continue
			tiles[k] = _build_tile(k)
			last_build_frame = Engine.get_process_frames()
			built += 1
			if built >= 1:
				break
		if built >= 1:
			break
	for k in tiles.keys():
		var center = Vector2((k.x + 0.5) * TILE, (k.y + 0.5) * TILE)
		if center.distance_to(Vector2(ap.x, ap.z)) > R_FREE:
			tiles[k].queue_free()
			tiles.erase(k)


func build_all_now(cam_pos: Vector3) -> void:
	for i in range(80):
		update(cam_pos)


func rebase(off: Vector3) -> void:
	for k in tiles:
		tiles[k].position -= off


func _build_tile(k: Vector2i) -> Node3D:
	var rng = RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(k.x, k.y, seed_base))
	var root = Node3D.new()
	add_child(root)
	var xs: Array = []
	var beacons: Array = []
	var signs: Array = []
	var clutter: Array = []
	var n = int(TILE / BLOCK)
	var tc = Vector2((k.x + 0.5) * TILE - hw.origin.x, (k.y + 0.5) * TILE - hw.origin.z)
	var road_pts = hw.points_near(tc, TILE * 0.5 + 700.0, 4)
	for bx in range(n):
		for bz in range(n):
			var ox = k.x * TILE + bx * BLOCK
			var oz = k.y * TILE + bz * BLOCK
			var inner = BLOCK - STREET
			var bc = Vector3(ox + inner * 0.5, 0.0, oz + inner * 0.5) - hw.origin
			# distance from this block to the nearest road, measured once per block
			var bd2 = INF
			var b2 = Vector2(bc.x, bc.z)
			for q in road_pts:
				bd2 = min(bd2, b2.distance_squared_to(q))
			var bdist = sqrt(bd2)
			# district density: some blocks are parks / lots (dark), most built up
			if rng.randf() < 0.04:
				continue
			var nb = rng.randi_range(2, 6)
			for j in range(nb):
				var w = rng.randf_range(10.0, inner * (0.9 if nb == 1 else 0.55))
				var d = rng.randf_range(10.0, inner * (0.9 if nb == 1 else 0.55))
				var cx = bc.x + rng.randf_range(-(inner - w) * 0.5, (inner - w) * 0.5)
				var cz = bc.z + rng.randf_range(-(inner - d) * 0.5, (inner - d) * 0.5)
				var p = Vector3(cx, 0.0, cz)
				if water_n(cx + hw.origin.x, cz + hw.origin.z) < WATER_T + 0.05:
					continue
				var rad = Vector2(w, d).length() * 0.5
				var deck = hw.deck_near(p, rad + Highway.HW + 9.0) if bdist < rad + Highway.HW + 70.0 else -INF
				var h: float
				var near_road = bdist < rad + 260.0 + 26.0
				var mid_road = bdist < rad + 620.0 + 26.0
				var roll = rng.randf()
				if deck > -INF:
					# under/next to a deck: keep low so the highway floats over rooftops
					h = rng.randf_range(4.0, 12.0)
					if deck - 6.0 < h:
						continue
					if hw.deck_near(p, rad + Highway.HW + 2.0) > -INF:
						continue
				elif near_road:
					h = rng.randf_range(5.0, 15.0) if roll > 0.06 else rng.randf_range(15.0, 22.0)
				elif mid_road:
					h = rng.randf_range(8.0, 26.0) if roll > 0.1 else rng.randf_range(26.0, 50.0)
				else:
					h = rng.randf_range(12.0, 42.0) if roll > 0.1 else rng.randf_range(65.0, 160.0)
				# districts: towers cluster in business centres, low-rise in between
				var dist_k = 0.3 + 1.25 * water_n(cx + hw.origin.x + 9137.0, cz + hw.origin.z - 5711.0)
				if deck == -INF:
					h = max(6.0, h * dist_k * rng.randf_range(0.7, 1.3))
				var style = 2.0 if h > 100.0 and rng.randf() < 0.6 else float(rng.randi() % 2)
				var lit = rng.randf_range(0.04, 0.2) if h < 30.0 else rng.randf_range(0.025, 0.13)
				var bseed = rng.randf()
				if h > 32.0 and rng.randf() < 0.5:
					# podium + slimmer tower set back on it
					var ph = rng.randf_range(7.0, 15.0)
					xs.append([Transform3D(Basis.from_scale(Vector3(w, ph, d)), Vector3(cx, ph * 0.5, cz)), Color(bseed, ph, 1.0, lit * 0.7)])
					var tw = w * rng.randf_range(0.5, 0.75)
					var td = d * rng.randf_range(0.5, 0.75)
					var tx = cx + rng.randf_range(-(w - tw), (w - tw)) * 0.4
					var tz = cz + rng.randf_range(-(d - td), (d - td)) * 0.4
					xs.append([Transform3D(Basis.from_scale(Vector3(tw, h, td)), Vector3(tx, h * 0.5, tz)), Color(bseed + 0.37, h, style, lit)])
					cx = tx
					cz = tz
					w = tw
					d = td
				else:
					xs.append([Transform3D(Basis.from_scale(Vector3(w, h, d)), Vector3(cx, h * 0.5, cz)), Color(bseed, h, style, lit)])
				var top = h
				# stepped crown on taller blocks
				if h > 40.0 and rng.randf() < 0.55:
					var ch = rng.randf_range(5.0, 18.0)
					var cw = w * rng.randf_range(0.5, 0.8)
					var cd = d * rng.randf_range(0.5, 0.8)
					top = h + ch
					xs.append([Transform3D(Basis.from_scale(Vector3(cw, ch, cd)), Vector3(cx, h + ch * 0.5, cz)), Color(rng.randf(), top, style, lit * 0.8)])
				# rooftop clutter: plant rooms, tanks, units
				for q in range(rng.randi_range(0, 1)):
					var sz = Vector3(rng.randf_range(1.5, 5.0), rng.randf_range(1.0, 3.5), rng.randf_range(1.5, 5.0))
					var px = cx + rng.randf_range(-w * 0.3, w * 0.3)
					var pz = cz + rng.randf_range(-d * 0.3, d * 0.3)
					clutter.append(Transform3D(Basis.from_scale(sz), Vector3(px, h + sz.y * 0.5, pz)))
				# vertical neon signs on buildings that the expressway looks at
				if h > 14.0 and (near_road or mid_road) and rng.randf() < 0.22:
					var sh = min(rng.randf_range(5.0, 11.0), h - 5.0)
					var sw = rng.randf_range(1.4, 2.4)
					var sy = rng.randf_range(4.0 + sh * 0.5, h - sh * 0.5 - 1.0)
					var face = rng.randi() % 4
					var nrm = [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)][face]
					var half = (w if face < 2 else d) * 0.5
					var along = Vector3(0, 0, 1) if face < 2 else Vector3(1, 0, 0)
					var span = (d if face < 2 else w) * 0.4
					var pos = Vector3(cx, sy, cz) + nrm * (half + 0.9) + along * rng.randf_range(-span, span)
					# sign face points along nrm; x axis runs along the facade... rotate so local X is perpendicular
					var basis = Basis(nrm, Vector3.UP, nrm.cross(Vector3.UP)).orthonormalized()
					var xf = Transform3D(basis * Basis.from_scale(Vector3(0.25, sh, sw)), pos)
					var col = NEON[rng.randi() % NEON.size()]
					signs.append([xf, Color(col.r, col.g, col.b, rng.randf())])
				if h > 90.0:
					beacons.append(Vector3(cx, h + 1.0, cz))
					if h > 160.0:
						beacons.append(Vector3(cx + w * 0.4, h * 0.6, cz + d * 0.4))
	if not xs.is_empty():
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = box
		mm.instance_count = xs.size()
		for i in range(xs.size()):
			mm.set_instance_transform(i, xs[i][0])
			mm.set_instance_custom_data(i, xs[i][1])
		var mmi = MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)
	if not clutter.is_empty():
		var cm = MultiMesh.new()
		cm.transform_format = MultiMesh.TRANSFORM_3D
		cm.mesh = box
		cm.instance_count = clutter.size()
		for i in range(clutter.size()):
			cm.set_instance_transform(i, clutter[i])
		var cmi = MultiMeshInstance3D.new()
		cmi.multimesh = cm
		cmi.material_override = clutter_mat
		cmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(cmi)
	if not signs.is_empty():
		var sm = MultiMesh.new()
		sm.transform_format = MultiMesh.TRANSFORM_3D
		sm.use_colors = true
		sm.mesh = box
		sm.instance_count = signs.size()
		for i in range(signs.size()):
			sm.set_instance_transform(i, signs[i][0])
			sm.set_instance_color(i, signs[i][1])
		var smi = MultiMeshInstance3D.new()
		smi.multimesh = sm
		smi.material_override = sign_mat
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(smi)
	if not beacons.is_empty():
		var bm = MultiMesh.new()
		bm.transform_format = MultiMesh.TRANSFORM_3D
		bm.use_colors = true
		bm.mesh = quad
		bm.instance_count = beacons.size()
		for i in range(beacons.size()):
			bm.set_instance_transform(i, Transform3D(Basis(), beacons[i]))
			bm.set_instance_color(i, Color(1.0, 0.12, 0.08, 1.0))
		var bmi = MultiMeshInstance3D.new()
		bmi.multimesh = bm
		bmi.material_override = beacon_mat
		bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bmi)
	return root

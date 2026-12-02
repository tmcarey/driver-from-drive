class_name Traffic
extends Node3D
## Sparse late-night traffic on the main road. Each car keeps a lane and a speed below the hero's
## cruise, so you drift past them. Cars never change lanes (no cutting across the hero); they are
## recycled ahead once they fall far behind.

class TCar:
	var node: Node3D
	var s := 0.0
	var lat := 0.0
	var lane := 0
	var speed := 25.0
	var lat_v := 0.0
	var length := 4.7

const COLORS = [Color(0.8, 0.82, 0.86), Color(0.5, 0.53, 0.58), Color(0.18, 0.24, 0.42),
	Color(0.07, 0.16, 0.14), Color(0.6, 0.56, 0.46), Color(0.15, 0.17, 0.26), Color(0.32, 0.36, 0.42)]

var hw: Highway
var cars: Array = []
var rng := RandomNumberGenerator.new()
var _player = null


func setup(p_hw: Highway, n: int, seed_val: int, player_s: float) -> void:
	hw = p_hw
	rng.seed = seed_val
	for i in range(n):
		var c = TCar.new()
		var roll = rng.randf()
		var kind = CarModel.Kind.SEDAN
		var col = COLORS[rng.randi() % COLORS.size()]
		if roll < 0.14:
			kind = CarModel.Kind.TAXI
			col = [Color(0.13, 0.15, 0.24), Color(0.55, 0.42, 0.13), Color(0.12, 0.3, 0.2)][rng.randi() % 3]
		elif roll < 0.3:
			kind = CarModel.Kind.VAN
		elif roll < 0.4:
			kind = CarModel.Kind.TRUCK
			col = [Color(0.75, 0.78, 0.82), Color(0.15, 0.25, 0.5)][rng.randi() % 2]
		elif roll < 0.55:
			kind = CarModel.Kind.COUPE
		c.node = CarModel.build(col, kind)
		c.length = 6.8 if kind == CarModel.Kind.TRUCK else 4.7
		add_child(c.node)
		c.lane = rng.randi() % Highway.LANES
		c.lat = Highway.lane_lat(c.lane)
		c.speed = rng.randf_range(20.0, 30.0) * (0.8 if c.length > 5.0 else 1.0)
		c.s = player_s + 40.0 + float(i) * rng.randf_range(35.0, 70.0)
		cars.append(c)


func blocking(s: float, lat: float, reach: float):
	var best = null
	var bd = INF
	for c in cars:
		var ds = c.s - s
		if ds > 0.0 and ds < reach + 4.8 and abs(c.lat - lat) < 2.0 and ds < bd:
			bd = ds
			best = c
	return best


func lane_gap(s: float, lat: float) -> float:
	var g = 200.0
	for c in cars:
		if abs(c.lat - lat) < 2.4:
			var ds = c.s - s
			if ds > -10.0:
				g = min(g, max(ds, 0.0))
	return g


func tick(dt: float, player) -> void:
	_player = player
	for c in cars:
		var ds = c.s - player.s
		var tgt = Highway.lane_lat(c.lane)
		c.lat_v = lerp(c.lat_v, clamp((tgt - c.lat) * 0.9, -2.5, 2.5), 1.0 - exp(-3.0 * dt))
		c.lat += c.lat_v * dt
		var lead = blocking(c.s, c.lat, 12.0)
		var v = c.speed
		if lead != null and lead != c:
			v = min(v, lead.speed)
		c.s += v * dt
		if ds < -90.0 or ds > 900.0:
			_respawn(c, player)
		var p = hw.pos_at(hw.main, c.s, c.lat)
		var th = hw.heading_at(hw.main, c.s)
		c.node.global_position = p
		c.node.rotation = Vector3(atan(hw.grade_at(hw.main, c.s)), -(th + atan2(c.lat_v, c.speed)), 0.0)


func _free(c: TCar, l: int) -> bool:
	var lx = Highway.lane_lat(l)
	if _player != null and abs(_player.lat - lx) < 2.6 and abs(_player.s - c.s) < 16.0:
		return false
	for o in cars:
		if o != c and abs(o.lat - lx) < 2.4 and abs(o.s - c.s) < 14.0:
			return false
	return true


func _respawn(c: TCar, player) -> void:
	for attempt in range(8):
		c.s = player.s + rng.randf_range(350.0, 800.0)
		c.lane = rng.randi() % Highway.LANES
		c.lat = Highway.lane_lat(c.lane)
		c.speed = rng.randf_range(20.0, 30.0)
		if _free(c, c.lane):
			return

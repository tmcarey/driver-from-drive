class_name Traffic
extends Node3D
## Civilian traffic: spawns ahead in the fog, follows lanes, queues behind obstacles, changes lanes,
## sometimes takes exits, spins out when hit, despawns behind the player.

const TYPES := [
	["sedan", 30, 1200.0, 24.0, 31.0],
	["suv", 14, 1600.0, 24.0, 30.0],
	["hatchback-sports", 8, 1100.0, 26.0, 32.0],
	["van", 12, 1800.0, 22.0, 28.0],
	["truck", 10, 3200.0, 19.0, 23.0],
	["delivery", 8, 2600.0, 20.0, 25.0],
	["taxi", 10, 1200.0, 24.0, 30.0],
	["sedan-sports", 4, 1250.0, 27.0, 33.0],
	["suv-luxury", 4, 1700.0, 25.0, 31.0],
	["ambulance", 2, 2200.0, 26.0, 30.0],
]

var game = null
var road: RoadNet = null
var cars: Array = []
var rng = RandomNumberGenerator.new()
var spawn_cd = 0.0
var spawned = 0
var popins = 0
var _total_w = 0


func init(p_game, seed_v: int) -> void:
	game = p_game
	road = game.road
	rng.seed = seed_v * 7 + 3
	for t in TYPES:
		_total_w += t[1]


func _pick_type() -> Array:
	var r = rng.randi() % _total_w
	for t in TYPES:
		r -= t[1]
		if r < 0:
			return t
	return TYPES[0]


func spawn(path, s: float, lane: int) -> Car:
	var t = _pick_type()
	var c = Car.new()
	c.setup(Car.Kind.TRAFFIC, t[0], t[2])
	add_child(c)
	c.top_speed = 40.0
	c.accel = 6.0
	c.grip = 7.0
	c.max_yaw = 1.4
	var cruise = rng.randf_range(t[3], t[4]) * game.traffic_speed_mult()
	c.ai = {"lane": lane, "cruise": cruise, "path": path, "hint": int(s / RoadNet.STEP), "blocked": 0.0, "dazed": 0.0, "fork_done": {}, "lc_cd": 0.0, "nm": false}
	c.place(road.point_at(path, s, RoadNet.lane_lat(lane)), road.heading_at(path, s), cruise)
	c.rp = path
	c.ri = int(s / RoadNet.STEP)
	c.impacted.connect(game.on_impact)
	cars.append(c)
	spawned += 1
	# pop-in check: spawned in view and close?
	var cam: Camera3D = game.cam
	if cam != null and c.global_position.distance_to(cam.global_position) < 150.0 and not cam.is_position_behind(c.global_position):
		popins += 1
	return c


func populate_initial() -> void:
	var P: Car = game.player
	var s: float = P.rs + 45.0
	while s < P.rs + 650.0:
		var lane = rng.randi_range(0, 2)
		if abs(RoadNet.lane_lat(lane) - P.rlat) < 3.0 and s < P.rs + 90.0:
			lane = (lane + 1) % 3
		spawn(P.rp, s, lane)
		s += rng.randf_range(28.0, 55.0) / game.traffic_density_mult()


func _space_free(pos: Vector3, r: float) -> bool:
	for o in game.all_cars():
		if is_instance_valid(o) and o.global_position.distance_to(pos) < r:
			return false
	return true


func _maintain(dt: float) -> void:
	var P: Car = game.player
	spawn_cd -= dt
	# despawn
	for i in range(cars.size() - 1, -1, -1):
		var c: Car = cars[i]
		if not is_instance_valid(c):
			cars.remove_at(i)
			continue
		var rel = c.global_position - P.global_position
		var behind = rel.dot(P.fwd()) < -160.0
		if rel.length() > 1050.0 or behind or (c.wrecked and c.wreck_t > 8.0 and rel.length() > 60.0):
			c.queue_free()
			cars.remove_at(i)
	var target: int = game.traffic_target()
	if cars.size() < target and spawn_cd <= 0.0 and P.rp != null:
		spawn_cd = 0.12
		var path = P.rp
		var s: float = P.rs + rng.randf_range(470.0, 720.0)
		for f in road.forks_ahead(P.rp, P.rs, 700.0):
			if f.ramp.alive and rng.randf() < 0.35 and s > f.s + 30.0:
				path = f.ramp
				s = s - f.s
				break
		if path.length() < s + 10.0:
			return
		var lane = rng.randi_range(0, 2)
		var pos: Vector3 = road.point_at(path, s, RoadNet.lane_lat(lane))
		if _space_free(pos, 22.0) and not game.police.near_roadblock(path, s, 120.0):
			spawn(path, s, lane)


func _physics_process(dt: float) -> void:
	if game == null or game.player == null:
		return
	var _pt0 = Time.get_ticks_usec()
	_phys(dt)
	game.pend("traffic", _pt0)


func _phys(dt: float) -> void:
	_maintain(dt)
	var others: Array = game.all_cars()
	for c in cars:
		if not is_instance_valid(c):
			continue
		road.update_membership(c)
		if c.wrecked:
			continue
		var ai: Dictionary = c.ai
		if c.stun > 0.3:
			ai.dazed = rng.randf_range(1.5, 3.0)
		if ai.dazed > 0.0:
			ai.dazed -= dt
			c.in_throttle = -0.6
			c.in_steer = 0.0
			c.in_handbrake = abs(c.speed) > 3.0
			continue
		c.in_handbrake = false
		var path = ai.path
		var q: Dictionary = road.project(path, c.global_position, ai.hint)
		ai.hint = q.i
		# fork decisions
		for f in path.forks:
			if ai.fork_done.has(f.id):
				continue
			if f.s - q.s < 160.0 and f.s - q.s > 0.0:
				ai.fork_done[f.id] = true
				var take = false
				if ai.lane == 2:
					take = rng.randf() < (0.75 if f.block == 1 else 0.4)
				if f.block == 2:
					take = false
				if take and f.ramp.alive:
					ai.path = f.ramp
					ai.lane = 0
					ai.hint = 0
		path = ai.path
		if path != q.get("path_dummy", path):
			pass
		var q2: Dictionary = road.project(path, c.global_position, ai.hint)
		ai.hint = q2.i
		var spd: float = c.speed
		var look = 9.0 + abs(spd) * 0.42
		var tgt: Vector3 = road.point_at(path, q2.s + look, RoadNet.lane_lat(ai.lane))
		c.in_steer = c.steer_to(tgt, 1.8, 0.1)
		# speed control: follow the car ahead in the corridor
		var desired: float = ai.cruise
		var f3 = c.fwd()
		var r3 = c.right()
		for o in others:
			if o == c or not is_instance_valid(o):
				continue
			var rel: Vector3 = o.global_position - c.global_position
			var fz = rel.dot(f3)
			if fz < 0.0 or fz > 70.0:
				continue
			var fx = rel.dot(r3)
			if abs(fx) > 2.5:
				continue
			var gap: float = fz - c.half.z - o.half.z
			var ov: float = o.linear_velocity.dot(f3)
			desired = min(desired, ov + (gap - 8.0) * 0.55)
		var rb_s: float = game.police.roadblock_s(path)
		if rb_s > 0.0:
			var gap2 = rb_s - q2.s - 22.0
			if gap2 < 120.0 and gap2 > -30.0:
				desired = min(desired, max(0.0, gap2) * 0.45)
		desired = max(desired, 0.0)
		c.in_throttle = clamp((desired - spd) * 0.35, -1.0, 1.0)
		# lane changes when blocked
		ai.lc_cd -= dt
		if desired < ai.cruise - 4.0:
			ai.blocked += dt
		else:
			ai.blocked = 0.0
		if ai.blocked > 1.8 and ai.lc_cd <= 0.0:
			var cand = [ai.lane - 1, ai.lane + 1]
			if rng.randf() < 0.5:
				cand.reverse()
			for L in cand:
				if L < 0 or L > 2:
					continue
				if _lane_clear(c, path, q2.s, L, others):
					ai.lane = L
					ai.lc_cd = 4.0
					ai.blocked = 0.0
					break


func _lane_clear(c: Car, path, s: float, lane: int, others: Array) -> bool:
	var lat = RoadNet.lane_lat(lane)
	for o in others:
		if o == c or not is_instance_valid(o):
			continue
		var rel: Vector3 = o.global_position - c.global_position
		var fz = rel.dot(c.fwd())
		if fz < -12.0 or fz > 28.0:
			continue
		var olat: float = o.rlat if o.rp == path else 999.0
		if abs(olat - lat) < 2.6:
			return false
	return true

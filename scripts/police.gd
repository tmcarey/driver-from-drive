class_name Police
extends Node3D
## Pursuit: cops spawn behind, chase along the road, line up and ram (PIT / side-swipe), one "blocker"
## overtakes and brake-checks at high heat. Cops on the wrong branch after a fork are shaken off.
## Roadblocks sit right after an exit on the branch you must not take. A bust meter fills when you're
## stopped next to a cop.

var game = null
var road: RoadNet = null
var rng = RandomNumberGenerator.new()
var cops: Array = []
var roadblocks: Array = []
var spawn_cd = 1.0
var bust = 0.0
var _side = 1.0
var spawned = 0
var rams_on_player = 0
var lost_total = 0
var last_ram_t = -10.0


func init(p_game, seed_v: int) -> void:
	game = p_game
	road = game.road
	rng.seed = seed_v * 13 + 5


func chasing() -> Array:
	var out = []
	for c in cops:
		if is_instance_valid(c) and not c.wrecked and c.ai.state != "lost":
			out.append(c)
	return out


func desired_count() -> int:
	return [0, 1, 2, 3, 4, 5][clampi(game.heat, 0, 5)]


func cop_top() -> float:
	return 49.0 + game.heat * 1.6


func spawn_cop(dist_behind: float, lane: int = -1) -> Car:
	var P: Car = game.player
	var p = P.rp
	var s: float = P.rs - dist_behind
	var guard = 0
	while s < 0.0 and p.fork != null and guard < 5:
		s = p.fork.s + s
		p = p.fork.main
		guard += 1
	if lane < 0:
		lane = rng.randi_range(0, 2)
	var c = Car.new()
	c.setup(Car.Kind.COP, "police", 1500.0)
	add_child(c)
	c.top_speed = cop_top()
	c.nitro_speed = cop_top() + 12.0
	c.infinite_nitro = true
	c.accel = 12.5
	c.grip = 9.5
	c.max_yaw = 2.0
	c.max_health = 100.0
	c.health = 100.0
	c.place(road.point_at(p, s, RoadNet.lane_lat(lane)), road.heading_at(p, s), max(P.speed + 6.0, 20.0))
	c.rp = p
	c.ri = int(s / RoadNet.STEP)
	_side = -_side
	var role = "pit"
	if game.heat >= 4 and _count_role("block") == 0:
		role = "block"
	c.ai = {"state": "chase", "side": _side, "ram_t": 0.0, "cool": rng.randf_range(0.0, 1.0), "role": role, "ph": P.ri, "dlong": dist_behind, "qlat": 0.0, "qs": s}
	c.impacted.connect(game.on_impact)
	c.siren = game.sfx.make_siren()
	c.add_child(c.siren)
	c.siren.play(rng.randf_range(0.0, 2.9))
	cops.append(c)
	game.fx.track_car(c, false)
	spawned += 1
	return c


func _count_role(r: String) -> int:
	var n = 0
	for c in chasing():
		if c.ai.role == r:
			n += 1
	return n


func roadblock_s(path) -> float:
	for rb in roadblocks:
		if rb.path == path:
			return rb.s
	return -1.0


func near_roadblock(path, s: float, d: float) -> bool:
	for rb in roadblocks:
		if rb.path == path and abs(rb.s - s) < d:
			return true
	return false


func _physics_process(dt: float) -> void:
	if game == null or game.player == null:
		return
	var _pt0 = Time.get_ticks_usec()
	_phys(dt)
	game.pend("police", _pt0)


func _phys(dt: float) -> void:
	var P: Car = game.player
	# --- spawning
	spawn_cd -= dt
	var active = chasing()
	if game.state == "play" and active.size() < desired_count() and spawn_cd <= 0.0:
		spawn_cop(rng.randf_range(135.0, 175.0))
		spawn_cd = rng.randf_range(2.5, 5.0) / max(1.0, game.heat * 0.6)
	# --- despawn
	for i in range(cops.size() - 1, -1, -1):
		var c: Car = cops[i]
		if not is_instance_valid(c):
			cops.remove_at(i)
			continue
		var d = c.global_position.distance_to(P.global_position)
		if (c.wrecked and c.wreck_t > 10.0 and d > 80.0) or (c.ai.state == "lost" and d > 320.0) or d > 1100.0:
			c.queue_free()
			cops.remove_at(i)
	# --- AI
	for c in cops:
		if is_instance_valid(c):
			_cop_ai(c, dt)
	# --- roadblocks
	_update_roadblocks()
	# --- bust meter
	var near = false
	if abs(P.speed) < 6.0 and not P.wrecked:
		for c in cops:
			if is_instance_valid(c) and not c.wrecked and c.ai.state != "lost" and c.global_position.distance_to(P.global_position) < 11.0:
				near = true
		for rb in roadblocks:
			for c in rb.cars:
				if is_instance_valid(c) and c.global_position.distance_to(P.global_position) < 12.0:
					near = true
	if game.state == "play":
		bust = clamp(bust + (dt / 2.3 if near else -dt * 0.7), 0.0, 1.0)
		if bust >= 1.0:
			game.end_run("busted")


func _cop_ai(c: Car, dt: float) -> void:
	road.update_membership(c)
	if c.wrecked:
		return
	var P: Car = game.player
	var ai: Dictionary = c.ai
	ai.cool = max(0.0, ai.cool - dt)
	c.in_handbrake = false
	c.in_nitro = false
	if ai.state != "lost" and P.rp != null:
		var q: Dictionary = road.project(P.rp, c.global_position, ai.ph)
		ai.ph = q.i
		ai.dlong = P.rs - q.s
		ai.qlat = q.lat
		ai.qs = q.s
		var d = c.global_position.distance_to(P.global_position)
		if q.s >= 0.0 and abs(q.lat) > RoadNet.HW + 10.0 and d > 30.0:
			ai.state = "lost"
			game.on_cop_shaken(c)
	if game.state != "play" and ai.state != "lost":
		# run over: pull up and stop near the player
		var tgt0 = P.global_position + P.right() * c.ai.side * 5.0
		c.in_steer = c.steer_to(tgt0)
		c.in_throttle = clamp((c.global_position.distance_to(tgt0) - 8.0) * 0.1, -1.0, 0.6)
		return
	if ai.state == "lost":
		var q3: Dictionary = road.project(c.rp, c.global_position, c.ri)
		var t3: Vector3 = road.point_at(c.rp, q3.s + 20.0, RoadNet.lane_lat(1))
		c.in_steer = c.steer_to(t3)
		c.in_throttle = clamp((22.0 - c.speed) * 0.2, -1.0, 1.0)
		return
	if c.stun > 0.0:
		c.in_throttle = 0.3
		return
	var dlong: float = ai.dlong
	var pf = P.fwd()
	var pr = P.right()
	var ps: float = max(P.speed, 0.0)
	var tgt: Vector3
	var want: float
	var side: float = ai.side
	if dlong > 260.0:
		# rubber band: re-spawn closer (always behind the camera)
		var lane = rng.randi_range(0, 2)
		var s2: float = P.rs - 150.0
		var p2 = P.rp
		if s2 > 0.0:
			c.place(road.point_at(p2, s2, RoadNet.lane_lat(lane)), road.heading_at(p2, s2), ps + 8.0)
			c.reset_physics_interpolation()
		return
	if dlong > 40.0:
		var look = 14.0 + c.speed * 0.5
		var lat: float = lerp(ai.qlat, P.rlat, 0.6)
		tgt = road.point_at(P.rp, ai.qs + look, clamp(lat, -6.5, 6.5))
		want = ps + clamp(dlong * 0.22, 5.0, 24.0)
		c.in_nitro = dlong > 110.0 and game.heat >= 3
	elif dlong > 4.5:
		var aim: Vector3 = P.global_position + P.linear_velocity * 0.3 - pf * 2.5 + pr * side * 2.5
		tgt = aim
		want = ps + clamp(dlong * 0.55, 3.0, 14.0)
	elif dlong > -5.0:
		if ai.cool <= 0.0 and game.heat >= 1:
			tgt = P.global_position + P.linear_velocity * 0.22 - pr * side * 2.2
			ai.ram_t += dt
			want = ps + 2.5
			if ai.ram_t > 1.3:
				ai.cool = rng.randf_range(1.2, 2.4) / (1.0 + game.heat * 0.12)
				ai.ram_t = 0.0
				if rng.randf() < 0.35:
					ai.side = -side
		else:
			tgt = P.global_position + pr * side * 6.0 + pf * 3.0
			want = ps - 1.0
	else:
		if ai.role == "block":
			tgt = road.point_at(P.rp, ai.qs + 16.0, P.rlat)
			want = ps - (8.0 if -dlong > 12.0 else 2.0)
		else:
			tgt = road.point_at(P.rp, ai.qs + 16.0, clamp(ai.qlat, -6.0, 6.0))
			want = ps - 9.0
	tgt = _avoid(c, tgt)
	c.top_speed = cop_top()
	want = min(want, c.nitro_speed if c.in_nitro else c.top_speed)
	c.in_steer = c.steer_to(tgt, 2.0, 0.1)
	c.in_throttle = clamp((want - c.speed) * 0.3, -1.0, 1.0)


func _avoid(c: Car, tgt: Vector3) -> Vector3:
	var f = c.fwd()
	var r = c.right()
	var best_fz = 999.0
	var obs_fx = 0.0
	for o in game.traffic.cars:
		if not is_instance_valid(o):
			continue
		var rel: Vector3 = o.global_position - c.global_position
		var fz = rel.dot(f)
		if fz < 0.0 or fz > 32.0:
			continue
		var fx = rel.dot(r)
		if abs(fx) < 2.7 and fz < best_fz:
			best_fz = fz
			obs_fx = fx
	if best_fz < 999.0:
		var tside = (tgt - c.global_position).dot(r)
		var shift = -sign(obs_fx) * 3.8
		if abs(obs_fx) < 0.6:
			shift = 3.8 * sign(tside) if tside != 0.0 else 3.8
		return tgt + r * shift * clamp(1.4 - best_fz / 32.0, 0.3, 1.0)
	return tgt


# ------------------------------------------------------------------ roadblocks

func _update_roadblocks() -> void:
	var P: Car = game.player
	for f in road.forks:
		if f.block == 0 or f.rb_spawned:
			continue
		var bp = f.main if f.block == 1 else f.ramp
		var s_rb: float = (f.s + RoadNet.RB_AFTER) if f.block == 1 else RoadNet.RB_AFTER
		if bp.length() < s_rb + 30.0:
			if bp.alive:
				road.extend(bp, s_rb + 40.0)
			if bp.length() < s_rb + 30.0:
				continue
		var pos: Vector3 = road.point_at(bp, s_rb, 0.0)
		if pos.distance_to(P.global_position) < 820.0:
			_spawn_roadblock(f, bp, s_rb)
	for i in range(roadblocks.size() - 1, -1, -1):
		var rb = roadblocks[i]
		if rb.pos.distance_to(P.global_position) > 1100.0:
			for c in rb.cars:
				if is_instance_valid(c):
					c.queue_free()
			if is_instance_valid(rb.root):
				rb.root.queue_free()
			roadblocks.remove_at(i)
		else:
			for c in rb.cars:
				if is_instance_valid(c) and not c.wrecked:
					c.in_throttle = -1.0 if abs(c.speed) > 0.5 else 0.0
					c.in_steer = 0.0


func _spawn_roadblock(f, bp, s: float) -> void:
	f.rb_spawned = true
	var th: float = road.heading_at(bp, s)
	var root = Node3D.new()
	add_child(root)
	var rb = {"fork": f, "path": bp, "s": s, "root": root, "cars": [], "pos": road.point_at(bp, s, 0.0), "passed": false}
	# cop cars angled across all lanes + both shoulders
	var lats = [-6.6, -2.2, 2.2, 6.6, 11.5, 15.5]
	for k in lats.size():
		var lat: float = lats[k] + rng.randf_range(-0.3, 0.3)
		var c = Car.new()
		c.setup(Car.Kind.PARKED, "police", 2600.0)
		add_child(c)
		var yaw_off = deg_to_rad(62.0 + rng.randf_range(-10, 10)) * (1.0 if k % 2 == 0 else -1.0)
		c.place(road.point_at(bp, s + rng.randf_range(-1.5, 1.5), lat), th + yaw_off, 0.0)
		c.top_speed = 0.0
		c.grip = 14.0
		c.ai = {"parked": true}
		c.impacted.connect(game.on_impact)
		rb.cars.append(c)
	# concrete/plastic barriers on the right verge, knockable
	for k in 5:
		var lat2 = 18.5 + k * 2.4
		_prop_body(root, "res://assets/roads/construction-barrier.glb", road.point_at(bp, s + rng.randf_range(-2, 2), lat2), th + PI * 0.5, 9.0, Vector3(2.0, 1.2, 0.5), 90.0)
	# taper of cones before the block
	for k in 10:
		var t = float(k) / 9.0
		var lat3: float = lerp(-6.0, 6.0, t)
		_prop_body(root, "res://assets/roads/construction-cone.glb", road.point_at(bp, s - 40.0 + t * 16.0, lat3), th, 8.0, Vector3(0.55, 0.75, 0.55), 6.0)
	# flashing light boards
	for lat4 in [-9.6, 9.6]:
		var m = Assets.scene("res://assets/roads/construction-light.glb").instantiate()
		m.scale = Vector3.ONE * 9.0
		root.add_child(m)
		m.global_position = road.point_at(bp, s - 8.0, lat4)
		m.rotation.y = -th
	# spike strip across the lanes
	var spike = Area3D.new()
	spike.collision_layer = 0
	spike.collision_mask = 1
	var cs = CollisionShape3D.new()
	var bx = BoxShape3D.new()
	bx.size = Vector3(RoadNet.HW * 2.0, 1.0, 1.4)
	cs.shape = bx
	spike.add_child(cs)
	var vis = MeshInstance3D.new()
	var bm = BoxMesh.new()
	bm.size = Vector3(RoadNet.HW * 2.0 - 1.0, 0.08, 0.7)
	vis.mesh = bm
	var sm = StandardMaterial3D.new()
	sm.albedo_color = Color(0.08, 0.08, 0.08)
	sm.metallic = 0.8
	vis.material_override = sm
	spike.add_child(vis)
	root.add_child(spike)
	spike.global_position = road.point_at(bp, s - 14.0, 0.0) + Vector3(0, 0.08, 0)
	spike.rotation.y = -th
	spike.body_entered.connect(_on_spike.bind(spike))
	roadblocks.append(rb)
	game.on_roadblock_spawned(rb)


func _prop_body(root: Node3D, path: String, pos: Vector3, yaw: float, sc: float, size: Vector3, mass_v: float) -> void:
	var b = RigidBody3D.new()
	b.mass = mass_v
	b.collision_layer = 4
	b.collision_mask = 1 | 2 | 4
	var m: Node3D = Assets.scene(path).instantiate()
	m.scale = Vector3.ONE * sc
	b.add_child(m)
	var cs = CollisionShape3D.new()
	var bx = BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	cs.position = Vector3(0, size.y * 0.5, 0)
	b.add_child(cs)
	root.add_child(b)
	b.global_position = pos
	b.rotation.y = -yaw


func _on_spike(body: Node, _spike: Area3D) -> void:
	if body is Car and body.kind != Car.Kind.PARKED and not body.tires_popped:
		body.tires_popped = true
		if body == game.player:
			game.juice.fire("spikes", body.global_position, 1.0, {"player": true})
			game.tele.count("spikes_hit")

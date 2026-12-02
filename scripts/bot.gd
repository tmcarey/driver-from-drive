class_name Bot
extends RefCounted
## Autopilot for the player car, used by sims, shots and perf runs.
## good   = reads signs, picks the clearest lane, uses nitro, dodges cops
## novice = slow reactions, noisy steering, sometimes takes the wrong branch
## idle   = holds throttle and its lane: proves the threats are real

var skill = "good"
var rng = RandomNumberGenerator.new()
var lane = 1
var fork_choice = {}
var _eval_t = 0.0
var _react: Array = []   # delayed outputs for novice
var _steer = 0.0
var _path = null
var _hint = 0
var _stuck = 0.0
var _rev = 0.0


func _init(p_skill: String, seed_v: int) -> void:
	skill = p_skill
	rng.seed = seed_v * 31 + 1


func drive(g, car: Car, dt: float) -> void:
	var road: RoadNet = g.road
	if car.rp == null:
		return
	if _path == null:
		_path = car.rp
		lane = clampi(int(round(car.rlat / RoadNet.LANE_W + 1.0)), 0, 2)
	# follow membership changes we didn't plan (e.g. pushed onto the other branch)
	if car.rp != _path and car.rp != null:
		if not (_path.fork != null and _path.fork.main == car.rp):
			_path = car.rp
	var q: Dictionary = road.project(_path, car.global_position, _hint)
	_hint = q.i
	var s: float = q.s
	# --- fork decisions
	for f in road.forks_ahead(_path, s, 520.0):
		if not fork_choice.has(f.id) and f.decided:
			var ramp = false
			match skill:
				"idle":
					ramp = false
				"good":
					ramp = f.block == 1 or f.final or (f.block == 0 and rng.randf() < 0.5)
				"novice":
					ramp = f.block == 1 or f.final or (f.block == 0 and rng.randf() < 0.4)
					if rng.randf() < 0.22:
						ramp = not ramp
			if f.block == 2 and skill == "good":
				ramp = false
			fork_choice[f.id] = ramp
		if fork_choice.get(f.id, false) and f.s - s < (-4.0 if skill == "good" else -12.0) and _path == f.main:
			_path = f.ramp
			_hint = 0
			lane = 0
			q = road.project(_path, car.global_position, 0)
			s = q.s
	# --- lane choice
	_eval_t -= dt
	var others: Array = g.all_cars()
	if skill != "idle" and _eval_t <= 0.0:
		_eval_t = 0.2 if skill == "good" else 0.8
		var best = -1e9
		var best_l = lane
		for L in 3:
			var clear = _clearance(car, road, _path, s, L, others)
			var score = clear - 9.0 * abs(L - lane)
			# drift toward the ramp-side lane before a chosen exit
			for f2 in road.forks_ahead(_path, s, 400.0):
				if fork_choice.get(f2.id, false) and L == 2 and f2.s - s < 320.0:
					score += 60.0
			if score > best:
				best = score
				best_l = L
		lane = best_l
	var spd: float = car.speed
	var look = 9.0 + abs(spd) * 0.38
	var lat = RoadNet.lane_lat(lane)
	# dodge a cop that is alongside (good only)
	if skill == "good":
		for c in g.police.chasing():
			var rel: Vector3 = c.global_position - car.global_position
			var fz = rel.dot(car.fwd())
			var fx = rel.dot(car.right())
			if abs(fz) < 6.0 and abs(fx) < 5.0:
				lat = clamp(car.rlat - sign(fx) * 3.0, -6.0, 6.0)
	var tgt: Vector3 = road.point_at(_path, s + look, lat)
	var st = car.steer_to(tgt, 1.9, 0.12)
	if skill == "novice":
		st += (rng.randf() - 0.5) * 0.25
		_steer = lerp(_steer, st, 1.0 - exp(-6.0 * dt))
		st = _steer
	car.in_steer = clamp(st, -1.0, 1.0)
	# --- throttle / brake
	var clear_now = _clearance(car, road, _path, s, lane, others)
	var thr = 1.0
	var ahead_v = _ahead_speed
	if skill != "idle":
		var closing: float = max(0.0, spd - ahead_v)
		var need: float = closing * closing / (2.0 * 11.0) + closing * 0.35 + 10.0
		if clear_now < need:
			thr = -1.0 if clear_now < need * 0.6 else 0.0
	# unstuck: stalled while trying to drive -> reverse out with opposite lock
	if abs(spd) < 3.0 and skill != "idle":
		_stuck += dt
		# stopped behind something: pick the clearest lane regardless of hysteresis and go
		if _stuck > 0.6:
			thr = 1.0
			_eval_t = 0.0
	else:
		_stuck = max(0.0, _stuck - dt)
	if _stuck > 1.0:
		_rev = 1.3
		_stuck = 0.0
	if _rev > 0.0:
		_rev -= dt
		thr = -1.0
		car.in_steer = -car.in_steer
	car.in_throttle = thr
	car.in_handbrake = false
	# nitro
	var curv: float = abs(road.curvature_at(_path, s + 60.0))
	if skill == "good":
		if car.in_nitro:
			car.in_nitro = clear_now > 80.0 and curv < 0.0022 and car.nitro > 0.02
		else:
			car.in_nitro = clear_now > 170.0 and curv < 0.0016 and car.nitro > 0.3 and spd > 30.0
	if skill == "novice":
		car.in_nitro = clear_now > 160.0 and car.nitro > 0.6 and rng.randf() < 0.5


var _ahead_speed = 0.0

func _clearance(car: Car, road: RoadNet, path, s: float, L: int, others: Array) -> float:
	var lat = RoadNet.lane_lat(L)
	var best = 220.0
	_ahead_speed = 0.0
	for o in others:
		if o == car or not is_instance_valid(o):
			continue
		if o.kind == Car.Kind.COP and not o.wrecked:
			continue
		var rel: Vector3 = o.global_position - car.global_position
		if rel.length() > 230.0:
			continue
		var oq: Dictionary = road.project(path, o.global_position, int((s + rel.dot(car.fwd())) / RoadNet.STEP))
		var ds: float = oq.s - s
		if ds < -3.0 or ds > best:
			continue
		if abs(oq.lat - lat) < 2.9:
			best = ds - o.half.z - car.half.z
			_ahead_speed = o.linear_velocity.dot(car.fwd())
	var rb: float = road.game.police.roadblock_s(path)
	if rb > 0.0 and rb - s > -5.0 and rb - s - 15.0 < best:
		best = rb - s - 15.0
		_ahead_speed = 0.0
	return best

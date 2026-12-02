class_name ChaseCam
extends Camera3D
## Camera rig with several shot types. In play the player picks one (C); while the autopilot is
## driving, the director cuts between them like a music video.

enum Shot { CHASE, LOW, SIDE, TRACKSIDE, AERIAL, FRONT }
const SHOT_NAMES = ["chase", "low", "side", "trackside", "aerial", "front"]

var car: Car
var hw: Highway
var shot := Shot.CHASE
var director := true
var _shot_t := 0.0
var _pos := Vector3.ZERO
var _look := Vector3.ZERO
var _track_pos := Vector3.ZERO
var _track_s := -1.0
var _side := 1.0
var _snap := true
var _rng := RandomNumberGenerator.new()
var _sway := 0.0
var _yaw := 0.0
var _grade := 0.0
var _side_h := 0.0
var _look_off := Vector3.ZERO
var _roll := 0.0


func _blocked(p: Vector3) -> bool:
	if car.traffic == null:
		return false
	for c in car.traffic.cars:
		if c.node.global_position.distance_to(p) < 6.5:
			return true
	return false


func setup(p_car: Car, p_hw: Highway) -> void:
	car = p_car
	hw = p_hw
	_rng.seed = 1234
	current = true
	near = 0.1
	far = 6000.0


func set_shot(s: int) -> void:
	shot = s
	_shot_t = 0.0
	_snap = true
	_track_s = -1.0
	_side_h = 0.0
	_side = 1.0 if _rng.randf() < 0.5 else -1.0


func next_shot() -> void:
	set_shot((shot + 1) % Shot.size())


func shift(off: Vector3) -> void:
	_pos -= off
	_look -= off
	_track_pos -= off
	global_position -= off


func tick(dt: float) -> void:
	_shot_t += dt
	_sway += dt
	if director and _shot_t > _shot_len():
		var order = [Shot.CHASE, Shot.SIDE, Shot.TRACKSIDE, Shot.LOW, Shot.AERIAL, Shot.CHASE, Shot.FRONT, Shot.TRACKSIDE]
		var cur = order.find(shot)
		set_shot(order[(cur + 1) % order.size()])
	var r = hw.main
	var th = hw.heading_at(r, car.s)
	var cp = car.global_position
	var g = hw.grade_at(r, car.s)
	# car-relative shots use a smoothed heading frame so the rig never lags behind at speed
	var car_yaw = th + car._yaw_off
	_yaw = car_yaw if _snap else lerp_angle(_yaw, car_yaw, 1.0 - exp(-3.2 * dt))
	_grade = g if _snap else lerp(_grade, g, 1.0 - exp(-3.0 * dt))
	var fwd = Highway.dir(_yaw)
	var rgt = Highway.rgt(_yaw)
	var want_pos: Vector3
	var want_look: Vector3
	var fov_t := 58.0
	var rel := true
	match shot:
		Shot.CHASE:
			want_pos = cp - fwd * 6.4 + Vector3.UP * (2.0 - 6.4 * _grade) - rgt * 0.9
			want_look = cp + fwd * 9.0 + Vector3.UP * (0.55 + 9.0 * _grade)
			fov_t = 50.0 + (car.speed - 30.0) * 0.22
		Shot.LOW:
			want_pos = cp - fwd * 5.8 + Vector3.UP * (0.8 - 5.8 * _grade) - rgt * 1.15
			want_look = cp + fwd * 6.0 + Vector3.UP * (0.85 + 6.0 * _grade) + rgt * 0.3
			fov_t = 58.0
		Shot.SIDE:
			var sd = -sign(car.lat) if abs(car.lat) > 0.5 else _side
			want_pos = cp + rgt * sd * 7.6 + fwd * (0.6 + sin(_shot_t * 0.3) * 1.4) + Vector3.UP * 1.3
			# rise over any car that would block the lens
			_side_h = lerp(_side_h, 3.6 if _blocked(want_pos) or _blocked((want_pos + cp) * 0.5) else 0.0, 1.0 - exp(-3.0 * dt))
			want_pos += Vector3.UP * _side_h
			want_look = cp + Vector3.UP * 1.9
			fov_t = 44.0
		Shot.TRACKSIDE:
			rel = false
			if _track_s < 0.0 or car.s > _track_s + 35.0:
				_track_s = car.s + car.speed * _rng.randf_range(3.9, 4.4)
				var side = 1.0 if _rng.randf() < 0.5 else -1.0
				# sit midway between this side's lamp poles (every 32 m, sides offset by 16 m)
				var pole_off = 16.0 if side > 0.0 else 0.0
				_track_s = round((_track_s - pole_off) / 32.0) * 32.0 + pole_off
				_track_pos = hw.pos_at(r, _track_s, side * (Highway.HW - 0.9)) + Vector3.UP * _rng.randf_range(0.9, 2.4)
				_snap = true
			_side_h = lerp(_side_h, 5.0 if _blocked(_track_pos) else 0.0, 1.0 - exp(-4.0 * dt))
			want_pos = _track_pos + Vector3.UP * _side_h
			want_look = cp + Vector3.UP * 0.8
			var d = _track_pos.distance_to(cp)
			fov_t = clamp(950.0 / max(d, 1.0), 7.0, 50.0)
		Shot.AERIAL:
			want_pos = cp - fwd * 26.0 + rgt * _side * 9.0 + Vector3.UP * 8.5
			want_look = cp + fwd * 70.0 + Vector3.UP * 2.0
			fov_t = 50.0
		Shot.FRONT:
			want_pos = cp + fwd * 7.5 + Vector3.UP * 1.3 + rgt * _side * 1.6
			_side_h = lerp(_side_h, 3.2 if _blocked(want_pos) or _blocked(cp + fwd * 4.0 + rgt * _side * 3.7) else 0.0, 1.0 - exp(-3.0 * dt))
			want_pos += Vector3.UP * _side_h
			want_look = cp + Vector3.UP * 0.65
			fov_t = 48.0
	if _snap or rel:
		_pos = want_pos
		# smooth the aim in car-relative space so it never trails the car at speed
		_look_off = (want_look - cp) if _snap else _look_off.lerp(want_look - cp, 1.0 - exp(-14.0 * dt))
		_look = cp + _look_off
		_snap = false
	else:
		_pos = want_pos
		_look = _look.lerp(want_look, 1.0 - exp(-10.0 * dt))
	# handheld float
	var sway = Vector3(sin(_sway * 0.7), sin(_sway * 0.53 + 1.0), 0.0) * 0.03
	global_position = _pos + sway
	if global_position.distance_to(_look) > 0.01:
		look_at(_look, Vector3.UP)
		# lean into bends like a hand-held camera car
		var k = hw.curv_at(r, car.s)
		_roll = lerp(_roll, clamp(-k * car.speed * car.speed * 0.006, -0.07, 0.07) if shot == Shot.CHASE or shot == Shot.LOW else 0.0, 1.0 - exp(-2.0 * dt))
		rotate_object_local(Vector3(0, 0, 1), _roll)
	fov = lerp(fov, fov_t, 1.0 - exp(-4.0 * dt)) if shot != Shot.TRACKSIDE else fov_t


func _shot_len() -> float:
	match shot:
		Shot.TRACKSIDE:
			return 7.0
		Shot.SIDE, Shot.FRONT:
			return 7.5
		Shot.AERIAL:
			return 9.0
		_:
			return 11.0

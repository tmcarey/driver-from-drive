class_name Car
extends Node3D
## The hero car. Rides the main road in road space (s along, lat across), so there is nothing to crash
## into and no way to fail: steering eases between lanes, the parapets gently push back, throttle and
## brake just change cruising speed. An autopilot takes over when the player lets go.

const V_MIN := 14.0
const V_MAX := 64.0
const V_CRUISE := 38.0

var hw: Highway
var traffic = null
var s := 30.0
var lat := Highway.lane_lat(1)
var lat_v := 0.0
var speed := V_CRUISE
var target_speed := V_CRUISE
var autopilot := true
var steer_in := 0.0
var throttle_in := 0.0
var body: Node3D
var wheels: Node3D
var _roll := 0.0
var _pitch := 0.0
var _yaw_off := 0.0
var _ap_lane := 1
var _ap_t := 0.0
var _ap_speed_t := 0.0
var _wheel_ang := 0.0
var bump := 0.0


func setup(p_hw: Highway) -> void:
	hw = p_hw
	var m = CarModel.build(Color(0.42, 0.015, 0.035), CarModel.Kind.COUPE, true)
	add_child(m)
	body = m.get_node("body")
	wheels = m.get_node("wheels")


func tick(dt: float) -> void:
	var lim = Highway.HW - 1.05
	if autopilot:
		_autopilot(dt)
	else:
		if throttle_in > 0.05:
			target_speed = min(V_MAX, target_speed + throttle_in * 16.0 * dt)
		elif throttle_in < -0.05:
			target_speed = max(V_MIN, target_speed + throttle_in * 28.0 * dt)
	var acc = 6.0 if target_speed > speed else 12.0
	speed = move_toward(speed, target_speed, acc * dt)
	# lateral: steering sets a lateral speed target, scaled down at low speed
	var want_v: float
	if autopilot:
		var tgt = Highway.lane_lat(_ap_lane)
		want_v = clamp((tgt - lat) * 1.1, -4.5, 4.5)
	else:
		want_v = steer_in * lerp(4.0, 8.0, clamp(speed / V_MAX, 0.0, 1.0))
	lat_v = lerp(lat_v, want_v, 1.0 - exp(-4.5 * dt))
	var nl = lat + lat_v * dt
	if traffic != null:
		for c in traffic.cars:
			if abs(c.s - s) < 5.2 and abs(c.lat - nl) < 2.1 and abs(c.lat - nl) < abs(c.lat - lat):
				nl = lat
				lat_v *= -0.1
				break
	lat = nl
	if abs(lat) > lim:
		lat = sign(lat) * lim
		if sign(lat_v) == sign(lat):
			bump = max(bump, abs(lat_v) * 0.15)
			lat_v = -lat_v * 0.2
	# gentle push-back from slower traffic (no damage, no fail)
	if traffic != null:
		var hit = traffic.blocking(s, lat, 5.0)
		if hit != null and speed > hit.speed:
			speed = lerp(speed, hit.speed, 1.0 - exp(-6.0 * dt))
	s += speed * dt
	if traffic != null:
		for c in traffic.cars:
			var ds = c.s - s
			if abs(c.lat - lat) < 2.0 and ds < 5.0 and ds > -1.0:
				s = c.s - 5.0
				speed = min(speed, c.speed)
	_place(dt)
	bump = move_toward(bump, 0.0, dt * 2.0)


func _place(dt: float) -> void:
	var r = hw.main
	var p = hw.pos_at(r, s, lat)
	var th = hw.heading_at(r, s)
	var g = hw.grade_at(r, s)
	var yaw_off = atan2(lat_v, max(speed, 1.0))
	_yaw_off = lerp(_yaw_off, yaw_off, 1.0 - exp(-8.0 * dt))
	global_position = p
	rotation = Vector3(atan(g), -(th + _yaw_off), 0.0)
	# body roll from lateral acceleration + road curvature, a touch of squat/dive
	var k = hw.curv_at(r, s)
	var lat_acc = speed * speed * k + (lat_v - _last_lat_v) / max(dt, 1e-3)
	_last_lat_v = lat_v
	_roll = lerp(_roll, clamp(lat_acc * 0.012, -0.06, 0.06), 1.0 - exp(-5.0 * dt))
	_pitch = lerp(_pitch, clamp((target_speed - speed) * 0.004, -0.03, 0.03), 1.0 - exp(-4.0 * dt))
	body.rotation = Vector3(_pitch, 0.0, _roll)
	body.position.y = sin(s * 0.9) * 0.004 + sin(s * 2.3) * 0.002 + bump * sin(s * 6.0) * 0.05
	_wheel_ang -= speed * dt / 0.31
	for h in wheels.get_children():
		h.get_child(0).rotation.x = _wheel_ang

var _last_lat_v := 0.0


func _autopilot(dt: float) -> void:
	_ap_t -= dt
	_ap_speed_t -= dt
	if _ap_speed_t <= 0.0:
		_ap_speed_t = randf_range(8.0, 18.0)
		target_speed = randf_range(32.0, 50.0)
	if traffic != null:
		var ahead = traffic.blocking(s, Highway.lane_lat(_ap_lane), 70.0)
		if ahead != null and ahead.speed < target_speed - 2.0:
			var best = -1
			var best_gap = 0.0
			for l in [_ap_lane - 1, _ap_lane + 1]:
				if l < 0 or l >= Highway.LANES:
					continue
				var g = traffic.lane_gap(s, Highway.lane_lat(l))
				if g > best_gap:
					best_gap = g
					best = l
			if best >= 0 and best_gap > 45.0:
				_ap_lane = best
				_ap_t = randf_range(4.0, 9.0)
	if _ap_t <= 0.0:
		_ap_t = randf_range(6.0, 14.0)
		var l = clampi(_ap_lane + (1 if randf() < 0.5 else -1), 0, Highway.LANES - 1)
		if traffic == null or traffic.lane_gap(s, Highway.lane_lat(l)) > 40.0:
			_ap_lane = l


func nearest_lane() -> int:
	var best = 0
	for l in range(Highway.LANES):
		if abs(Highway.lane_lat(l) - lat) < abs(Highway.lane_lat(best) - lat):
			best = l
	return best

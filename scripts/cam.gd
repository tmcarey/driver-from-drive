class_name ChaseCam
extends Camera3D
## Chase camera: speed-scaled distance/height/FOV, drift-aware yaw lag, trauma shake, FOV kicks.

var target: Car = null
var trauma = 0.0
var max_trauma_hold = 0.0
var _hold = 0.0
var yaw = 0.0
var fov_kick = 0.0
var base_fov = 68.0
var shake_scale = 1.0
var noise = FastNoiseLite.new()
var _t = 0.0
var _initialized = false
var cinematic = false   # used by --shots for alternate angles
var cine_offset = Vector3.ZERO
var _lag = 0.0
var _lag_v = 0.0
var focus_target: Node3D = null   # takedown cam: briefly frame a crashing car
var focus_left = 0.0
var focus_from = Vector3.ZERO
var _last_focus = -100.0


## Burnout-style takedown cam: if the event is out of view, cut to it for a moment (unscaled seconds).
func focus(n: Node3D, dur: float) -> bool:
	if n == null or not is_instance_valid(n) or _t - _last_focus < 8.0:
		return false
	var on_screen = not is_position_behind(n.global_position) and get_viewport().get_visible_rect().has_point(unproject_position(n.global_position))
	if on_screen and global_position.distance_to(n.global_position) < 60.0:
		return false
	focus_target = n
	focus_left = dur
	_last_focus = _t
	var side = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
	focus_from = side * 9.0 + Vector3.UP * 3.5
	return true


func _ready() -> void:
	noise.frequency = 2.2
	noise.seed = 4
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	doppler_tracking = Camera3D.DOPPLER_TRACKING_IDLE_STEP
	near = 0.2
	far = 1400.0
	fov = base_fov
	current = true


func add_trauma(a: float) -> void:
	trauma = clamp(trauma + a, 0.0, 1.0)


func kick_fov(deg: float) -> void:
	fov_kick = max(fov_kick, deg)


func snap() -> void:
	_initialized = false


func _process(dt: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var udt = dt / max(Engine.time_scale, 0.01)
	_t += udt
	var xf = target.get_global_transform_interpolated()
	var f = -xf.basis.z
	f.y = 0.0
	f = f.normalized()
	var car_yaw = atan2(f.x, -f.z)
	var v = target.linear_velocity
	v.y = 0.0
	var spd = v.length()
	var tgt_yaw = car_yaw
	if spd > 6.0 and not target.wrecked:
		var vel_yaw = atan2(v.x, -v.z)
		if target.speed > 0.0:
			tgt_yaw = lerp_angle(car_yaw, vel_yaw, 0.45)
	if not _initialized:
		yaw = tgt_yaw
		_initialized = true
	yaw = lerp_angle(yaw, tgt_yaw, 1.0 - exp(-5.5 * dt))
	var k: float = clamp(spd / 60.0, 0.0, 1.3)
	# longitudinal lag spring: camera drops back on boost, catches up on braking
	_lag_v += ((target.long_accel * 0.045 - _lag) * 30.0 - _lag_v * 9.0) * dt
	_lag += _lag_v * dt
	_lag = clamp(_lag, -1.5, 2.5)
	var dist = 6.8 + 2.2 * k + _lag
	var h = 2.5 + 0.45 * k
	var d = Vector3(sin(yaw), 0, -cos(yaw))
	var car_pos = xf.origin
	if target.wrecked:
		car_pos = target.global_position
	var pos = car_pos - d * dist + Vector3.UP * h
	var look = car_pos + d * 9.0 + Vector3.UP * 1.1
	if cinematic:
		var r = Vector3(cos(yaw), 0, sin(yaw))
		pos = car_pos + r * cine_offset.x + Vector3.UP * cine_offset.y + d * cine_offset.z
		look = car_pos + Vector3.UP * 1.0 + d * 2.0
	if focus_left > 0.0 and focus_target != null and is_instance_valid(focus_target):
		focus_left -= udt
		var fp = focus_target.global_position
		pos = fp + focus_from
		look = fp + Vector3.UP * 0.8
		if focus_left <= 0.0:
			_initialized = false
	global_position = pos
	look_at(look, Vector3.UP)
	# shake
	var tr = trauma * trauma * shake_scale
	if trauma >= 0.9:
		_hold += udt
		max_trauma_hold = max(max_trauma_hold, _hold)
	else:
		_hold = 0.0
	trauma = max(0.0, trauma - udt * 1.4)
	var ambient: float = clamp((spd - 35.0) / 40.0, 0.0, 1.0) * 0.012 + (0.02 if target.offroad and spd > 8.0 else 0.0)
	rotate_object_local(Vector3.RIGHT, (noise.get_noise_2d(_t * 60.0, 0.0) * (0.06 * tr) + noise.get_noise_2d(_t * 25.0, 7.0) * ambient))
	rotate_object_local(Vector3.UP, noise.get_noise_2d(_t * 60.0, 50.0) * 0.06 * tr + noise.get_noise_2d(_t * 25.0, 17.0) * ambient * 0.5)
	rotate_object_local(Vector3.FORWARD, noise.get_noise_2d(_t * 60.0, 100.0) * 0.08 * tr)
	# fov
	fov_kick = move_toward(fov_kick, 0.0, udt * 18.0)
	var nitro_add = 9.0 if target.using_nitro else 0.0
	var tgt_fov = base_fov + 20.0 * clamp(spd / 65.0, 0.0, 1.2) + nitro_add + fov_kick
	fov = lerp(fov, tgt_fov, 1.0 - exp(-6.0 * udt))

class_name Car
extends RigidBody3D
## Shared arcade vehicle for the player, traffic, cops and parked roadblock cars.
## Planar physics: Y position and X/Z rotation are locked, so collisions stay physical in 2D
## and the tire model is hand-authored. Wrecked cars unlock and tumble.

enum Kind { PLAYER, TRAFFIC, COP, PARKED }

const KIT_SCALE := 1.6

signal impacted(car: Car, other: Node, dv: float, point: Vector3)

var kind = Kind.TRAFFIC
var model_name = "sedan"

# --- inputs (set by controllers every physics frame)
var in_throttle = 0.0   # -1..1
var in_steer = 0.0      # -1..1, + = right
var in_handbrake = false
var in_nitro = false

# --- tuning
var top_speed = 52.0
var nitro_speed = 68.0
var accel = 10.0
var brake_decel = 13.5
var grip = 9.0
var drift_grip = 1.1
var max_yaw = 2.0
var steer_resp = 14.0
var hb_yaw_mult = 1.55
var nitro_drain = 0.22
var infinite_nitro = false

# --- state
var nitro = 0.45
var health = 100.0
var max_health = 100.0
var wrecked = false
var wreck_t = 0.0
var tires_popped = false
var offroad = false
var drifting = false
var drift_t = 0.0
var slip_deg = 0.0
var using_nitro = false
var stun = 0.0
var speed = 0.0         # forward speed (m/s)
var long_accel = 0.0
var lat_accel = 0.0
var half = Vector3(1.2, 0.8, 2.05)

# road membership (maintained by RoadNet.update_membership)
var rp = null            # RoadPath
var ri = 0
var rs = 0.0
var rlat = 0.0
var on_road = true

# AI scratch (used by traffic/police)
var ai = {}

var _v_exp = Vector3.ZERO
var _have_exp = false
var _steer_vis = 0.0
var _roll = 0.0
var _roll_v = 0.0
var _pitch = 0.0
var _pitch_v = 0.0
var _prev_vf = 0.0
var body_pivot: Node3D
var model: Node3D
var wheels: Array = []   # [node, is_front, base_rot]
var lights: Array = []   # police light bars [OmniLight3D, MeshInstance3D, phase]
var brake_lights: Array = []
var siren: AudioStreamPlayer3D
var light_t = 0.0


func setup(p_kind: int, p_model: String, p_mass: float) -> void:
	kind = p_kind
	model_name = p_model
	mass = p_mass
	gravity_scale = 0.0
	axis_lock_linear_y = true
	axis_lock_angular_x = true
	axis_lock_angular_z = true
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	contact_monitor = true
	max_contacts_reported = 4
	can_sleep = false
	continuous_cd = kind == Kind.PLAYER
	var pm = PhysicsMaterial.new()
	pm.friction = 0.35
	pm.bounce = 0.15
	physics_material_override = pm
	collision_layer = 1
	collision_mask = 1 | 2

	body_pivot = Node3D.new()
	body_pivot.name = "BodyPivot"
	add_child(body_pivot)
	model = Assets.car_scene(p_model).instantiate()
	model.scale = Vector3.ONE * KIT_SCALE
	model.rotation.y = PI  # Kenney cars face +Z; our forward is -Z
	body_pivot.add_child(model)

	var ab = Assets.car_aabb(p_model)
	half = Vector3(ab.size.x * 0.5 * KIT_SCALE * 0.92, ab.size.y * 0.5 * KIT_SCALE, ab.size.z * 0.5 * KIT_SCALE * 0.96)
	var cs = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(half.x * 2.0, half.y * 1.6, half.z * 2.0)
	cs.shape = box
	cs.position = Vector3(0, half.y * 0.85 + 0.08, 0)
	add_child(cs)

	for w in model.get_children():
		var nm = String(w.name)
		if nm.begins_with("wheel"):
			wheels.append([w, nm.contains("front"), w.rotation])
		elif nm == "body":
			pass
	if kind == Kind.COP or kind == Kind.PARKED and p_model == "police":
		_add_light_bar()
	_add_tail_lights()
	body_entered.connect(_on_body_entered)


func _add_light_bar() -> void:
	var colors = [Color(1.0, 0.08, 0.05), Color(0.1, 0.3, 1.0)]
	for i in 2:
		var l = OmniLight3D.new()
		l.light_color = colors[i]
		l.omni_range = 14.0
		l.light_energy = 0.0
		l.shadow_enabled = false
		l.position = Vector3((-0.45 if i == 0 else 0.45), half.y * 2.0 + 0.5, 0.1)
		body_pivot.add_child(l)
		var m = MeshInstance3D.new()
		var bm = BoxMesh.new()
		bm.size = Vector3(0.55, 0.18, 0.3)
		m.mesh = bm
		var mat = StandardMaterial3D.new()
		mat.albedo_color = colors[i]
		mat.emission_enabled = true
		mat.emission = colors[i]
		mat.emission_energy_multiplier = 0.0
		m.material_override = mat
		m.position = Vector3((-0.32 if i == 0 else 0.32), half.y * 2.0 + 0.05, 0.1)
		body_pivot.add_child(m)
		lights.append([l, mat, float(i)])


func _add_tail_lights() -> void:
	for i in 2:
		var m = MeshInstance3D.new()
		var bm = BoxMesh.new()
		bm.size = Vector3(0.38, 0.14, 0.06)
		m.mesh = bm
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.5, 0.02, 0.02)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.05, 0.02)
		mat.emission_energy_multiplier = 0.6
		m.material_override = mat
		m.position = Vector3((-1 if i == 0 else 1) * half.x * 0.72, half.y * 0.95, half.z * 1.0)
		body_pivot.add_child(m)
		brake_lights.append(mat)


func fwd() -> Vector3:
	var f = -global_basis.z
	f.y = 0.0
	return f.normalized()


func right() -> Vector3:
	var r = global_basis.x
	r.y = 0.0
	return r.normalized()


func heading() -> float:
	var f = fwd()
	return atan2(f.x, -f.z)


## Pure-pursuit steering toward a world point, with yaw-rate damping. Returns -1..1 (+ = right).
func steer_to(tgt: Vector3, gain: float = 2.2, damp: float = 0.12) -> float:
	var rel = tgt - global_position
	var fz = rel.dot(fwd())
	var fx = rel.dot(right())
	var ang = atan2(fx, max(fz, 0.5))
	return clamp(ang * gain + angular_velocity.y * damp, -1.0, 1.0)


func place(pos: Vector3, th: float, spd: float) -> void:
	global_position = Vector3(pos.x, 0.0, pos.z)
	rotation = Vector3(0, -th, 0)
	var d = Vector3(sin(th), 0, -cos(th))
	linear_velocity = d * spd
	angular_velocity = Vector3.ZERO
	_v_exp = linear_velocity
	_have_exp = true
	speed = spd
	_prev_vf = spd
	reset_physics_interpolation()


func _on_body_entered(_b: Node) -> void:
	pass


func _physics_process(dt: float) -> void:
	if freeze:
		return
	var v = linear_velocity
	# --- collision detection from unexplained velocity change
	if _have_exp and not wrecked:
		var dvv = v - _v_exp
		dvv.y = 0.0
		var dv = dvv.length()
		if dv > 1.5:
			var other: Node = null
			var bodies = get_colliding_bodies()
			if bodies.size() > 0:
				other = bodies[0]
			var pt = global_position - dvv.normalized() * half.z * 0.7 + Vector3(0, 0.8, 0)
			if dv > 4.0:
				stun = max(stun, clamp((dv - 4.0) * 0.06, 0.0, 0.9))
			impacted.emit(self, other, dv, pt)
	if wrecked:
		wreck_t += dt
		_have_exp = false
		return

	var f = fwd()
	var r = right()
	var vf = v.dot(f)
	var vl = v.dot(r)
	var ctrl = 1.0
	if stun > 0.0:
		stun -= dt
		ctrl = 0.18
	var thr = in_throttle
	var st = in_steer
	var hb = in_handbrake
	if tires_popped:
		st += sin(Time.get_ticks_msec() * 0.009) * 0.25

	# --- longitudinal
	var tgt_top = top_speed
	using_nitro = in_nitro and (nitro > 0.0 or infinite_nitro) and thr > -0.1
	if using_nitro:
		tgt_top = nitro_speed
		if not infinite_nitro:
			nitro = max(0.0, nitro - nitro_drain * dt)
	if tires_popped:
		tgt_top = min(tgt_top, 24.0)
	if offroad:
		tgt_top = min(tgt_top, 30.0)
	var a = 0.0
	var eff_thr = thr
	if using_nitro:
		eff_thr = max(thr, 1.0)
	if eff_thr > 0.01:
		if vf < -1.0:
			a = brake_decel * eff_thr
		else:
			var x: float = clamp(vf / tgt_top, 0.0, 1.25)
			a = accel * eff_thr * (1.0 - x * x) * (1.7 if using_nitro else 1.0)
	elif eff_thr < -0.01:
		if vf > 1.0:
			a = -brake_decel * -eff_thr
		else:
			a = -accel * 0.6 * -eff_thr * (1.0 - clamp(-vf / 12.0, 0.0, 1.0))
	# drag / rolling
	a -= sign(vf) * (0.25 + 0.00035 * vf * vf)
	if offroad:
		a -= sign(vf) * (2.5 + 0.0025 * vf * vf)
	if hb:
		a -= sign(vf) * 3.0
	var vf_new = vf + a * dt
	if sign(vf_new) != sign(vf) and abs(eff_thr) < 0.01:
		vf_new = 0.0

	# --- lateral grip
	var g = grip
	if hb:
		g = drift_grip
	elif drifting and thr > 0.3:
		g = lerp(drift_grip, grip, clamp(drift_t * 0.9, 0.25, 1.0)) * 0.55
	if offroad:
		g *= 0.6
	if tires_popped:
		g *= 0.5
	var vl_new = vl * exp(-g * dt)
	var lost: float = abs(vl) - abs(vl_new)
	if drifting or hb:
		vf_new += lost * 0.55 * sign(vf_new)
	v = f * vf_new + r * vl_new
	v.y = 0.0
	linear_velocity = v

	long_accel = (vf_new - _prev_vf) / max(dt, 1e-4)
	_prev_vf = vf_new
	speed = vf_new

	# --- steering -> yaw rate
	var sp: float = abs(vf_new)
	var auth: float = clamp(sp / 7.0, 0.0, 1.0) * (1.0 - 0.62 * clamp(sp / 62.0, 0.0, 1.0))
	var yaw_t = -st * max_yaw * auth * (1.0 if vf_new >= -0.5 else -1.0)
	if hb:
		yaw_t *= hb_yaw_mult
	elif drifting:
		yaw_t *= 1.25
	var w = angular_velocity.y
	w = lerp(w, yaw_t, 1.0 - exp(-steer_resp * ctrl * dt))
	angular_velocity = Vector3(0, w, 0)
	lat_accel = w * vf_new

	# --- drift state
	var spd2 = Vector2(vf_new, vl_new).length()
	slip_deg = rad_to_deg(atan2(abs(vl_new), max(abs(vf_new), 0.1)))
	var was = drifting
	drifting = spd2 > 13.0 and slip_deg > 9.0
	if drifting:
		drift_t += dt
	else:
		drift_t = 0.0
	if drifting and not was and kind == Kind.PLAYER:
		ai["drift_started"] = true

	_v_exp = linear_velocity
	_have_exp = true


func _process(dt: float) -> void:
	# --- visual body roll / pitch springs
	var rt: float = clamp(-lat_accel * 0.0065, -0.13, 0.13)
	var pt: float = clamp(long_accel * 0.006, -0.08, 0.08)
	if wrecked:
		rt = 0.0
		pt = 0.0
	_roll_v += ((rt - _roll) * 160.0 - _roll_v * 14.0) * dt
	_roll += _roll_v * dt
	_pitch_v += ((pt - _pitch) * 160.0 - _pitch_v * 14.0) * dt
	_pitch += _pitch_v * dt
	if body_pivot:
		body_pivot.rotation = Vector3(_pitch, 0, _roll)
	_steer_vis = lerp(_steer_vis, in_steer, 1.0 - exp(-12.0 * dt))
	for w in wheels:
		var node: Node3D = w[0]
		node.rotate_object_local(Vector3.RIGHT, speed * dt / 0.48)
		if w[1]:
			var e = node.rotation
			e.y = -_steer_vis * 0.45
			node.rotation = e
	light_t += dt
	for L in lights:
		var on = fmod(light_t * 3.2 + L[2] * 0.5, 1.0) < 0.5
		var strobe = fmod(light_t * 14.0, 1.0) < 0.6
		var e = 9.0 if (on and strobe and not wrecked) else 0.0
		L[0].light_energy = e * 0.9
		L[1].emission_energy_multiplier = e * 1.6 + 0.2
	var braking = in_throttle < -0.1 or in_handbrake
	for m in brake_lights:
		m.emission_energy_multiplier = 5.0 if braking else 0.7


func apply_damage(amount: float) -> void:
	if wrecked:
		return
	health -= amount


func wreck(impulse_dir: Vector3, power: float) -> void:
	if wrecked:
		return
	wrecked = true
	wreck_t = 0.0
	axis_lock_linear_y = false
	axis_lock_angular_x = false
	axis_lock_angular_z = false
	gravity_scale = 2.2
	linear_damp = 0.25
	angular_damp = 0.4
	var up = Vector3.UP * (power * 0.25 + 4.0)
	apply_central_impulse((impulse_dir * power * 0.35 + up) * mass)
	apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-0.5, 0.5), randf_range(-1, 1)).normalized() * mass * power * 0.7)
	in_throttle = 0.0
	in_steer = 0.0
	if siren:
		siren.stop()

class_name Fx
extends Node3D
## Visual effects: pooled sparks/smoke bursts, debris, flashes, tyre smoke, skid marks, nitro flame, wreck fire.

var game = null
var spark_pool: Array = []
var puff_pool: Array = []
var _spark_i = 0
var _puff_i = 0
var debris: Array = []
var flashes: Array = []
var skid_mm: MultiMesh
var _skid_i = 0
const SKID_MAX := 2400
var debris_names = ["debris-bumper", "debris-door", "debris-plate-a", "debris-plate-b", "debris-plate-small-a", "debris-tire", "debris-spoiler-a", "debris-bolt", "debris-door-window"]
var tracked: Array = []   # per car continuous effects
var counts = {"sparks": 0, "debris": 0, "puffs": 0, "skids": 0}


func _ready() -> void:
	for i in 10:
		var p = _particles(Assets.tex("spark_01"), Color(1.0, 0.75, 0.35) * 4.0, 60, 0.5, true, "spark")
		add_child(p)
		spark_pool.append(p)
	for i in 6:
		var p = _particles(Assets.tex("smoke_04"), Color(0.55, 0.53, 0.5, 0.55), 24, 1.6, true, "puff")
		add_child(p)
		puff_pool.append(p)
	# skid marks
	skid_mm = MultiMesh.new()
	skid_mm.transform_format = MultiMesh.TRANSFORM_3D
	var qm = PlaneMesh.new()
	qm.size = Vector2(1, 1)
	var sm = StandardMaterial3D.new()
	sm.albedo_color = Color(0.03, 0.03, 0.03, 0.55)
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.material = sm
	skid_mm.mesh = qm
	skid_mm.instance_count = SKID_MAX
	skid_mm.visible_instance_count = 0
	var mmi = MultiMeshInstance3D.new()
	mmi.multimesh = skid_mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _particles(tex: Texture2D, col: Color, amount: int, life: float, one_shot: bool, kind: String) -> GPUParticles3D:
	var p = GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = one_shot
	p.explosiveness = 0.95 if one_shot else 0.0
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 30, 60))
	var pm = ParticleProcessMaterial.new()
	var qm = QuadMesh.new()
	var mat = StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.albedo_color = col
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.disable_receive_shadows = true
	match kind:
		"spark":
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 75.0
			pm.initial_velocity_min = 6.0
			pm.initial_velocity_max = 20.0
			pm.gravity = Vector3(0, -18, 0)
			pm.scale_min = 0.15
			pm.scale_max = 0.4
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			qm.size = Vector2(0.5, 0.5)
			var g = Gradient.new()
			g.set_color(0, Color(1, 1, 1, 1))
			g.set_color(1, Color(1, 0.3, 0.05, 0))
			var gt = GradientTexture1D.new()
			gt.gradient = g
			pm.color_ramp = gt
		"puff":
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 60.0
			pm.initial_velocity_min = 1.0
			pm.initial_velocity_max = 4.0
			pm.gravity = Vector3(0, 1.2, 0)
			pm.scale_min = 2.0
			pm.scale_max = 4.0
			pm.damping_min = 1.0
			pm.damping_max = 2.0
			qm.size = Vector2(1.6, 1.6)
			var g2 = Gradient.new()
			g2.set_color(0, Color(1, 1, 1, 0.8))
			g2.set_color(1, Color(1, 1, 1, 0))
			var gt2 = GradientTexture1D.new()
			gt2.gradient = g2
			pm.color_ramp = gt2
			var sc = Curve.new()
			sc.add_point(Vector2(0, 0.4))
			sc.add_point(Vector2(1, 1.6))
			var sct = CurveTexture.new()
			sct.curve = sc
			pm.scale_curve = sct
		"tire":
			pm.direction = Vector3(0, 1, 0.6)
			pm.spread = 30.0
			pm.initial_velocity_min = 1.0
			pm.initial_velocity_max = 3.0
			pm.gravity = Vector3(0, 0.8, 0)
			pm.scale_min = 1.5
			pm.scale_max = 3.0
			pm.damping_min = 2.0
			pm.damping_max = 3.0
			qm.size = Vector2(1.5, 1.5)
			var g3 = Gradient.new()
			g3.set_color(0, Color(1, 1, 1, 0.6))
			g3.set_color(1, Color(1, 1, 1, 0))
			var gt3 = GradientTexture1D.new()
			gt3.gradient = g3
			pm.color_ramp = gt3
			var sc3 = Curve.new()
			sc3.add_point(Vector2(0, 0.5))
			sc3.add_point(Vector2(1, 2.2))
			var sct3 = CurveTexture.new()
			sct3.curve = sc3
			pm.scale_curve = sct3
		"flame":
			pm.direction = Vector3(0, 0, 1)
			pm.spread = 8.0
			pm.initial_velocity_min = 4.0
			pm.initial_velocity_max = 7.0
			pm.gravity = Vector3.ZERO
			pm.scale_min = 0.5
			pm.scale_max = 0.9
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			qm.size = Vector2(0.8, 0.8)
			var g4 = Gradient.new()
			g4.set_color(0, Color(0.6, 0.85, 1.0, 1))
			g4.set_color(1, Color(0.2, 0.2, 1.0, 0))
			var gt4 = GradientTexture1D.new()
			gt4.gradient = g4
			pm.color_ramp = gt4
		"fire":
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 20.0
			pm.initial_velocity_min = 2.0
			pm.initial_velocity_max = 4.0
			pm.gravity = Vector3(0, 2, 0)
			pm.scale_min = 1.0
			pm.scale_max = 2.0
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			qm.size = Vector2(1.4, 1.4)
			var g5 = Gradient.new()
			g5.set_color(0, Color(1, 0.7, 0.2, 1))
			g5.set_color(1, Color(0.6, 0.1, 0.0, 0))
			var gt5 = GradientTexture1D.new()
			gt5.gradient = g5
			pm.color_ramp = gt5
	p.process_material = pm
	qm.material = mat
	p.draw_pass_1 = qm
	p.set_meta("kind", kind)
	return p


func sparks(pos: Vector3, amount: int, vel: Vector3 = Vector3.ZERO) -> void:
	var p: GPUParticles3D = spark_pool[_spark_i]
	_spark_i = (_spark_i + 1) % spark_pool.size()
	p.global_position = pos
	p.amount_ratio = clamp(float(amount) / 60.0, 0.1, 1.0)
	var pm: ParticleProcessMaterial = p.process_material
	pm.direction = (Vector3.UP + vel.normalized() * 0.6).normalized()
	p.restart()
	p.emitting = true
	counts.sparks += 1


func puff(pos: Vector3, dark: bool = false) -> void:
	var p: GPUParticles3D = puff_pool[_puff_i]
	_puff_i = (_puff_i + 1) % puff_pool.size()
	p.global_position = pos
	var mat: StandardMaterial3D = (p.draw_pass_1 as QuadMesh).material
	mat.albedo_color = Color(0.12, 0.11, 0.1, 0.8) if dark else Color(0.6, 0.58, 0.55, 0.55)
	p.restart()
	p.emitting = true
	counts.puffs += 1


func spawn_debris(pos: Vector3, n: int, vel: Vector3) -> void:
	for k in n:
		var nm: String = debris_names[randi() % debris_names.size()]
		var b = RigidBody3D.new()
		b.mass = 15.0
		b.collision_layer = 4
		b.collision_mask = 2 | 4
		var m: Node3D = Assets.scene("res://assets/cars/%s.glb" % nm).instantiate()
		m.scale = Vector3.ONE * Car.KIT_SCALE
		b.add_child(m)
		var cs = CollisionShape3D.new()
		var bx = BoxShape3D.new()
		bx.size = Vector3(0.5, 0.2, 0.5)
		cs.shape = bx
		b.add_child(cs)
		add_child(b)
		b.global_position = pos + Vector3(randf_range(-0.8, 0.8), randf_range(0.3, 1.2), randf_range(-0.8, 0.8))
		b.linear_velocity = vel * randf_range(0.4, 0.9) + Vector3(randf_range(-6, 6), randf_range(4, 10), randf_range(-6, 6))
		b.angular_velocity = Vector3(randf_range(-15, 15), randf_range(-15, 15), randf_range(-15, 15))
		debris.append([b, 0.0])
		counts.debris += 1
	while debris.size() > 40:
		var d = debris.pop_front()
		if is_instance_valid(d[0]):
			d[0].queue_free()


func flash(pos: Vector3, col: Color, energy: float, rng_m: float) -> void:
	var l = OmniLight3D.new()
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	add_child(l)
	l.global_position = pos + Vector3(0, 1.5, 0)
	flashes.append([l, energy])


func track_car(car: Car, player: bool) -> void:
	var e = {"car": car, "smoke": [], "last": [], "flame": [], "light": null, "fire": null, "player": player}
	for side in [-1.0, 1.0]:
		var s = _particles(Assets.tex("smoke_07"), Color(0.85, 0.85, 0.85, 0.5), 40 if player else 20, 1.4, false, "tire")
		car.add_child(s)
		s.position = Vector3(side * car.half.x * 0.8, 0.3, car.half.z * 0.75)
		e.smoke.append(s)
		e.last.append(Vector3.INF)
	if player:
		for side in [-1.0, 1.0]:
			var fl = _particles(Assets.tex("flare_01"), Color(1, 1, 1), 40, 0.18, false, "flame")
			car.body_pivot.add_child(fl)
			fl.local_coords = true
			fl.position = Vector3(side * 0.45, 0.45, car.half.z + 0.1)
			e.flame.append(fl)
		var l = OmniLight3D.new()
		l.light_color = Color(0.4, 0.6, 1.0)
		l.light_energy = 0.0
		l.omni_range = 7.0
		l.position = Vector3(0, 0.6, car.half.z + 0.8)
		car.body_pivot.add_child(l)
		e.light = l
	tracked.append(e)


func _process(dt: float) -> void:
	for i in range(flashes.size() - 1, -1, -1):
		var f = flashes[i]
		var l: OmniLight3D = f[0]
		l.light_energy -= f[1] * dt * 3.0
		if l.light_energy <= 0.0:
			l.queue_free()
			flashes.remove_at(i)
	for i in range(debris.size() - 1, -1, -1):
		debris[i][1] += dt
		if debris[i][1] > 5.0:
			if is_instance_valid(debris[i][0]):
				debris[i][0].queue_free()
			debris.remove_at(i)
	for i in range(tracked.size() - 1, -1, -1):
		var e = tracked[i]
		if not is_instance_valid(e.car):
			tracked.remove_at(i)
			continue
		var car: Car = e.car
		var skid = (car.drifting or (car.in_handbrake and abs(car.speed) > 8.0) or (car.in_throttle < -0.5 and car.speed > 25.0)) and not car.wrecked
		var dirt = car.offroad and abs(car.speed) > 6.0
		for k in e.smoke.size():
			var s: GPUParticles3D = e.smoke[k]
			s.emitting = (skid and car.drifting) or dirt or (car.tires_popped and abs(car.speed) > 5.0)
			var mat: StandardMaterial3D = (s.draw_pass_1 as QuadMesh).material
			mat.albedo_color = Color(0.55, 0.45, 0.3, 0.6) if dirt else Color(0.9, 0.9, 0.9, 0.5)
			var wp: Vector3 = s.global_position
			wp.y = 0.06
			if skid and car.on_road:
				if e.last[k] != Vector3.INF and wp.distance_to(e.last[k]) > 0.4:
					_add_skid(e.last[k], wp)
					e.last[k] = wp
				elif e.last[k] == Vector3.INF:
					e.last[k] = wp
			else:
				e.last[k] = Vector3.INF
		if e.player:
			var on: bool = car.using_nitro
			for fl in e.flame:
				fl.emitting = on
			e.light.light_energy = (4.0 + randf() * 3.0) if on else 0.0
		if car.wrecked and e.fire == null and car.kind == Car.Kind.COP:
			var fire = _particles(Assets.tex("fire_01"), Color(1, 1, 1), 30, 0.9, false, "fire")
			car.add_child(fire)
			fire.position = Vector3(0, 1.0, -0.6)
			fire.emitting = true
			var sm = _particles(Assets.tex("smoke_01"), Color(0.1, 0.1, 0.1, 0.7), 30, 2.5, false, "tire")
			car.add_child(sm)
			sm.position = Vector3(0, 1.5, -0.6)
			(sm.process_material as ParticleProcessMaterial).gravity = Vector3(0, 3, 0)
			sm.emitting = true
			e.fire = fire


func _add_skid(a: Vector3, b: Vector3) -> void:
	var d = b - a
	var len = d.length()
	if len < 0.01 or len > 4.0:
		return
	var z = d / len
	var x = Vector3.UP.cross(z).normalized()
	var basis = Basis(x * 0.32, Vector3.UP, z * len)
	skid_mm.set_instance_transform(_skid_i, Transform3D(basis, (a + b) * 0.5))
	_skid_i = (_skid_i + 1) % SKID_MAX
	skid_mm.visible_instance_count = mini(skid_mm.visible_instance_count + 1, SKID_MAX)
	counts.skids += 1

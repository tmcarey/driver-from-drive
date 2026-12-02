extends Node3D
## After Hours: endless late-night expressway drive. No goals, no fail state.
## Modes (after `--`):  (none) play  |  --shots DIR  capture review frames then quit  |  --seed N

var mode := "play"
var shots_dir := ""
var perf_len := 60.0
var _perf := []
var _warm_frames := 16
var seed_val := 7
var hw: Highway
var city: City
var traffic: Traffic
var player: Car
var cam: ChaseCam
var music: Music
var amb: Ambience
var hud: Hud
var post: ColorRect
var post_mat: ShaderMaterial
var env: Environment
var sky_mat: ShaderMaterial
var moon: DirectionalLight3D
var t := 0.0
var idle_t := 100.0
var _frames := 0
var _shot_plan: Array = []
var _shot_i := 0
var _shot_imgs: Array = []
var _shot_busy := false
var _fps_acc := 0.0
var _fps_n := 0


func _ready() -> void:
	_parse_args()
	if mode != "play":
		AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), true)
	randomize()
	_setup_env()
	hw = Highway.new()
	hw.name = "Highway"
	add_child(hw)
	hw.init(seed_val)
	player = Car.new()
	player.name = "Player"
	add_child(player)
	player.setup(hw)
	traffic = Traffic.new()
	add_child(traffic)
	traffic.setup(hw, 0 if mode == "carshots" else 16, seed_val + 5, player.s)
	player.traffic = traffic
	cam = ChaseCam.new()
	add_child(cam)
	cam.setup(player, hw)
	cam.director = false
	city = City.new()
	add_child(city)
	city.setup(hw, seed_val)
	hw.update(player.s, player.global_position, player.global_position)
	# warm up: let the sliced satellite generation and budgeted meshing catch up before frame one
	for k in range(240):
		hw.update(player.s, player.global_position, player.global_position)
	player.tick(0.0)
	traffic.tick(0.0, player)
	cam.tick(0.016)
	city.build_all_now(player.global_position)
	# render all sign text once, right in front of the lens, then drop it (hidden by the fade-in)
	var warm = hw.glyph_warmer()
	cam.add_child(warm)
	warm.position = Vector3(0, 0, -4.0)
	get_tree().create_timer(0.3).timeout.connect(warm.queue_free)
	_setup_post()
	_setup_ink()
	_setup_lamp_lights()
	hud = Hud.new()
	add_child(hud)
	hud.setup()
	music = Music.new()
	add_child(music)
	music.track_started.connect(hud.now_playing)
	music.setup()
	amb = Ambience.new()
	add_child(amb)
	amb.setup()
	if mode == "shots":
		hud.visible_ui = false
		_plan_shots()
	if mode == "perf":
		hud.visible_ui = false
		player.autopilot = true
		cam.director = true
	if mode == "carshots":
		hud.visible_ui = false
		DirAccess.make_dir_recursive_absolute(shots_dir)
		_carshots()


func _parse_args() -> void:
	var a = OS.get_cmdline_user_args()
	var i = 0
	while i < a.size():
		match a[i]:
			"--shots":
				mode = "shots"
				shots_dir = a[i + 1]
				i += 1
			"--carshots":
				mode = "carshots"
				shots_dir = a[i + 1]
				i += 1
			"--perf":
				mode = "perf"
				perf_len = float(a[i + 1])
				i += 1
			"--seed":
				seed_val = int(a[i + 1])
				i += 1
		i += 1


func _setup_env() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = load("res://scripts/sky.gdshader")
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.26, 0.36, 0.72)
	env.ambient_light_energy = 0.38
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_strength = 1.05
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	for lv in range(7):
		env.set_glow_level(lv, [0.0, 0.6, 0.8, 1.0, 0.9, 0.6, 0.4][lv])
	env.fog_enabled = true
	env.fog_light_color = Color(0.035, 0.06, 0.15)
	env.fog_light_energy = 1.0
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 180.0
	env.fog_depth_end = 2100.0
	env.fog_depth_curve = 0.9
	env.fog_density = 0.6
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.0
	env.fog_height = 22.0
	env.fog_height_density = 0.02
	var we = WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var md = Vector3(0.32, 0.24, -0.92).normalized()
	sky_mat.set_shader_parameter("moon_dir", md)
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.74, 1.0)
	moon.light_energy = 0.6
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 140.0
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(moon)
	var ld = Vector3(md.x * 0.5, 1.0, md.z * 0.5).normalized()
	moon.look_at_from_position(ld * 10.0, Vector3.ZERO, Vector3.UP)


func _setup_ink() -> void:
	var q = MeshInstance3D.new()
	var qm = QuadMesh.new()
	qm.size = Vector2(2, 2)
	q.mesh = qm
	var m = ShaderMaterial.new()
	m.shader = load("res://scripts/ink.gdshader")
	q.material_override = m
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = Vector3(0, 0, -1.0)
	cam.add_child(q)


var lamp_lights: Array = []


## Real lights on the nearest street lamps ahead of/around the hero, so the car brightens as it
## passes under each one. Lamps are every 16 m, alternating sides (see Highway._build_supports).
func _setup_lamp_lights() -> void:
	for i in range(6):
		var l = OmniLight3D.new()
		l.light_color = Color(0.7, 0.82, 1.0)
		l.light_energy = 2.2
		l.omni_range = 17.0
		l.omni_attenuation = 1.4
		l.shadow_enabled = false
		add_child(l)
		lamp_lights.append(l)


func _update_lamp_lights() -> void:
	var half = Highway.LAMP_EVERY / 2
	var base_i = int(floor(player.s / Highway.STEP / half)) - 1
	for k in range(lamp_lights.size()):
		var li = (base_i + k) * half
		var side = 1.0 if (li / half) % 2 == 0 else -1.0
		var s = float(li) * Highway.STEP
		var p = hw.pos_at(hw.main, s, side * (Highway.HW + Highway.WALL_T * 0.5 - 2.6))
		lamp_lights[k].global_position = p + Vector3.UP * (Highway.WALL_H + 9.5 - 0.6)


func _setup_post() -> void:
	var layer = CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	post = ColorRect.new()
	post.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = load("res://scripts/post.gdshader")
	post.material = post_mat
	layer.add_child(post)


func _process(dt: float) -> void:
	dt = min(dt, 0.05)
	t += dt
	_frames += 1
	if t > 2.0:
		_fps_acc += dt
		_fps_n += 1
	if mode == "play":
		_read_input(dt)
	var u0 = Time.get_ticks_usec()
	player.tick(dt)
	traffic.tick(dt, player)
	var u1 = Time.get_ticks_usec()
	hw.update(player.s, player.global_position, cam.global_position)
	var u2 = Time.get_ticks_usec()
	hw.update_phantoms(dt)
	if mode == "carshots":
		_carcam()
	else:
		cam.tick(dt)
	if _warm_frames > 0:
		_warm_view()
	_update_lamp_lights()
	var u3 = Time.get_ticks_usec()
	city.update(cam.global_position)
	var u4 = Time.get_ticks_usec()
	if mode == "perf" and u4 - u0 > 12000:
		print("[perf] t=%.1f script %.1f ms: cars %.1f  highway %.1f  city %.1f" % [t, (u4 - u0) / 1000.0, (u1 - u0) / 1000.0, (u2 - u1) / 1000.0, (u4 - u3) / 1000.0])
	if Vector2(player.global_position.x, player.global_position.z).length() > 2048.0:
		var p = player.global_position
		var off = Vector3(snappedf(p.x, 512.0), 0.0, snappedf(p.z, 512.0))
		hw.rebase(off)
		city.rebase(off)
		cam.shift(off)
		player.tick(0.0)
		traffic.tick(0.0, player)
	post_mat.set_shader_parameter("time_s", t)
	post_mat.set_shader_parameter("fade_in", smoothstep(0.0, 2.5, t) if mode == "play" else 1.0)
	hud.tick(dt, player.speed * 3.6)
	amb.speed = player.speed
	if mode == "shots":
		_shots_tick()
	if mode == "perf":
		_perf_tick()


func _read_input(dt: float) -> void:
	var steer = float(Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A))
	var thr = float(Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S))
	if steer != 0.0 or thr != 0.0:
		idle_t = 0.0
		if player.autopilot:
			player.autopilot = false
			player.target_speed = player.speed
		cam.director = false
	else:
		idle_t += dt
	player.steer_in = steer
	player.throttle_in = thr
	# let go for a while: autopilot cruises; longer still: the camera director takes over
	if idle_t > 6.0 and not player.autopilot:
		player.autopilot = true
		player._ap_lane = player.nearest_lane()
	if idle_t > 30.0 and not cam.director:
		cam.director = true
		cam._shot_t = 0.0


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_C:
				cam.director = false
				idle_t = min(idle_t, 6.0)
				cam.next_shot()
			KEY_N:
				music.next()
			KEY_H:
				hud.visible_ui = not hud.visible_ui
			KEY_ESCAPE:
				get_tree().quit()
			KEY_F:
				var w = get_window()
				w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN


# ------------------------------------------------------------------ shader warm-up

## First frames (under the fade-in): sweep the lens around the compass at road height and from high
## above, so every material/pipeline variant compiles now instead of hitching on the first camera cut.
func _warm_view() -> void:
	var k = 16 - _warm_frames
	_warm_frames -= 1
	var yaw = TAU * float(k % 8) / 8.0
	var p = player.global_position + (Vector3.UP * 2.0 if k < 8 else Vector3.UP * 60.0)
	var d = Vector3(sin(yaw), (-0.05 if k < 8 else -0.45), -cos(yaw))
	cam.global_position = p
	cam.look_at(p + d, Vector3.UP)
	cam.fov = 60.0


# ------------------------------------------------------------------ frame-time profiling

var _perf_last := 0


func _perf_tick() -> void:
	var now = Time.get_ticks_usec()
	if _perf_last > 0 and t > 3.0:
		_perf.append((now - _perf_last) / 1000.0)
		if now - _perf_last > 25000:
			var f = Engine.get_process_frames()
			print("[perf] t=%.1f frame %.1f ms  shot=%s  since city tile %d fr, since chunk %d fr (kind %d)" % [t, (now - _perf_last) / 1000.0, ChaseCam.SHOT_NAMES[cam.shot], f - city.last_build_frame, f - hw.last_chunk_frame, hw.last_chunk_kind])
	_perf_last = now
	if t > perf_len:
		var a = _perf.duplicate()
		a.sort()
		var n = a.size()
		var over = a.filter(func(x): return x > 25.0).size()
		print("[perf] frames %d  median %.2f ms  p99 %.2f ms  max %.2f ms  >25ms: %d  >50ms: %d" % [n, a[n / 2], a[int(n * 0.99)], a[n - 1], over, a.filter(func(x): return x > 50.0).size()])
		get_tree().quit()


# ------------------------------------------------------------------ hero close-up captures

var _cc := [Vector3(7.6, 1.3, -0.6), Vector3(0.0, 0.75, 0.0), 46.0]
const CAR_ANGLES = [
	["side", Vector3(7.6, 1.3, -0.6), Vector3(0, 0.75, 0), 46.0],
	["front34", Vector3(-3.6, 1.25, -6.2), Vector3(0, 0.7, 0), 44.0],
	["rear34", Vector3(3.4, 1.5, 6.0), Vector3(0, 0.75, 0), 44.0],
	["low_rear", Vector3(-1.15, 0.8, 5.8), Vector3(0.3, 0.85, -6.0), 58.0],
	["front", Vector3(1.6, 1.3, -7.5), Vector3(0, 0.65, 0), 48.0],
	["chase", Vector3(-0.55, 2.0, 6.4), Vector3(0, 0.55, -9.0), 54.0],
]


func _carcam() -> void:
	var b = player.global_transform.basis
	var o = player.global_position
	var off: Vector3 = _cc[0]
	var lk: Vector3 = _cc[1]
	cam.global_position = o + b.x * off.x + Vector3.UP * off.y + b.z * off.z
	cam.look_at(o + b.x * lk.x + Vector3.UP * lk.y + b.z * lk.z, Vector3.UP)
	cam.fov = _cc[2]


func _carshots() -> void:
	player.autopilot = true
	player.target_speed = 30.0
	for k in range(60):
		await get_tree().process_frame
	for a in CAR_ANGLES:
		_cc = [a[1], a[2], a[3]]
		for k in range(4):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img = get_viewport().get_texture().get_image()
		img.save_png(shots_dir.path_join(a[0] + ".png"))
		var small = img.duplicate()
		small.resize(800, 450, Image.INTERPOLATE_LANCZOS)
		_shot_imgs.append(small)
	_save_sheet()
	print("[carshots] saved to ", shots_dir)
	get_tree().quit()


# ------------------------------------------------------------------ review captures

func _plan_shots() -> void:
	# [time, shot, name]: shots cut first, capture after the camera settles
	_shot_plan = [
		[0.3, ChaseCam.Shot.AERIAL, ""], [2.6, -1, "00_aerial_open"],
		[3.0, ChaseCam.Shot.CHASE, ""], [6.0, -1, "01_chase"],
		[6.1, ChaseCam.Shot.LOW, ""], [9.0, -1, "02_low"],
		[9.1, ChaseCam.Shot.SIDE, ""], [12.5, -4, "03_side"],
		[12.6, ChaseCam.Shot.TRACKSIDE, ""], [13.0, -3, "04_trackside"],
		[16.1, ChaseCam.Shot.AERIAL, ""], [20.0, -1, "05_aerial"],
		[20.1, ChaseCam.Shot.FRONT, ""], [23.0, -1, "06_front"],
		[23.1, ChaseCam.Shot.CHASE, ""], [33.0, -1, "07_chase_later"],
		[33.1, ChaseCam.Shot.TRACKSIDE, ""], [33.5, -3, "08_trackside_b"],
		[38.0, -2, ""]]
	DirAccess.make_dir_recursive_absolute(shots_dir)


func _shots_tick() -> void:
	if _shot_busy:
		return
	_shot_busy = true
	while _shot_i < _shot_plan.size() and t >= _shot_plan[_shot_i][0]:
		var e = _shot_plan[_shot_i]
		_shot_i += 1
		if e[1] >= 0:
			cam.set_shot(e[1])
		elif e[1] == -1 or e[1] == -3 or e[1] == -4:
			if e[1] == -4:
				# side shot: wait for a moment with no traffic alongside the hero
				var t1 = t
				while t - t1 < 20.0:
					var clear = cam._side_h < 0.15
					for c in traffic.cars:
						if c.node.global_position.distance_to(player.global_position) < 13.0:
							clear = false
					if clear:
						break
					await get_tree().process_frame
			if e[1] == -3:
				# wait until the hero is 22-40 m from the trackside camera with a clear line of sight
				var t0 = t
				var ok = false
				while t - t0 < 30.0:
					var d = cam.global_position.distance_to(player.global_position)
					if d < 46.0 and d > 26.0 and not _occluded():
						ok = true
						break
					if OS.has_environment("ND_DEBUG") and _frames % 20 == 0:
						print("[wait] t=%.1f d=%.1f occ=%s shot=%d track_s=%.0f car_s=%.0f" % [t, d, _occluded(), cam.shot, cam._track_s, player.s])
					await get_tree().process_frame
				if not ok:
					# never ship a trackside frame without the hero in it
					cam.set_shot(ChaseCam.Shot.CHASE)
					for k in range(3):
						await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img = get_viewport().get_texture().get_image()
			img.save_png(shots_dir.path_join(e[2] + ".png"))
			var small = img.duplicate()
			small.resize(800, 450, Image.INTERPOLATE_LANCZOS)
			_shot_imgs.append(small)
		elif e[1] == -2:
			_save_sheet()
			print("[shots] saved %d frames to %s, avg fps %.1f, rebased origin %s" % [_shot_imgs.size(), shots_dir, _fps_n / max(_fps_acc, 0.001), hw.origin])
			get_tree().quit()
	_shot_busy = false


func _occluded() -> bool:
	# screen-space: any traffic car nearer the lens than the hero whose silhouette covers it
	var a = cam.global_position
	var hp = player.global_position + Vector3.UP * 0.7
	if cam.is_position_behind(hp):
		return true
	var hd = a.distance_to(hp)
	var vp = get_viewport().get_visible_rect().size
	var focal = vp.y * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)
	var hs = cam.unproject_position(hp)
	var hr = 2.4 / hd * focal
	for c in traffic.cars:
		var p = c.node.global_position + Vector3.UP * 0.8
		var d = a.distance_to(p)
		if d < 14.0:
			return true
		if d > hd or cam.is_position_behind(p):
			continue
		var cs = cam.unproject_position(p)
		var cr = (c.length * 0.5 + 0.6) / d * focal
		if cs.distance_to(hs) < cr + hr * 0.6:
			return true
	return false


func _save_sheet() -> void:
	var cols = 2
	var rows = int(ceil(_shot_imgs.size() / float(cols)))
	var sheet = Image.create(800 * cols, 450 * rows, false, Image.FORMAT_RGB8)
	for i in range(_shot_imgs.size()):
		var im: Image = _shot_imgs[i]
		im.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(im, Rect2i(0, 0, 800, 450), Vector2i((i % cols) * 800, (i / cols) * 450))
	sheet.save_png(shots_dir.path_join("sheet.png"))

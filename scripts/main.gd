extends Node3D
## EXIT STRATEGY — game bootstrap, run loop, heat timeline, scoring, CLI modes.
## CLI (after `--`): --selftest | --sim good|novice|idle|all [--runs N] | --shots | --perf | --bot SKILL
##                   --seed N | --iter NAME

const HEAT_T := [0.0, 16.0, 48.0, 88.0, 128.0]
const FINAL_T := 148.0
const MAX_RUN_T := 260.0

var mode = "play"
var bot_skill = ""
var seed_v = 1
var iter = "dev"
var run_tag = ""

var road: RoadNet
var traffic: Traffic
var police: Police
var fx: Fx
var sfx: Sfx
var juice: Juice
var hud: Hud
var cam: ChaseCam
var tele: Telemetry
var player: Car
var bot: Bot
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var ground: MeshInstance3D
var rng = RandomNumberGenerator.new()

var t = 0.0
var heat = 1
var state = "play"
var outcome = ""
var score = 0
var combo = 1
var combo_t = 0.0
var escaping_fork = null
var _steer_in = 0.0
var _last_hit_t = -10.0
var _last_ram_t = -10.0
var _nm_prev = {}
var _drift_acc = 0.0
var _drift_time = 0.0
var _was_drifting = false
var _was_nitro = false
var _scraping = 0.0
var _scrape_logged = false
var _shook_pending = 0
var _shook_t = 0.0
var _all_cache: Array = []
var _all_frame = -1
var _end_t = 0.0
var _first_cop_close = -1.0
var offroad_time = 0.0
var distance = 0.0
var top_speed_seen = 0.0
var shots_done = {}
var perf_frames: PackedFloat32Array = PackedFloat32Array()
var _last_usec = 0
var _sel = null
static var prof = {}


static func pstart() -> int:
	return Time.get_ticks_usec()


static func pend(name: String, t0: int) -> void:
	prof[name] = prof.get(name, 0) + (Time.get_ticks_usec() - t0)


func _ready() -> void:
	_parse_args()
	_setup_input()
	if mode == "selftest":
		_sel = load("res://scripts/selftest.gd").new()
		add_child(_sel)
		_sel.run(self)
		return
	_build_world()
	_start_run()


func _parse_args() -> void:
	var a = OS.get_cmdline_user_args()
	var q = Engine.get_meta("sim_queue") if Engine.has_meta("sim_queue") else null
	for i in a.size():
		match a[i]:
			"--selftest":
				mode = "selftest"
			"--sim":
				mode = "sim"
			"--shots":
				mode = "shots"
				bot_skill = "good"
				seed_v = 3
			"--perf":
				mode = "perf"
				bot_skill = "good"
				seed_v = 5
			"--bot":
				bot_skill = a[i + 1]
			"--seed":
				seed_v = int(a[i + 1])
			"--iter":
				iter = a[i + 1]
	if mode == "sim":
		if q == null:
			var which = "all"
			var runs = 5
			for i in a.size():
				if a[i] == "--sim" and i + 1 < a.size() and not a[i + 1].begins_with("--"):
					which = a[i + 1]
				if a[i] == "--runs":
					runs = int(a[i + 1])
			q = []
			var skills = ["good", "novice", "idle"] if which == "all" else [which]
			for sk in skills:
				for r in runs:
					q.append([sk, 100 + r])
			Engine.set_meta("sim_queue", q)
			Engine.set_meta("sim_total", q.size())
		var job = q.pop_front()
		bot_skill = job[0]
		seed_v = job[1]
		run_tag = "%s_%d" % [bot_skill, seed_v]
		print("[sim] run %s (%d left)" % [run_tag, q.size()])


func _setup_input() -> void:
	var binds = {
		"accel": [KEY_W, KEY_UP], "brake": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"handbrake": [KEY_SPACE], "nitro": [KEY_SHIFT], "restart": [KEY_R], "quit": [KEY_ESCAPE],
	}
	for act in binds.keys():
		if InputMap.has_action(act):
			continue
		InputMap.add_action(act, 0.15)
		for k in binds[act]:
			var e = InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(act, e)
	var axes = {"accel": [JOY_AXIS_TRIGGER_RIGHT, 1.0], "brake": [JOY_AXIS_TRIGGER_LEFT, 1.0], "left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0]}
	for act in axes.keys():
		var j = InputEventJoypadMotion.new()
		j.axis = axes[act][0]
		j.axis_value = axes[act][1]
		InputMap.action_add_event(act, j)
	var btns = {"handbrake": JOY_BUTTON_A, "nitro": JOY_BUTTON_B, "restart": JOY_BUTTON_START}
	for act in btns.keys():
		var jb = InputEventJoypadButton.new()
		jb.button_index = btns[act]
		InputMap.action_add_event(act, jb)
	var jb2 = InputEventJoypadButton.new()
	jb2.button_index = JOY_BUTTON_X
	InputMap.action_add_event("nitro", jb2)


# ------------------------------------------------------------------ world

func _build_world() -> void:
	rng.seed = seed_v
	var we = WorldEnvironment.new()
	env = Environment.new()
	var sky = Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.32, 0.45, 0.72)
	sky_mat.sky_horizon_color = Color(0.95, 0.72, 0.5)
	sky_mat.ground_horizon_color = Color(0.7, 0.55, 0.42)
	sky_mat.ground_bottom_color = Color(0.25, 0.22, 0.2)
	sky_mat.sun_angle_max = 12.0
	sky_mat.sun_curve = 0.08
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 160.0
	env.fog_depth_end = 720.0
	env.fog_depth_curve = 1.4
	env.fog_light_color = Color(0.92, 0.72, 0.55)
	env.fog_sun_scatter = 0.25
	env.fog_sky_affect = 0.6
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.2
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.06
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 240.0
	sun.light_energy = 1.4
	sun.light_color = Color(1.0, 0.85, 0.65)
	add_child(sun)
	_update_tod(0.0)
	# ground: visual plane that follows the player + infinite collider
	ground = MeshInstance3D.new()
	var pm = PlaneMesh.new()
	pm.size = Vector2(3200, 3200)
	pm.subdivide_depth = 0
	ground.mesh = pm
	var gm = ShaderMaterial.new()
	gm.shader = load("res://scripts/ground.gdshader")
	ground.material_override = gm
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	var gb = StaticBody3D.new()
	gb.collision_layer = 2
	gb.collision_mask = 0
	var gcs = CollisionShape3D.new()
	gcs.shape = WorldBoundaryShape3D.new()
	gb.add_child(gcs)
	add_child(gb)

	road = RoadNet.new()
	road.name = "Road"
	add_child(road)
	road.init(seed_v, self)
	fx = Fx.new()
	fx.name = "Fx"
	fx.game = self
	add_child(fx)
	sfx = Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	tele = Telemetry.new()
	tele.game = self
	add_child(tele)
	traffic = Traffic.new()
	traffic.name = "Traffic"
	add_child(traffic)
	police = Police.new()
	police.name = "Police"
	add_child(police)
	cam = ChaseCam.new()
	cam.name = "Cam"
	add_child(cam)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	juice = Juice.new()
	juice.name = "Juice"
	juice.game = self
	juice.cam = cam
	juice.fx = fx
	juice.sfx = sfx
	juice.tele = tele
	juice.hud = hud
	add_child(juice)


func _start_run() -> void:
	Engine.time_scale = 1.0
	var root = road.new_path(Vector3(0, 0, 0), 0.0, 0.0, null, null)
	root.next_fork_s = 400.0 + rng.randf_range(560.0, 700.0)
	# the first 600 m are straight-ish so the cold open reads well
	root.curv_target = 0.0
	root.seg_left = 520.0
	road.extend(root, 400.0 + RoadNet.GEN_AHEAD)
	player = Car.new()
	player.name = "Player"
	player.setup(Car.Kind.PLAYER, "sedan-sports", 1300.0)
	add_child(player)
	player.top_speed = 52.0
	player.nitro_speed = 68.0
	player.nitro = 0.5
	player.place(road.point_at(root, 400.0, RoadNet.lane_lat(1)), root.ths[100], 36.0)
	player.rp = root
	player.ri = 100
	player.impacted.connect(on_impact)
	road.update_membership(player)
	fx.track_car(player, true)
	cam.target = player
	cam.snap()
	hud.build(self)
	traffic.init(self, seed_v)
	police.init(self, seed_v)
	road.update_stream(player.global_position, [[root, 400.0]])
	traffic.populate_initial()
	# cold open: a cop is already on your bumper
	police.spawn_cop(24.0, 1)
	police.spawn_cop(70.0, 0)
	police.spawn_cd = 6.0
	if bot_skill != "":
		bot = Bot.new(bot_skill, seed_v)
	if mode == "sim":
		juice.enabled_slowmo = true
		sfx.process_mode = Node.PROCESS_MODE_DISABLED
	_last_usec = Time.get_ticks_usec()


# ------------------------------------------------------------------ queries used by subsystems

func all_cars() -> Array:
	var f = Engine.get_physics_frames()
	if f == _all_frame:
		return _all_cache
	_all_frame = f
	_all_cache = [player]
	for c in traffic.cars:
		if is_instance_valid(c):
			_all_cache.append(c)
	for c in police.cops:
		if is_instance_valid(c):
			_all_cache.append(c)
	for rb in police.roadblocks:
		for c in rb.cars:
			if is_instance_valid(c):
				_all_cache.append(c)
	return _all_cache


func traffic_target() -> int:
	return int(lerp(18.0, 32.0, clamp(t / 160.0, 0.0, 1.0)))


func traffic_density_mult() -> float:
	return 1.0


func traffic_speed_mult() -> float:
	return 1.0


func heat_for(time_s: float) -> int:
	var h = 0
	for x in HEAT_T:
		if time_s >= x:
			h += 1
	return h


func decide_fork(f) -> void:
	f.decided = true
	var h = heat_for(t + 15.0)
	var n_decided = 0
	for o in road.forks:
		if o.decided:
			n_decided += 1
	if t >= FINAL_T and state == "play":
		f.final = true
		f.block = 0
		return
	if n_decided <= 1:
		f.block = 0     # first exit is a free tutorial exit
		return
	var p_block: float = [0.0, 0.0, 0.6, 0.75, 0.8, 0.85][clampi(h, 0, 5)]
	if rng.randf() < p_block:
		f.block = 1
		if h >= 4 and rng.randf() < 0.3:
			f.block = 2


func banner_message() -> Array:
	if state != "play" or player.rp == null:
		return []
	var rb_s = police.roadblock_s(player.rp)
	if rb_s > 0.0 and rb_s - player.rs > 0.0 and rb_s - player.rs < 320.0:
		return ["ROADBLOCK!  BRAKE OR GO AROUND", Color(0.8, 0.05, 0.05), true]
	for f in road.forks_ahead(player.rp, player.rs, 950.0):
		if not f.decided or f.s - player.rs < -5.0:
			continue
		var d = int(f.s - player.rs)
		if f.final:
			return ["SAFEHOUSE  —  TAKE EXIT %d  >>  %d m" % [f.exit_no, d], Color(0.65, 0.45, 0.02), true]
		if f.block == 1:
			return ["ROADBLOCK AHEAD  —  TAKE EXIT %d  >>  %d m" % [f.exit_no, d], Color(0.75, 0.05, 0.05), true]
		if f.block == 2:
			return ["EXIT %d CLOSED  —  STAY ON I-%d   %d m" % [f.exit_no, f.main.number, d], Color(0.75, 0.4, 0.02), true]
		if d < 450 and f.id < 2:
			return ["EXIT %d  >>  %d m      exits can shake the cops" % [f.exit_no, d], Color(0.05, 0.4, 0.2), false]
	if escaping_fork != null:
		return ["SAFEHOUSE  >>  KEEP GOING", Color(0.65, 0.45, 0.02), false]
	return []


# ------------------------------------------------------------------ loop

func _unhandled_input(e: InputEvent) -> void:
	if e.is_action_pressed("restart") and mode == "play":
		Engine.time_scale = 1.0
		get_tree().reload_current_scene()
	if e.is_action_pressed("quit") and mode == "play":
		get_tree().quit()


func _physics_process(dt: float) -> void:
	if mode == "selftest" or player == null:
		return
	if state == "play":
		t += dt
	else:
		_end_t += dt
	var h = heat_for(t)
	if h != heat:
		heat = h
		if heat > 1 and state == "play":
			juice.fire("heat_up", player.global_position, 1.0, {"heat": heat})
	# --- control
	if state == "play" and not player.wrecked:
		if bot != null:
			var _p0 = pstart()
			bot.drive(self, player, dt)
			pend("bot", _p0)
		else:
			_read_input(dt)
	else:
		player.in_throttle = 0.0
		player.in_nitro = false
		player.in_handbrake = state != "play" and not player.wrecked
	road.update_membership(player)
	player.offroad = not player.on_road
	# --- streaming
	var active = [[player.rp, player.rs]]
	for f in road.forks_ahead(player.rp, player.rs, 1600.0):
		if f.ramp.alive:
			active.append([f.ramp, max(0.0, player.rs - f.s)])
	var _p1 = pstart()
	road.update_stream(player.global_position, active)
	pend("stream", _p1)
	ground.global_position = Vector3(snappedf(player.global_position.x, 50.0), 0.0, snappedf(player.global_position.z, 50.0))
	if state == "play":
		var _p2 = pstart()
		_resolve_forks()
		_near_misses()
		_player_feedback(dt)
		pend("game_misc", _p2)
		if player.offroad:
			offroad_time += dt
		# slow repair when you keep it clean for a while
		if t - _last_hit_t > 5.0 and not player.wrecked:
			player.health = min(player.max_health, player.health + dt * 2.0)
		distance += abs(player.speed) * dt
		top_speed_seen = max(top_speed_seen, player.speed)
		if _first_cop_close < 0.0:
			for c in police.chasing():
				if c.global_position.distance_to(player.global_position) < 30.0:
					_first_cop_close = t
		if player.health <= 0.0 and not player.wrecked:
			player.wreck(player.fwd(), 14.0)
			end_run("wrecked")
		if escaping_fork != null and player.rp == escaping_fork.ramp and player.rs > 260.0:
			end_run("escaped")
		if t > MAX_RUN_T:
			end_run("timeout")
	combo_t -= dt
	if combo_t <= 0.0:
		combo = 1
	if _shook_pending > 0:
		_shook_t -= dt
		if _shook_t <= 0.0:
			var pts = 500 * _shook_pending * combo
			score += pts
			juice.fire("shook", player.global_position, float(_shook_pending), {"count": _shook_pending, "points": pts})
			tele.count("shook", _shook_pending)
			_bump_combo()
			player.nitro = min(1.0, player.nitro + 0.15 * _shook_pending)
			_shook_pending = 0
	tele.tick(dt)
	road.tick_flash(t)
	if mode == "sim" and int(t * 60.0) % 1200 == 0 and t > 1.0:
		var ks = prof.keys()
		ks.sort_custom(func(a, b): return prof[a] > prof[b])
		var line = "[prof t=%d real=%.1fs]" % [int(t), Time.get_ticks_msec() / 1000.0]
		for k in ks:
			line += " %s=%.0fms" % [k, prof[k] / 1000.0]
		print(line)
	_update_tod(t)
	if state != "play" and mode == "sim" and _end_t > 1.0:
		_next_sim()


func _process(_dt: float) -> void:
	if player == null:
		return
	sfx.update_player(player, _dt, state == "play")
	var now = Time.get_ticks_usec()
	var ms = (now - _last_usec) / 1000.0
	_last_usec = now
	if mode == "perf" and t > 5.0:
		perf_frames.append(ms)
		if t > 65.0 or (state != "play" and _end_t > 0.5):
			_write_perf()
	if mode == "shots":
		_shots_tick()


func _read_input(dt: float) -> void:
	var thr = Input.get_action_strength("accel") - Input.get_action_strength("brake")
	var st_t = Input.get_action_strength("right") - Input.get_action_strength("left")
	var analog: bool = abs(st_t) > 0.01 and abs(st_t) < 0.99
	if analog:
		_steer_in = st_t
	else:
		var rate = 5.5 if abs(st_t) > abs(_steer_in) and sign(st_t) == sign(_steer_in) else 10.0
		_steer_in = move_toward(_steer_in, st_t, dt * rate)
	player.in_throttle = thr
	player.in_steer = _steer_in
	player.in_handbrake = Input.is_action_pressed("handbrake")
	player.in_nitro = Input.is_action_pressed("nitro")


func _bump_combo() -> void:
	combo = mini(combo + 1, 10)
	combo_t = 4.5


func _player_feedback(dt: float) -> void:
	# nitro start
	if player.using_nitro and not _was_nitro:
		juice.fire("nitro", player.global_position)
		tele.count("nitro_uses")
	_was_nitro = player.using_nitro
	if player.using_nitro:
		tele.count("nitro_frames")
	# drift scoring
	if player.drifting and player.on_road:
		if not _was_drifting:
			juice.fire("drift", player.global_position)
		_drift_time += dt
		_drift_acc += dt * abs(player.speed)
		player.nitro = min(1.0, player.nitro + dt * 0.09)
	elif _was_drifting:
		if _drift_time > 0.7:
			var pts = int(_drift_acc * 3.0) * combo
			score += pts
			juice.fire("drift", player.global_position, _drift_time, {"points": pts})
			_bump_combo()
			tele.count("drifts")
		_drift_time = 0.0
		_drift_acc = 0.0
	_was_drifting = player.drifting and player.on_road
	# slipstream: close behind a car in the same lane
	for c in traffic.cars:
		if not is_instance_valid(c):
			continue
		var rel: Vector3 = c.global_position - player.global_position
		var fz = rel.dot(player.fwd())
		if fz > 4.0 and fz < 22.0 and abs(rel.dot(player.right())) < 1.6 and player.speed > 30.0:
			player.nitro = min(1.0, player.nitro + dt * 0.08)
			tele.count("slipstream_frames")
			break
	# barrier scraping
	_scraping -= dt
	for b in player.get_colliding_bodies():
		if b is StaticBody3D and abs(player.speed) > 8.0:
			if _scraping <= 0.0:
				var pt: Vector3 = player.global_position + player.right() * sign((b.global_position - player.global_position).dot(player.right()) + 0.001) * player.half.x
				if not _scrape_logged:
					juice.fire("scrape", pt + Vector3(0, 0.6, 0), 1.0, {"vel": player.linear_velocity})
					_scrape_logged = true
				else:
					fx.sparks(pt + Vector3(0, 0.6, 0), 10, player.linear_velocity)
					sfx.scrape_level = 1.0
				_scraping = 0.07
			break
	if _scraping < -0.5:
		_scrape_logged = false
	# score for distance at speed
	score += int(max(0.0, player.speed - 20.0) * dt * 2.0)


func _near_misses() -> void:
	var pf = player.fwd()
	var pr = player.right()
	for c in traffic.cars + police.cops:
		if not is_instance_valid(c) or c.wrecked:
			continue
		var id: int = c.get_instance_id()
		var rel: Vector3 = c.global_position - player.global_position
		if rel.length() > 40.0:
			_nm_prev.erase(id)
			continue
		var fz = rel.dot(pf)
		var prev = _nm_prev.get(id, null)
		_nm_prev[id] = fz
		if prev == null or prev <= 0.0 or fz > 0.0:
			continue
		var rv: float = (player.linear_velocity - c.linear_velocity).dot(pf)
		if rv < 8.0 or t - _last_hit_t < 0.6:
			continue
		var gap: float = abs(rel.dot(pr)) - (player.half.x + c.half.x)
		if gap < 2.0 and gap > -0.4:
			var razor = gap < 0.6
			var pts = (250 if razor else 100) * combo
			score += pts
			player.nitro = min(1.0, player.nitro + (0.16 if razor else 0.09))
			_bump_combo()
			juice.fire("razor" if razor else "near_miss", c.global_position, 1.0, {"points": pts})
			tele.count("near_miss")
			if razor:
				tele.count("razor")


func _resolve_forks() -> void:
	for f in road.forks:
		if f.resolved:
			continue
		if player.rp == f.ramp:
			var mq = road.project(f.main, player.global_position, f.idx + int(player.rs / RoadNet.STEP))
			if abs(mq.lat) > RoadNet.HW + 8.0 or player.rs > 160.0:
				_resolve(f, 2)
		elif player.rp == f.main and player.rs > f.s + 60.0:
			var rq = road.project(f.ramp, player.global_position, int((player.rs - f.s) / RoadNet.STEP))
			if abs(rq.lat) > RoadNet.HW + 8.0 or rq.s < 0.0 or f.ramp.pts.size() < 30 or player.rs > f.s + 220.0:
				_resolve(f, 1)
		elif player.rp != f.main and player.rp != f.ramp and player.rs > 0.0:
			# player is on an unrelated path (an older fork's branch): retire it quietly
			if f.main.alive == false and f.ramp.alive == false:
				f.resolved = true


func _resolve(f, taken: int) -> void:
	f.resolved = true
	f.taken = taken
	if taken == 2:
		road.abandon(f.main, f.s)
	else:
		road.abandon(f.ramp)
	var rec = {"id": f.id, "t": snappedf(t, 0.1), "block": f.block, "final": f.final, "taken": taken, "speed": snappedf(player.speed, 0.1)}
	tele.forks.append(rec)
	tele.count("forks")
	if f.block != 0 and taken != f.block:
		var pts = 750 * combo
		score += pts
		juice.fire("roadblock_dodge", player.global_position, 1.0, {"points": pts})
		tele.count("roadblock_dodged")
		_bump_combo()
	elif f.block != 0 and taken == f.block:
		tele.count("roadblock_wrong_branch")
	if f.final and taken == 2:
		escaping_fork = f


func on_cop_shaken(_c: Car) -> void:
	if state != "play":
		return
	_shook_pending += 1
	_shook_t = 0.5
	police.lost_total += 1


func on_roadblock_spawned(_rb) -> void:
	tele.count("roadblocks")


func on_impact(car: Car, other: Node, dv: float, point: Vector3) -> void:
	if state != "play" and car == player:
		return
	var oc: Car = other as Car
	if car == player:
		var dmg: float = max(0.0, dv - 7.0) * 2.2
		# arcade forgiveness: one hit can take at most 35% unless it's a roadblock
		dmg = min(dmg, 35.0)
		if oc != null and oc.kind == Car.Kind.PARKED:
			dmg = max(0.0, dv - 5.0) * 3.4
			if dv > 10.0:
				tele.count("roadblock_crash")
		player.apply_damage(dmg)
		tele.count("player_hits")
		if oc != null and oc.kind == Car.Kind.COP and t - _last_ram_t > 0.5:
			_last_ram_t = t
			police.rams_on_player += 1
			tele.count("rams_on_player")
		if t - _last_hit_t > 0.15:
			if dv > 13.0:
				juice.fire("crash_heavy", point, clamp(dv / 25.0, 0.5, 1.2), {"player": true, "vel": player.linear_velocity})
				combo = 1
			elif dv > 3.0:
				juice.fire("crash_light", point, clamp(dv / 10.0, 0.3, 1.0), {"player": true, "vel": player.linear_velocity})
		_last_hit_t = t
		if player.health <= 0.0 and not player.wrecked:
			var d = player.linear_velocity.normalized()
			player.wreck(d, dv)
			end_run("wrecked")
	elif car.kind == Car.Kind.COP:
		var mult = 3.0 if oc == player else 3.6
		if other is StaticBody3D:
			mult = 3.2
		car.apply_damage(max(0.0, dv - 6.0) * mult)
		var near: bool = car.global_position.distance_to(player.global_position) < 70.0
		var last: float = car.ai.get("last_imp", -10.0)
		if near and dv > 5.0 and t - last > 0.3 and oc != player:
			juice.fire("crash_light", point, 0.5, {"player": false, "vel": car.linear_velocity})
		car.ai["last_imp"] = t
		if car.health <= 0.0 and not car.wrecked:
			var dirv = car.linear_velocity
			dirv.y = 0.0
			car.wreck(dirv.normalized() if dirv.length() > 0.1 else car.fwd(), max(dv, 10.0))
			if state == "play" and car.global_position.distance_to(player.global_position) < 160.0:
				var pts = 1000 * combo
				score += pts
				juice.fire("takedown", car.global_position, 1.0, {"points": pts, "vel": car.linear_velocity, "node": car})
				tele.count("takedowns")
				_bump_combo()
				player.nitro = min(1.0, player.nitro + 0.35)


func end_run(o: String) -> void:
	if state != "play":
		return
	state = "ended"
	outcome = o
	_end_t = 0.0
	juice.fire("end", player.global_position)
	var title: String = {"escaped": "ESCAPED", "busted": "BUSTED", "wrecked": "WRECKED", "timeout": "TIME UP"}[o]
	var stats = "TIME  %d:%02d      DISTANCE  %.1f km      TOP SPEED  %d km/h\nNEAR MISSES  %d      TAKEDOWNS  %d      COPS SHAKEN  %d\nSCORE  %s" % [
		int(t) / 60, int(t) % 60, distance / 1000.0, int(top_speed_seen * 3.6),
		tele.counters.get("near_miss", 0), tele.counters.get("takedowns", 0), tele.counters.get("shook", 0), hud._fmt(score)]
	hud.show_end(title, stats)
	print("[run] %s outcome=%s t=%.1f score=%d" % [run_tag, o, t, score])
	var ks = prof.keys()
	ks.sort_custom(func(a, b): return prof[a] > prof[b])
	for k in ks:
		print("[prof] %-14s %8.1f ms total" % [k, prof[k] / 1000.0])
	if mode == "sim" or mode == "shots":
		_write_run()


func _write_run() -> void:
	var path = ProjectSettings.globalize_path("res://sim_results/%s/run_%s.json" % [iter, run_tag if run_tag != "" else mode])
	tele.write(path, {
		"bot": bot_skill, "seed": seed_v, "outcome": outcome, "time": snappedf(t, 0.01), "score": score,
		"distance": snappedf(distance, 0.1), "top_speed": snappedf(top_speed_seen, 0.1),
		"offroad_s": snappedf(offroad_time, 0.01), "slow_time": snappedf(juice.slow_time, 0.01),
		"first_cop_close": snappedf(_first_cop_close, 0.01), "max_popups": hud.max_popups,
		"max_trauma_hold": snappedf(cam.max_trauma_hold, 0.01), "traffic_spawned": traffic.spawned,
		"popins": traffic.popins, "cops_spawned": police.spawned, "props": road.stats.props,
		"length_built": road.stats.length_built, "fx": fx.counts, "audio": sfx.played,
	})


func _next_sim() -> void:
	var q: Array = Engine.get_meta("sim_queue")
	if q.is_empty():
		print("[sim] all runs done")
		get_tree().quit()
		return
	set_physics_process(false)
	get_tree().call_deferred("reload_current_scene")


# ------------------------------------------------------------------ time of day

func _update_tod(time_s: float) -> void:
	var k: float = clamp(time_s / 185.0, 0.0, 1.0)
	var elev: float = lerp(26.0, 4.0, k)
	sun.rotation_degrees = Vector3(-elev, 200.0 - k * 15.0, 0.0)
	sun.light_color = Color(1.0, 0.86, 0.66).lerp(Color(1.0, 0.5, 0.25), k)
	sun.light_energy = lerp(1.45, 0.95, k)
	if sky_mat != null:
		sky_mat.sky_top_color = Color(0.3, 0.45, 0.72).lerp(Color(0.16, 0.18, 0.38), k)
		sky_mat.sky_horizon_color = Color(0.95, 0.74, 0.52).lerp(Color(1.0, 0.5, 0.3), k)
		env.fog_light_color = Color(0.9, 0.72, 0.56).lerp(Color(0.85, 0.45, 0.32), k)
		env.ambient_light_energy = lerp(0.8, 0.55, k)


# ------------------------------------------------------------------ shots / perf

func _write_perf() -> void:
	if shots_done.has("perf_written"):
		return
	shots_done["perf_written"] = true
	var arr = Array(perf_frames)
	arr.sort()
	var n = arr.size()
	var res = {"frames": n, "p50": arr[int(n * 0.5)], "p95": arr[int(n * 0.95)], "p99": arr[int(n * 0.99)], "max": arr[n - 1],
		"over_50ms": arr.filter(func(x): return x > 50.0).size(), "nodes": get_tree().get_node_count(),
		"resolution": str(get_viewport().get_visible_rect().size)}
	var path = ProjectSettings.globalize_path("res://sim_results/%s/perf.json" % iter)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(res, " "))
	f.close()
	print("[perf] ", res)
	get_tree().quit()


func _shot(name: String) -> void:
	if shots_done.has(name):
		return
	shots_done[name] = true
	await RenderingServer.frame_post_draw
	var img = get_viewport().get_texture().get_image()
	var dir = ProjectSettings.globalize_path("res://shots/%s" % iter)
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png("%s/%s.png" % [dir, name])
	print("[shot] ", name)


var _cine_left = 0.0

func _shots_tick() -> void:
	var timed = {3.0: "01_cold_open", 12.0: "02_traffic", 40.0: "05_mid_chase", 70.0: "07_heat3", 105.0: "09_heat4", 135.0: "11_heat5", 160.0: "12_dusk"}
	for k in timed.keys():
		if t >= k and t < k + 1.0:
			_shot(timed[k])
	# triggered shots
	for f in road.forks_ahead(player.rp, player.rs, 400.0):
		var d: float = f.s - player.rs
		if d < 330.0 and d > 250.0 and f.decided:
			_shot("03_fork_sign_%s" % ("block" if f.block == 1 else ("closed" if f.block == 2 else ("final" if f.final else "open"))))
	for rb in police.roadblocks:
		var rel: Vector3 = rb.pos - player.global_position
		if rel.length() < 190.0 and rel.dot(player.fwd()) > 0.0:
			_shot("04_roadblock_view")
	if tele.counters.get("takedowns", 0) >= 1 and not shots_done.has("06_takedown"):
		_shot("06_takedown")
	if tele.counters.get("razor", 0) >= 1:
		_shot("08_razor")
	if player.using_nitro and t > 20.0:
		_shot("10_nitro")
	# cinematic side angle at 50 s and 95 s
	if (t > 50.0 and t < 50.2) or (t > 95.0 and t < 95.2):
		cam.cinematic = true
		cam.cine_offset = Vector3(6.5, 1.6, 3.0)
		_cine_left = 0.25
	if cam.cinematic:
		_cine_left -= get_process_delta_time()
		if _cine_left < 0.1:
			_shot("13_cinematic_%d" % int(t))
		if _cine_left <= 0.0:
			cam.cinematic = false
	if state != "play" and _end_t > 1.2:
		_shot("14_end_screen")
		if _end_t > 1.6:
			get_tree().quit()

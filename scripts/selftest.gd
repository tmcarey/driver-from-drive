extends Node
## --selftest: road generation checks, handling benches, HUD/audio/juice catalog checks.
## Writes sim_results/<iter>/selftest.json and exits with code 0 (all pass) or 1.

var main = null
var results: Array = []
var bench = {}
var road_stats = {}
var juice_catalog = {}
var hud_widgets: Array = []
var audio_ok = {}
const DT := 1.0 / 60.0


func check(name: String, ok: bool, info = "") -> void:
	results.append({"name": name, "ok": ok, "info": str(info)})
	print("[selftest] %s %s %s" % ["PASS" if ok else "FAIL", name, str(info)])


func run(p_main) -> void:
	main = p_main
	_guarded()


func _guarded() -> void:
	get_tree().create_timer(150.0, true, false, true).timeout.connect(func():
		check("watchdog_timeout", false, "selftest exceeded 150 s")
		_finish())
	await get_tree().process_frame
	_test_road()
	await _test_handling()
	_test_hud_audio_juice()
	_finish()


func _finish() -> void:
	var fails = results.filter(func(r): return not r.ok).size()
	var out = {"pass": results.size() - fails, "fail": fails, "tests": results, "bench": bench, "road": road_stats,
		"juice_catalog": juice_catalog, "hud_widgets": hud_widgets, "audio": audio_ok}
	var path = ProjectSettings.globalize_path("res://sim_results/%s/selftest.json" % main.iter)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " "))
	f.close()
	print("[selftest] %d passed, %d failed" % [results.size() - fails, fails])
	get_tree().quit(1 if fails > 0 else 0)


# ------------------------------------------------------------------ road

func _test_road() -> void:
	var all_spacings: Array = []
	var all_min_r = 1e9
	var curved = 0
	var total = 0
	var inter = 0
	var pairs = {}
	var nan = 0
	for seed_i in [11, 22, 33]:
		var rn = RoadNet.new()
		rn.build_props = false
		add_child(rn)
		rn.init(seed_i, null)
		var rng = RandomNumberGenerator.new()
		rng.seed = seed_i
		var p = rn.new_path(Vector3.ZERO, 0.0, 0.0, null, null)
		p.next_fork_s = 400.0 + rng.randf_range(560.0, 700.0)
		var s = 0.0
		var travelled = 0.0
		var last_fork_at = 0.0
		var route: Array = []   # [path, i]
		while travelled < 20000.0:
			rn.extend(p, s + RoadNet.GEN_AHEAD)
			for f in p.forks:
				if f.ramp.alive:
					rn.extend(f.ramp, max(0.0, s - f.s) + RoadNet.GEN_AHEAD)
			var next_f = null
			for f in p.forks:
				if f.s > s and (next_f == null or f.s < next_f.s):
					next_f = f
			if next_f != null and next_f.s <= s + 100.0:
				all_spacings.append(travelled + (next_f.s - s) - last_fork_at)
				last_fork_at = travelled + (next_f.s - s)
				for i in range(int(s / RoadNet.STEP), next_f.idx):
					route.append([p, i])
				travelled += next_f.s - s
				next_f.resolved = true
				if rng.randf() < 0.5:
					rn.abandon(p, next_f.s)
					p = next_f.ramp
					s = 0.0
				else:
					rn.abandon(next_f.ramp)
					s = next_f.s
				continue
			for i in range(int(s / RoadNet.STEP), int((s + 100.0) / RoadNet.STEP)):
				route.append([p, i])
			s += 100.0
			travelled += 100.0
		# metrics along the route
		for k in range(1, route.size() - 1):
			var e = route[k]
			var pp: RoadNet.RoadPath = e[0]
			var i: int = e[1]
			if i < 1 or i >= pp.ths.size() - 1:
				continue
			var dth: float = abs(pp.ths[i + 1] - pp.ths[i - 1]) * 0.5
			total += 1
			if dth > RoadNet.STEP / 2000.0:
				curved += 1
			if dth > 1e-6:
				all_min_r = min(all_min_r, RoadNet.STEP / dth)
			if is_nan(pp.pts[i].x) or is_nan(pp.pts[i].z):
				nan += 1
		# intersections: any sample of one path within 2*HW-1 of another unrelated path's sample
		for pth in rn.paths:
			for i in range(0, pth.pts.size(), 2):
				var c = rn._cell(pth.pts[i])
				for dx in range(-1, 2):
					for dz in range(-1, 2):
						var key = c + Vector2i(dx, dz)
						if not rn.grid.has(key):
							continue
						for ent in rn.grid[key]:
							if ent.x <= pth.id:
								continue
							var o: RoadNet.RoadPath = rn.by_id[ent.x]
							if rn._related(pth, i, o, ent.y):
								continue
							if RoadNet._d2(pth.pts[i], o.pts[ent.y]) < pow(2.0 * RoadNet.HW - 1.0, 2):
								inter += 1
								var kk = "%d(%s)-%d(%s)" % [pth.id, str(pth.fork.main.id) if pth.fork else "r", o.id, str(o.fork.main.id) if o.fork else "r"]
								if not pairs.has(kk): pairs[kk] = [0, i, ent.y, pth.alive, o.alive]
								pairs[kk][0] += 1
		rn.queue_free()
	var in_band = all_spacings.filter(func(x): return x >= 600.0 and x <= 1100.0).size()
	road_stats = {"fork_spacings": all_spacings, "fork_in_band": float(in_band) / max(1, all_spacings.size()),
		"min_radius": all_min_r, "curved_share": float(curved) / max(1, total), "intersections": inter, "pairs": pairs, "nan": nan}
	check("road_no_nan", nan == 0, nan)
	check("road_forks_exist", all_spacings.size() >= 40, all_spacings.size())
	check("road_fork_spacing_band", in_band == all_spacings.size(), "%d/%d" % [in_band, all_spacings.size()])
	check("road_min_radius", all_min_r >= 250.0, all_min_r)
	check("road_no_intersections", inter == 0, inter)


# ------------------------------------------------------------------ handling benches

func _make_car() -> Car:
	var c = Car.new()
	c.setup(Car.Kind.PLAYER, "sedan-sports", 1300.0)
	add_child(c)
	c.top_speed = 52.0
	c.nitro_speed = 68.0
	return c


func _steps(n: int) -> void:
	for k in n:
		await get_tree().physics_frame


func _test_handling() -> void:
	var gb = StaticBody3D.new()
	gb.collision_layer = 2
	var gcs = CollisionShape3D.new()
	gcs.shape = WorldBoundaryShape3D.new()
	gb.add_child(gcs)
	add_child(gb)
	var c = _make_car()
	# 0-100
	c.place(Vector3.ZERO, 0.0, 0.0)
	c.in_throttle = 1.0
	var tt = 0.0
	while c.speed < 27.78 and tt < 20.0:
		await get_tree().physics_frame
		tt += DT
	bench["accel_0_100"] = snappedf(tt, 0.01)
	# top speed
	var last = 0.0
	for k in 30:
		await _steps(60)
		if abs(c.speed - last) < 0.02:
			break
		last = c.speed
	bench["top_kmh"] = snappedf(c.speed * 3.6, 0.1)
	c.infinite_nitro = true
	c.in_nitro = true
	await _steps(60 * 15)
	bench["nitro_top_kmh"] = snappedf(c.speed * 3.6, 0.1)
	c.in_nitro = false
	c.infinite_nitro = false
	# braking 100-0
	c.place(Vector3.ZERO, 0.0, 27.78)
	c.in_throttle = -1.0
	var p0 = c.global_position
	tt = 0.0
	while c.speed > 0.3 and tt < 10.0:
		await get_tree().physics_frame
		tt += DT
	bench["brake_100_0_m"] = snappedf(c.global_position.distance_to(p0), 0.1)
	# lane change at 150 km/h
	c.place(Vector3.ZERO, 0.0, 41.67)
	c.in_throttle = 0.0
	await _steps(2)
	var start = c.global_position
	var d0 = RoadNet.dir(0.0)
	var r0 = RoadNet.rgt(0.0)
	tt = 0.0
	var lc_t = -1.0
	while tt < 4.0:
		var along = (c.global_position - start).dot(d0)
		var tgt = start + d0 * (along + 6.0 + c.speed * 0.25) + r0 * 4.0
		c.in_steer = c.steer_to(tgt, 1.9, 0.12)
		c.in_throttle = clamp((41.67 - c.speed) * 0.3, -1.0, 1.0)
		await get_tree().physics_frame
		tt += DT
		var lat = (c.global_position - start).dot(r0)
		if lc_t < 0.0 and lat >= 3.6:
			lc_t = tt
	bench["lane_change_s"] = snappedf(lc_t, 0.01)
	var overshoot = (c.global_position - start).dot(r0) - 4.0
	bench["lane_change_settle_err_m"] = snappedf(overshoot, 0.01)
	# drift entry at 120 km/h
	c.in_steer = 0.0
	c.place(Vector3(0, 0, -500), 0.0, 33.33)
	await _steps(2)
	var v0 = c.linear_velocity.length()
	c.in_handbrake = true
	c.in_steer = 1.0
	c.in_throttle = 1.0
	tt = 0.0
	var slip_t = -1.0
	var max_slip = 0.0
	while tt < 1.0:
		await get_tree().physics_frame
		tt += DT
		max_slip = max(max_slip, c.slip_deg)
		if slip_t < 0.0 and c.slip_deg >= 15.0:
			slip_t = tt
	bench["drift_entry_s"] = snappedf(slip_t, 0.01)
	bench["drift_speed_keep"] = snappedf(c.linear_velocity.length() / v0, 0.01)
	bench["drift_max_slip"] = snappedf(max_slip, 0.1)
	c.in_handbrake = false
	c.in_steer = 0.0
	# steering response at 100 km/h
	c.place(Vector3(0, 0, -1500), 0.0, 27.78)
	c.in_throttle = 0.0
	await _steps(3)
	c.in_steer = 1.0
	var rates: Array = []
	for k in 60:
		await get_tree().physics_frame
		rates.append(abs(c.angular_velocity.y))
	var final_rate: float = rates[rates.size() - 1]
	var resp = -1.0
	for k in rates.size():
		if rates[k] >= final_rate * 0.63:
			resp = (k + 1) * DT
			break
	bench["steer_response_s"] = snappedf(resp, 0.001)
	bench["yaw_rate_100kmh"] = snappedf(final_rate, 0.01)
	c.in_steer = 0.0
	# collision damage: car into a parked heavy car at 72 km/h
	var other = Car.new()
	other.setup(Car.Kind.PARKED, "police", 2600.0)
	add_child(other)
	other.place(Vector3(0, 0, -3040), PI * 0.5, 0.0)
	c.place(Vector3(0, 0, -3000), 0.0, 20.0)
	var hits: Array = []
	c.impacted.connect(func(_car, _o, dv, _p): hits.append(dv))
	c.in_throttle = 1.0
	await _steps(150)
	print("[selftest] crash dbg pos=", c.global_position, " other=", other.global_position, " v=", c.linear_velocity)
	var max_dv: float = hits.max() if hits.size() > 0 else 0.0
	bench["crash_dv_72kmh"] = snappedf(max_dv, 0.1)
	check("crash_detected", max_dv > 8.0, max_dv)
	# benches as checks (gate = sane values; scoring bands live in analyze.py)
	check("bench_accel_sane", bench.accel_0_100 > 1.5 and bench.accel_0_100 < 10.0, bench.accel_0_100)
	check("bench_top_sane", bench.top_kmh > 140.0 and bench.top_kmh < 260.0, bench.top_kmh)
	check("bench_nitro_faster", bench.nitro_top_kmh > bench.top_kmh + 20.0, bench.nitro_top_kmh)
	check("bench_brake_sane", bench.brake_100_0_m > 10.0 and bench.brake_100_0_m < 80.0, bench.brake_100_0_m)
	check("bench_lane_change", bench.lane_change_s > 0.0, bench.lane_change_s)
	check("bench_drift_happens", bench.drift_entry_s > 0.0, bench.drift_entry_s)
	c.queue_free()
	other.queue_free()


# ------------------------------------------------------------------ hud / audio / juice

class DummyCam extends ChaseCam:
	pass

func _test_hud_audio_juice() -> void:
	var sfx = Sfx.new()
	add_child(sfx)
	for k in ["engine_lo", "engine_hi", "screech", "wind", "scrape", "whoosh", "radio", "nitro", "boom"]:
		var s: AudioStreamWAV = sfx.streams[k]
		audio_ok[k] = s != null and s.data.size() > 1000
	audio_ok["siren"] = sfx.siren_stream != null and sfx.siren_stream.data.size() > 1000
	check("audio_streams", audio_ok.values().all(func(x): return x), audio_ok)
	# HUD widgets
	var hud = Hud.new()
	hud.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(hud)
	hud.build(null)
	for n in ["Speed", "Bars", "Heat", "Banner", "Radar", "Bust", "Time"]:
		if hud.root.get_node_or_null(n) != null:
			hud_widgets.append(n)
	check("hud_widgets", hud_widgets.size() == 7, hud_widgets)
	# juice catalog: fire every event and record which channels it drives
	var fx = Fx.new()
	add_child(fx)
	var cam = ChaseCam.new()
	add_child(cam)
	var tele = Telemetry.new()
	add_child(tele)
	var j = Juice.new()
	j.cam = cam
	j.fx = fx
	j.sfx = sfx
	j.hud = hud
	j.tele = tele
	add_child(j)
	var types = ["crash_light", "crash_heavy", "near_miss", "razor", "takedown", "nitro", "drift", "shook", "roadblock_dodge", "spikes", "scrape", "heat_up"]
	for ty in types:
		j.fire(ty, Vector3.ZERO, 1.0, {"player": true, "points": 100, "count": 1, "heat": 2})
	for e in tele.events:
		juice_catalog[e.type] = e.ch
	Engine.time_scale = 1.0
	var need = {"crash_light": 3, "crash_heavy": 6, "near_miss": 4, "takedown": 7, "nitro": 4, "drift": 3, "shook": 3}
	var ok = true
	for k in need.keys():
		if juice_catalog.get(k, []).size() < need[k]:
			ok = false
	check("juice_catalog_coverage", ok, need)
	var all_audio = true
	for k in juice_catalog.keys():
		if not juice_catalog[k].has("audio"):
			all_audio = false
	check("juice_all_events_have_audio", all_audio, "")

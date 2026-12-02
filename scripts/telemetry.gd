class_name Telemetry
extends Node
## Per-run metrics: event log (with juice channels), counters, 0.5 s timeline samples, fork outcomes.

var game = null
var events: Array = []
var timeline: Array = []
var counters = {}
var forks: Array = []
var _acc = 0.0
var max_body_speed = 0.0
var nan_count = 0
var node_samples: Array = []


func event(type: String, mag: float, channels: Array) -> void:
	var t: float = game.t if game != null else 0.0
	events.append({"t": snappedf(t, 0.01), "type": type, "mag": snappedf(mag, 0.01), "ch": channels})


func count(k: String, n: int = 1) -> void:
	counters[k] = counters.get(k, 0) + n


func tick(dt: float) -> void:
	_acc += dt
	if _acc < 0.5:
		return
	_acc = 0.0
	var P: Car = game.player
	var nearest = 9999.0
	for c in game.police.chasing():
		nearest = min(nearest, c.global_position.distance_to(P.global_position))
	for c in game.all_cars():
		if not is_instance_valid(c):
			continue
		var v: Vector3 = c.linear_velocity
		if is_nan(v.x) or is_nan(c.global_position.x):
			nan_count += 1
		else:
			max_body_speed = max(max_body_speed, v.length())
	timeline.append({
		"t": snappedf(game.t, 0.01), "heat": game.heat, "speed": snappedf(P.speed, 0.1),
		"cops": game.police.chasing().size(), "traffic": game.traffic.cars.size(),
		"nearest_cop": snappedf(nearest, 0.1), "health": snappedf(P.health, 0.1),
		"fov": snappedf(game.cam.fov, 0.1), "nitro": snappedf(P.nitro, 0.01),
		"offroad": P.offroad, "trauma": snappedf(game.cam.trauma, 0.01),
		"popups": game.hud.popups.size(), "bust": snappedf(game.police.bust, 0.01),
		"ts": snappedf(Engine.time_scale, 0.01), "nodes": game.get_tree().get_node_count(),
		"drifting": P.drifting, "nitro_on": P.using_nitro,
	})


func write(path: String, extra: Dictionary) -> void:
	var d = extra.duplicate()
	d["events"] = events
	d["timeline"] = timeline
	d["counters"] = counters
	d["forks"] = forks
	d["max_body_speed"] = max_body_speed
	d["nan_count"] = nan_count
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(d, " "))
	f.close()

class_name Juice
extends Node
## Central feedback hub. Every gameplay event goes through fire(), which triggers the channels
## (shake, hitstop, slowmo, fov, vfx, debris, light, audio, ui) and logs them for the scorecard.

var game = null
var cam: ChaseCam = null
var hud = null
var fx: Fx = null
var sfx: Sfx = null
var tele = null

var _slow_left = 0.0
var _slow_scale = 1.0
var _stop_left = 0.0
var slow_time = 0.0        # unscaled seconds spent below time_scale 0.95
var enabled_slowmo = true


func fire(type: String, pos: Vector3, mag: float = 1.0, extra: Dictionary = {}) -> void:
	var ch: Array = []
	var player_involved: bool = extra.get("player", false)
	match type:
		"crash_light":
			cam.add_trauma(0.2 * mag); ch.append("shake")
			fx.sparks(pos, 14, extra.get("vel", Vector3.ZERO)); ch.append("vfx")
			sfx.impact("light" if mag < 0.7 else "medium", pos, player_involved); ch.append("audio")
			if player_involved:
				hud.flash_damage(0.25); ch.append("ui")
		"crash_heavy":
			cam.add_trauma(0.55 * mag + 0.15); ch.append("shake")
			hitstop(0.055); ch.append("hitstop")
			cam.kick_fov(6.0); ch.append("fov")
			fx.sparks(pos, 50, extra.get("vel", Vector3.ZERO)); ch.append("vfx")
			fx.puff(pos, true)
			fx.spawn_debris(pos, 3, extra.get("vel", Vector3.ZERO)); ch.append("debris")
			sfx.impact("heavy", pos, player_involved)
			sfx.impact("glass", pos, player_involved); ch.append("audio")
			if player_involved:
				hud.flash_damage(0.75); ch.append("ui")
				hud.chroma(0.6); ch.append("post")
		"near_miss", "razor":
			var razor = type == "razor"
			hud.popup("RAZOR MISS" if razor else "NEAR MISS", "+%d" % extra.get("points", 100), Color(1.0, 0.85, 0.2) if razor else Color(0.6, 0.95, 1.0)); ch.append("ui")
			sfx.one_shot("whoosh", -3.0 if razor else -6.0, randf_range(0.9, 1.2)); ch.append("audio")
			cam.kick_fov(5.0 if razor else 3.0); ch.append("fov")
			hud.flash_nitro(); ch.append("ui_nitro")
			cam.add_trauma(0.08); ch.append("shake")
			if razor:
				slowmo(0.22, 0.55); ch.append("slowmo")
		"takedown":
			slowmo(0.75, 0.28); ch.append("slowmo")
			cam.add_trauma(0.6); ch.append("shake")
			cam.kick_fov(10.0); ch.append("fov")
			fx.sparks(pos, 60, extra.get("vel", Vector3.ZERO)); ch.append("vfx")
			fx.puff(pos, true)
			fx.spawn_debris(pos, 8, extra.get("vel", Vector3.ZERO)); ch.append("debris")
			fx.flash(pos, Color(1.0, 0.6, 0.25), 18.0, 30.0); ch.append("light")
			sfx.one_shot("boom", 0.0)
			sfx.impact("heavy", pos, true); ch.append("audio")
			hud.popup("TAKEDOWN!", "+%d" % extra.get("points", 1000), Color(1.0, 0.35, 0.2), true); ch.append("ui")
			hud.chroma(0.9); ch.append("post")
			if extra.has("node") and cam.focus(extra.node, 1.1):
				ch.append("camera_cut")
		"nitro":
			cam.kick_fov(8.0); ch.append("fov")
			sfx.one_shot("nitro", -2.0); ch.append("audio")
			hud.chroma(0.5); ch.append("post")
			cam.add_trauma(0.18); ch.append("shake")
			ch.append("vfx")  # exhaust flame + light are driven continuously by Fx while nitro is on
		"drift":
			ch.append_array(["vfx", "audio", "camera"])  # tyre smoke + skids, screech loop, velocity-aligned cam
			if extra.has("points"):
				hud.popup("DRIFT", "+%d" % extra.points, Color(0.8, 0.6, 1.0)); ch.append("ui")
		"shook":
			var n: int = extra.get("count", 1)
			hud.popup("SHOOK %d COP%s" % [n, "S" if n > 1 else ""], "+%d" % extra.get("points", 500), Color(0.5, 1.0, 0.6), true); ch.append("ui")
			sfx.one_shot("radio", -4.0); ch.append("audio")
			cam.kick_fov(4.0); ch.append("fov")
			hud.banner_flash(Color(0.3, 1.0, 0.5)); ch.append("ui_banner")
		"roadblock_dodge":
			hud.popup("ROADBLOCK DODGED", "+%d" % extra.get("points", 750), Color(1.0, 0.7, 0.3), true); ch.append("ui")
			sfx.one_shot("radio", -4.0, 0.9); ch.append("audio")
			cam.kick_fov(4.0); ch.append("fov")
			slowmo(0.2, 0.7); ch.append("slowmo")
		"spikes":
			hud.popup("TIRES BLOWN", "", Color(1.0, 0.3, 0.2), true); ch.append("ui")
			sfx.impact("plate", pos, true); ch.append("audio")
			fx.sparks(pos, 30); ch.append("vfx")
			cam.add_trauma(0.4); ch.append("shake")
		"scrape":
			fx.sparks(pos, 8, extra.get("vel", Vector3.ZERO)); ch.append("vfx")
			sfx.scrape_level = 1.0; ch.append("audio")
			cam.add_trauma(0.03); ch.append("shake")
		"heat_up":
			hud.popup("HEAT %d" % extra.get("heat", 1), "", Color(1.0, 0.25, 0.25), true); ch.append("ui")
			sfx.one_shot("radio", -6.0, 1.15); ch.append("audio")
			hud.banner_flash(Color(1, 0.2, 0.2)); ch.append("ui_banner")
		"end":
			slowmo(1.2, 0.25); ch.append("slowmo")
			cam.add_trauma(0.3); ch.append("shake")
			sfx.one_shot("radio", 0.0, 0.8); ch.append("audio")
			ch.append("ui")
	if tele != null:
		tele.event(type, mag, ch)


func hitstop(t: float) -> void:
	if not enabled_slowmo:
		return
	_stop_left = max(_stop_left, t)


func slowmo(t: float, scale: float) -> void:
	if not enabled_slowmo:
		return
	if _slow_left <= 0.0 or scale < _slow_scale:
		_slow_scale = scale
	_slow_left = max(_slow_left, t)


func _process(dt: float) -> void:
	var udt = dt / max(Engine.time_scale, 0.01)
	var ts = 1.0
	if _stop_left > 0.0:
		_stop_left -= udt
		ts = 0.05
	elif _slow_left > 0.0:
		_slow_left -= udt
		# ease back in during the last 30% of the slowmo
		ts = _slow_scale
		if _slow_left < 0.15:
			ts = lerp(1.0, _slow_scale, clamp(_slow_left / 0.15, 0.0, 1.0))
	Engine.time_scale = ts
	if ts < 0.95:
		slow_time += udt


func reset() -> void:
	Engine.time_scale = 1.0
	_slow_left = 0.0
	_stop_left = 0.0

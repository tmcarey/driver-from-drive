class_name Sfx
extends Node
## Procedural audio (engine, siren, screech, wind, scrape, whoosh, radio, nitro, boom) plus Kenney impacts.

const SR := 22050

var engine_lo: AudioStreamPlayer
var engine_hi: AudioStreamPlayer
var wind: AudioStreamPlayer
var screech: AudioStreamPlayer
var scrape: AudioStreamPlayer
var siren_stream: AudioStreamWAV
var streams = {}
var pool3d: Array = []
var pool2d: Array = []
var _p3 = 0
var _p2 = 0
var scrape_level = 0.0
var played = {}


func _ready() -> void:
	streams.engine_lo = _gen_engine(55.0, 0.0)
	streams.engine_hi = _gen_engine(110.0, 1.0)
	siren_stream = _gen_siren()
	streams.screech = _gen_noise_loop(1.2, 1100.0, 9.0, 0.5)
	streams.wind = _gen_noise_loop(2.0, 350.0, 0.7, 0.0)
	streams.scrape = _gen_noise_loop(1.0, 3200.0, 2.0, 0.8)
	streams.whoosh = _gen_whoosh()
	streams.radio = _gen_radio()
	streams.nitro = _gen_nitro()
	streams.boom = _gen_boom()
	engine_lo = _loop_player(streams.engine_lo, -6.0)
	engine_hi = _loop_player(streams.engine_hi, -40.0)
	wind = _loop_player(streams.wind, -40.0)
	screech = _loop_player(streams.screech, -60.0)
	scrape = _loop_player(streams.scrape, -60.0)
	for i in 14:
		var p = AudioStreamPlayer3D.new()
		p.unit_size = 14.0
		p.max_distance = 220.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		pool3d.append(p)
	for i in 8:
		var p2 = AudioStreamPlayer.new()
		add_child(p2)
		pool2d.append(p2)
	var lim = AudioEffectLimiter.new()
	lim.ceiling_db = -0.5
	lim.threshold_db = -3.0
	AudioServer.add_bus_effect(0, lim)


func _loop_player(s: AudioStream, db: float) -> AudioStreamPlayer:
	var p = AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	p.autoplay = false
	add_child(p)
	p.play()
	return p


func _to_wav(buf: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data = PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		var v = int(clamp(buf[i], -1.0, 1.0) * 32000.0)
		data.encode_s16(i * 2, v)
	var w = AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w


func _gen_engine(f0: float, bright: float) -> AudioStreamWAV:
	var n = SR
	var buf = PackedFloat32Array()
	buf.resize(n)
	var rng = RandomNumberGenerator.new()
	rng.seed = 7
	var lp = 0.0
	for i in n:
		var t = float(i) / SR
		var ph = fmod(f0 * t, 1.0)
		var saw = ph * 2.0 - 1.0
		var s = 0.45 * saw * (0.4 + bright * 0.6)
		s += 0.5 * sin(TAU * f0 * t) + 0.3 * sin(TAU * f0 * 2.0 * t + 0.4) + 0.18 * sin(TAU * f0 * 0.5 * t)
		s += 0.15 * sin(TAU * f0 * 3.0 * t) * bright
		var pulse = pow(max(0.0, sin(TAU * f0 * 0.5 * t)), 6.0)
		s *= 0.7 + 0.5 * pulse
		s += (rng.randf() * 2.0 - 1.0) * 0.08
		lp += (s - lp) * (0.35 + 0.4 * bright)
		buf[i] = tanh(lp * 1.6) * 0.55
	return _to_wav(buf, true)


func _gen_siren() -> AudioStreamWAV:
	var dur = 3.0
	var n = int(SR * dur)
	var buf = PackedFloat32Array()
	buf.resize(n)
	var ph = 0.0
	for i in n:
		var t = float(i) / SR
		var f = 1050.0 + 430.0 * sin(TAU * t / dur - PI * 0.5)
		ph += f / SR
		var s = tanh(3.0 * sin(TAU * ph)) * 0.5 + 0.15 * sin(TAU * ph * 2.0)
		buf[i] = s * 0.42
	return _to_wav(buf, true)


func _svf(buf: PackedFloat32Array, fc: float, q: float) -> PackedFloat32Array:
	var f = 2.0 * sin(PI * fc / SR)
	var low = 0.0
	var band = 0.0
	var out = PackedFloat32Array()
	out.resize(buf.size())
	for i in buf.size():
		var high = buf[i] - low - band / q
		band += f * high
		low += f * band
		out[i] = band
	return out


func _noise(n: int, seed_v: int) -> PackedFloat32Array:
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_v
	var b = PackedFloat32Array()
	b.resize(n)
	for i in n:
		b[i] = rng.randf() * 2.0 - 1.0
	return b


func _crossfade_loop(buf: PackedFloat32Array, fade: int) -> PackedFloat32Array:
	var n = buf.size() - fade
	var out = PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = buf[i]
	for i in fade:
		var a = float(i) / fade
		out[i] = buf[i] * a + buf[n + i] * (1.0 - a)
	return out


func _norm(b: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m = 0.0001
	for v in b:
		m = max(m, abs(v))
	for i in b.size():
		b[i] = b[i] / m * peak
	return b


func _gen_noise_loop(dur: float, fc: float, q: float, flutter: float) -> AudioStreamWAV:
	var n = int(SR * (dur + 0.2))
	var b = _svf(_noise(n, int(fc)), fc, q)
	if flutter > 0.0:
		for i in n:
			var t = float(i) / SR
			b[i] *= 1.0 - flutter * 0.5 * (1.0 + sin(TAU * 23.0 * t) * sin(TAU * 7.0 * t))
	b = _norm(b, 0.6)
	return _to_wav(_crossfade_loop(b, int(SR * 0.2)), true)


func _gen_whoosh() -> AudioStreamWAV:
	var n = int(SR * 0.7)
	var nz = _noise(n, 3)
	var out = PackedFloat32Array()
	out.resize(n)
	var low = 0.0
	var band = 0.0
	for i in n:
		var t = float(i) / n
		var fc: float = lerp(2600.0, 400.0, t)
		var f = 2.0 * sin(PI * fc / SR)
		var high = nz[i] - low - band / 1.5
		band += f * high
		low += f * band
		var env: float = min(1.0, t * 8.0) * pow(1.0 - t, 2.0)
		out[i] = band * env
	return _to_wav(_norm(out, 0.7), false)


func _gen_radio() -> AudioStreamWAV:
	var n = int(SR * 0.55)
	var out = PackedFloat32Array()
	out.resize(n)
	var nz = _noise(n, 9)
	for i in n:
		var t = float(i) / SR
		var s = 0.0
		if t < 0.12:
			s = sin(TAU * 1250.0 * t) * 0.5
		elif t > 0.16 and t < 0.28:
			s = sin(TAU * 880.0 * t) * 0.5
		s += nz[i] * 0.12 * (1.0 - t / 0.55)
		out[i] = s
	return _to_wav(out, false)


func _gen_nitro() -> AudioStreamWAV:
	var n = int(SR * 0.9)
	var nz = _svf(_noise(n, 5), 700.0, 0.8)
	var out = PackedFloat32Array()
	out.resize(n)
	for i in n:
		var t = float(i) / n
		var env: float = min(1.0, t * 20.0) * pow(1.0 - t, 1.5)
		out[i] = nz[i] * env + sin(TAU * 70.0 * t * 0.9) * 0.3 * env
	return _to_wav(_norm(out, 0.8), false)


func _gen_boom() -> AudioStreamWAV:
	var n = int(SR * 1.4)
	var nz = _noise(n, 11)
	var out = PackedFloat32Array()
	out.resize(n)
	var lp = 0.0
	for i in n:
		var t = float(i) / SR
		var a: float = 0.02 + 0.3 * exp(-t * 5.0)
		lp += (nz[i] - lp) * a
		out[i] = (lp * 3.0 + sin(TAU * 48.0 * t) * 0.6) * exp(-t * 2.6)
	return _to_wav(_norm(out, 0.9), false)


# ------------------------------------------------------------------ playback

func _gear_rpm(spd: float) -> float:
	var bands = [0.0, 14.0, 25.0, 35.0, 45.0, 55.0, 75.0]
	var s: float = abs(spd)
	for g in range(bands.size() - 1):
		if s < bands[g + 1]:
			return 0.22 + 0.78 * (s - bands[g]) / (bands[g + 1] - bands[g])
	return 1.0


func update_player(car: Car, dt: float, active: bool) -> void:
	if car == null or not is_instance_valid(car):
		return
	var rpm = _gear_rpm(car.speed)
	var thr: float = max(car.in_throttle, 1.0 if car.using_nitro else 0.0)
	var pitch = 0.6 + rpm * 1.3 + (0.12 if car.using_nitro else 0.0)
	if car.wrecked or not active:
		pitch = lerp(engine_lo.pitch_scale, 0.5, dt * 2.0)
		thr = 0.0
	engine_lo.pitch_scale = max(0.3, pitch)
	engine_hi.pitch_scale = max(0.3, pitch)
	engine_lo.volume_db = lerp(engine_lo.volume_db, -9.0 + thr * 4.0, dt * 8.0)
	engine_hi.volume_db = lerp(engine_hi.volume_db, -22.0 + rpm * 10.0 + thr * 4.0, dt * 8.0)
	var sp: float = abs(car.speed)
	wind.volume_db = linear_to_db(clamp(sp / 70.0, 0.001, 1.0) ** 2 * 0.7)
	wind.pitch_scale = 0.8 + sp / 120.0
	var sk = 0.0
	if car.drifting and car.on_road:
		sk = clamp(car.slip_deg / 30.0, 0.3, 1.0)
	elif car.in_throttle < -0.5 and car.speed > 20.0:
		sk = 0.4
	screech.volume_db = lerp(screech.volume_db, linear_to_db(max(sk * 0.55, 0.0005)), dt * 12.0)
	screech.pitch_scale = 0.9 + sk * 0.25
	scrape.volume_db = lerp(scrape.volume_db, linear_to_db(max(scrape_level * 0.6, 0.0005)), dt * 15.0)
	scrape_level = move_toward(scrape_level, 0.0, dt * 4.0)


func play3d(stream: AudioStream, pos: Vector3, db: float = 0.0, pitch: float = 1.0) -> void:
	var p: AudioStreamPlayer3D = pool3d[_p3]
	_p3 = (_p3 + 1) % pool3d.size()
	p.stream = stream
	p.volume_db = db
	p.pitch_scale = pitch
	p.global_position = pos
	p.play()


func play2d(stream: AudioStream, db: float = 0.0, pitch: float = 1.0) -> void:
	var p: AudioStreamPlayer = pool2d[_p2]
	_p2 = (_p2 + 1) % pool2d.size()
	p.stream = stream
	p.volume_db = db
	p.pitch_scale = pitch
	p.play()


func impact(tier: String, pos: Vector3, near_player: bool) -> void:
	var names = {"light": "impactMetal_light", "medium": "impactMetal_medium", "heavy": "impactMetal_heavy", "glass": "impactGlass_heavy", "plate": "impactPlate_heavy", "soft": "impactSoft_heavy"}
	var s = Assets.sfx("%s_%03d" % [names[tier], randi() % 5])
	var db = {"light": -6.0, "medium": -2.0, "heavy": 2.0, "glass": -3.0, "plate": 0.0, "soft": -2.0}[tier]
	if near_player:
		play2d(s, db, randf_range(0.85, 1.1))
	else:
		play3d(s, pos, db + 4.0, randf_range(0.85, 1.1))
	played[tier] = played.get(tier, 0) + 1


func one_shot(name: String, db: float = 0.0, pitch: float = 1.0) -> void:
	play2d(streams[name], db, pitch)
	played[name] = played.get(name, 0) + 1


func make_siren() -> AudioStreamPlayer3D:
	var p = AudioStreamPlayer3D.new()
	p.stream = siren_stream
	p.unit_size = 18.0
	p.max_distance = 320.0
	p.volume_db = -4.0
	p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	p.attenuation_filter_cutoff_hz = 6000.0
	return p

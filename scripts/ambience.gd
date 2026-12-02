class_name Ambience
extends AudioStreamPlayer
## Quiet procedural bed under the music: tyre/road roar (low-passed brown noise) and a soft engine
## drone whose pitch follows speed. Kept well below the music so it reads as presence, not noise.

const RATE := 22050.0

var speed := 38.0
var _pb: AudioStreamGeneratorPlayback
var _brown := 0.0
var _lp := 0.0
var _lp2 := 0.0
var _ph := 0.0
var _ph2 := 0.0
var _wob := 0.0


func setup() -> void:
	var g = AudioStreamGenerator.new()
	g.mix_rate = RATE
	g.buffer_length = 0.25
	stream = g
	volume_db = -15.0
	play()
	_pb = get_stream_playback()


func _process(_dt: float) -> void:
	if _pb == null:
		return
	var n = _pb.get_frames_available()
	var k = clamp(speed / 60.0, 0.0, 1.2)
	var f_eng = 38.0 + speed * 1.15
	var cut = 0.02 + 0.05 * k
	var amp_noise = 0.16 + 0.22 * k
	for i in range(n):
		_brown = clamp(_brown * 0.995 + randf_range(-1.0, 1.0) * 0.08, -1.0, 1.0)
		_lp += (_brown - _lp) * cut
		_lp2 += (_lp - _lp2) * cut
		_ph = fmod(_ph + f_eng / RATE, 1.0)
		_ph2 = fmod(_ph2 + f_eng * 0.5 / RATE, 1.0)
		_wob += 0.37 / RATE
		var eng = sin(_ph * TAU) * 0.05 + sin(_ph2 * TAU) * 0.07 + sin(_ph * TAU * 2.0) * 0.015
		eng *= 0.8 + 0.2 * sin(_wob * TAU)
		var v = _lp2 * amp_noise * 3.0 + eng
		_pb.push_frame(Vector2(v, v * 0.97))

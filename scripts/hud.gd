class_name Hud
extends CanvasLayer
## Minimal overlay: a title card that fades out, a "now playing" tag, a dim digital clock and
## speedometer. H hides everything.

var title: Label
var subtitle: Label
var np: Label
var speedo: Label
var clock: Label
var hint: Label
var _title_t := 0.0
var _np_t := 0.0
var _clock_min := 0.0
var _hint_t := 0.0
var visible_ui := true


func _mk(sz: int, col: Color, spacing := 0) -> Label:
	var l = Label.new()
	var ls = LabelSettings.new()
	var f = SystemFont.new()
	f.font_names = PackedStringArray(["Avenir Next", "Futura", "Helvetica Neue", "Segoe UI", "Arial"])
	f.font_weight = 300
	ls.font = f
	ls.font_size = sz
	ls.font_color = col
	ls.shadow_color = Color(0.2, 0.45, 1.0, 0.45)
	ls.shadow_size = 10
	ls.shadow_offset = Vector2.ZERO
	l.label_settings = ls
	add_child(l)
	return l


func setup() -> void:
	layer = 5
	title = _mk(86, Color(0.9, 0.95, 1.0))
	title.text = "A F T E R    H O U R S"
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(-700, -110)
	title.size = Vector2(1400, 120)
	subtitle = _mk(30, Color(0.7, 0.82, 1.0))
	subtitle.text = "深 夜 高 速   ·   midnight expressway"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	subtitle.position = Vector2(-700, 10)
	subtitle.size = Vector2(1400, 50)
	np = _mk(22, Color(0.75, 0.85, 1.0))
	np.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	np.position = Vector2(56, -96)
	np.size = Vector2(900, 40)
	clock = _mk(26, Color(0.75, 0.85, 1.0, 0.85))
	clock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	clock.position = Vector2(-260, 44)
	clock.size = Vector2(210, 40)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speedo = _mk(26, Color(0.75, 0.85, 1.0, 0.85))
	speedo.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	speedo.position = Vector2(-300, -96)
	speedo.size = Vector2(250, 40)
	speedo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint = _mk(18, Color(0.65, 0.75, 1.0, 0.7))
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(56, -56)
	hint.size = Vector2(1400, 30)
	hint.text = "←→ steer    ↑↓ speed    C camera    N next track    H hide    any key to drive · let go to cruise"
	_title_t = 0.0
	_clock_min = 2.0 * 60.0 + 14.0


func now_playing(t: String) -> void:
	np.text = "♪  " + t
	_np_t = 0.0


func tick(dt: float, kmh: float) -> void:
	_title_t += dt
	_np_t += dt
	_hint_t += dt
	_clock_min += dt / 6.0
	var a = smoothstep(1.0, 2.5, _title_t) * (1.0 - smoothstep(7.0, 10.0, _title_t))
	title.modulate.a = a
	subtitle.modulate.a = a * 0.9
	np.modulate.a = smoothstep(0.0, 1.5, _np_t) * (1.0 - smoothstep(8.0, 11.0, _np_t)) * 0.9
	hint.modulate.a = (smoothstep(9.0, 10.5, _hint_t) * (1.0 - smoothstep(20.0, 23.0, _hint_t))) * 0.8
	var m = int(_clock_min) % (24 * 60)
	clock.text = "%d:%02d AM" % [12 if m / 60 == 0 else m / 60, m % 60]
	speedo.text = "%d km/h" % int(round(kmh))
	for l in [np, clock, speedo, hint, title, subtitle]:
		l.visible = visible_ui

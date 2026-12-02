class_name Hud
extends CanvasLayer
## HUD: speedometer, nitro + damage bars, heat stars, timer/score/combo, banner, popups, bust meter,
## radar with roads/forks/cops/roadblocks, full-screen post shader (speed lines, CA, vignette, damage).

var game = null
var font: SystemFont
var root: Control
var post: ColorRect
var post_mat: ShaderMaterial
var speed_lbl: Label
var unit_lbl: Label
var time_lbl: Label
var score_lbl: Label
var combo_lbl: Label
var banner: PanelContainer
var banner_lbl: Label
var banner_style: StyleBoxFlat
var bars: Control
var heat_w: Control
var radar: Control
var bust_w: Control
var popups_box: Control
var end_panel: PanelContainer
var end_title: Label
var end_stats: Label
var intro: Control
var intro_t = 0.0
var _dmg = 0.0
var _chroma = 0.0
var _nitro_flash = 0.0
var _banner_flash = 0.0
var _banner_flash_col = Color.WHITE
var popups: Array = []
var max_popups = 0
var _t = 0.0


func _ls(size: int, col: Color = Color.WHITE, outline: int = 10) -> LabelSettings:
	var s = LabelSettings.new()
	s.font = font
	s.font_size = size
	s.font_color = col
	s.outline_size = outline
	s.outline_color = Color(0, 0, 0, 0.75)
	s.shadow_size = 6
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_offset = Vector2(3, 4)
	return s


func _lbl(parent: Control, text: String, size: int, col: Color = Color.WHITE) -> Label:
	var l = Label.new()
	l.text = text
	l.label_settings = _ls(size, col)
	parent.add_child(l)
	return l


func build(p_game) -> void:
	game = p_game
	layer = 5
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Bahnschrift", "Impact", "Arial Black", "Arial"])
	font.font_weight = 700
	root = Control.new()
	root.name = "HudRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	post = ColorRect.new()
	post.name = "Post"
	post.set_anchors_preset(Control.PRESET_FULL_RECT)
	post.mouse_filter = Control.MOUSE_FILTER_IGNORE
	post_mat = ShaderMaterial.new()
	post_mat.shader = load("res://scripts/post.gdshader")
	post.material = post_mat
	root.add_child(post)

	# speed (bottom right)
	speed_lbl = _lbl(root, "0", 110)
	speed_lbl.name = "Speed"
	speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speed_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_lbl.offset_left = -420
	speed_lbl.offset_top = -235
	speed_lbl.offset_right = -150
	speed_lbl.offset_bottom = -95
	unit_lbl = _lbl(root, "KM/H", 30, Color(1, 1, 1, 0.8))
	unit_lbl.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	unit_lbl.offset_left = -145
	unit_lbl.offset_top = -150
	unit_lbl.offset_right = -40
	unit_lbl.offset_bottom = -110

	bars = Bars.new()
	bars.name = "Bars"
	bars.hud = self
	bars.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	bars.offset_left = -440
	bars.offset_top = -95
	bars.offset_right = -40
	bars.offset_bottom = -30
	root.add_child(bars)

	# timer / score (top left)
	time_lbl = _lbl(root, "0:00", 46)
	time_lbl.name = "Time"
	time_lbl.position = Vector2(40, 28)
	score_lbl = _lbl(root, "0", 34, Color(1, 0.9, 0.55))
	score_lbl.name = "Score"
	score_lbl.position = Vector2(40, 84)
	combo_lbl = _lbl(root, "", 28, Color(0.6, 0.95, 1.0))
	combo_lbl.position = Vector2(40, 126)

	heat_w = Heat.new()
	heat_w.name = "Heat"
	heat_w.hud = self
	heat_w.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	heat_w.offset_left = -380
	heat_w.offset_top = 26
	heat_w.offset_right = -36
	heat_w.offset_bottom = 110
	root.add_child(heat_w)

	# banner (top centre)
	banner = PanelContainer.new()
	banner.name = "Banner"
	banner_style = StyleBoxFlat.new()
	banner_style.bg_color = Color(0.6, 0.05, 0.05, 0.85)
	banner_style.set_corner_radius_all(6)
	banner_style.content_margin_left = 28
	banner_style.content_margin_right = 28
	banner_style.content_margin_top = 8
	banner_style.content_margin_bottom = 8
	banner.add_theme_stylebox_override("panel", banner_style)
	banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	banner.offset_top = 30
	banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	banner_lbl = _lbl(banner, "", 34)
	banner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(banner)
	banner.visible = false

	radar = Radar.new()
	radar.name = "Radar"
	radar.hud = self
	radar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	radar.offset_left = 36
	radar.offset_top = -296
	radar.offset_right = 296
	radar.offset_bottom = -36
	root.add_child(radar)

	bust_w = Bust.new()
	bust_w.name = "Bust"
	bust_w.hud = self
	bust_w.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bust_w.offset_left = -260
	bust_w.offset_right = 260
	bust_w.offset_top = -170
	bust_w.offset_bottom = -110
	root.add_child(bust_w)

	popups_box = Control.new()
	popups_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	popups_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(popups_box)

	# end screen
	end_panel = PanelContainer.new()
	end_panel.name = "End"
	var es = StyleBoxFlat.new()
	es.bg_color = Color(0, 0, 0, 0.72)
	es.set_corner_radius_all(10)
	es.content_margin_left = 60
	es.content_margin_right = 60
	es.content_margin_top = 30
	es.content_margin_bottom = 30
	end_panel.add_theme_stylebox_override("panel", es)
	end_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	end_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	end_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var vb = VBoxContainer.new()
	end_panel.add_child(vb)
	end_title = _lbl(vb, "BUSTED", 110)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end_stats = _lbl(vb, "", 32)
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hint = _lbl(vb, "PRESS  R  TO  RUN AGAIN", 28, Color(1, 1, 1, 0.75))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(end_panel)
	end_panel.visible = false

	# intro
	intro = VBoxContainer.new()
	intro.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	intro.grow_horizontal = Control.GROW_DIRECTION_BOTH
	intro.grow_vertical = Control.GROW_DIRECTION_BOTH
	intro.offset_top = -260
	var t1 = _lbl(intro, "EXIT STRATEGY", 120, Color(1, 0.85, 0.3))
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var t2 = _lbl(intro, "LOSE THE COPS  ·  TAKE THE EXITS  ·  REACH THE SAFEHOUSE", 32)
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var t3 = _lbl(intro, "W/S  drive     A/D  steer     SPACE  drift     SHIFT  nitro", 26, Color(1, 1, 1, 0.8))
	t3.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(intro)


func popup(title: String, sub: String, col: Color, big: bool = false) -> void:
	var box = VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var a = _lbl(box, title, 64 if big else 46, col)
	a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if sub != "":
		var b = _lbl(box, sub, 34 if big else 28, Color(1, 1, 1))
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	popups_box.add_child(box)
	box.size = Vector2(900, 140)
	popups.push_front({"node": box, "t": 0.0})
	while popups.size() > 4:
		var old = popups.pop_back()
		old.node.queue_free()
	max_popups = max(max_popups, popups.size())


func flash_damage(a: float) -> void:
	_dmg = max(_dmg, a)


func chroma(a: float) -> void:
	_chroma = max(_chroma, a)


func flash_nitro() -> void:
	_nitro_flash = 1.0


func banner_flash(col: Color) -> void:
	_banner_flash = 1.0
	_banner_flash_col = col


func _process(dt: float) -> void:
	if game == null or game.player == null:
		return
	var udt = dt / maxf(Engine.time_scale, 0.01)
	_t += udt
	var P: Car = game.player
	var kmh = int(round(abs(P.speed) * 3.6))
	speed_lbl.text = str(kmh)
	speed_lbl.label_settings.font_color = Color(0.55, 0.85, 1.0) if P.using_nitro else Color.WHITE
	var tt: float = game.t
	time_lbl.text = "%d:%02d" % [int(tt) / 60, int(tt) % 60]
	score_lbl.text = "%s" % _fmt(game.score)
	combo_lbl.text = ("x%d COMBO" % game.combo) if game.combo > 1 else ""
	# banner
	var msg: Array = game.banner_message()
	if msg.size() > 0:
		banner.visible = true
		banner_lbl.text = msg[0]
		var col: Color = msg[1]
		var blink = 0.75 + 0.25 * sin(_t * 9.0) if msg.size() > 2 and msg[2] else 1.0
		banner_style.bg_color = Color(col.r, col.g, col.b, 0.85 * blink)
	else:
		banner.visible = false
	if _banner_flash > 0.0:
		_banner_flash -= udt * 2.0
		banner.visible = true
		if msg.size() == 0:
			banner_lbl.text = ""
			banner_style.bg_color = Color(_banner_flash_col.r, _banner_flash_col.g, _banner_flash_col.b, 0.6 * _banner_flash)
	# popups float up and fade
	var i = 0
	var vp = root.get_viewport_rect().size
	for p in popups.duplicate():
		p.t += udt
		var n: Control = p.node
		var target_y = vp.y * 0.30 - i * 92.0 - p.t * 20.0
		n.position = Vector2(vp.x * 0.5 - n.size.x * 0.5, target_y)
		var sc: float = 1.0 + 0.35 * max(0.0, 1.0 - p.t * 6.0)
		n.pivot_offset = n.size * 0.5
		n.scale = Vector2(sc, sc)
		n.modulate.a = clamp(2.2 - p.t, 0.0, 1.0)
		if p.t > 2.2:
			n.queue_free()
			popups.erase(p)
		i += 1
	# intro
	intro_t += udt
	intro.modulate.a = clamp(5.5 - intro_t, 0.0, 1.0)
	intro.visible = intro.modulate.a > 0.0
	# post
	_dmg = move_toward(_dmg, 0.0, udt * 1.5)
	_chroma = move_toward(_chroma, 0.0, udt * 1.8)
	_nitro_flash = move_toward(_nitro_flash, 0.0, udt * 3.0)
	var spd_k: float = clamp((abs(P.speed) - 38.0) / 30.0, 0.0, 1.0)
	if P.using_nitro:
		spd_k = 1.0
	post_mat.set_shader_parameter("speed_k", spd_k)
	post_mat.set_shader_parameter("chroma", _chroma + (0.35 if P.using_nitro else 0.0))
	var low_hp: float = clamp(1.0 - P.health / 45.0, 0.0, 1.0) * (0.25 + 0.15 * sin(_t * 6.0))
	post_mat.set_shader_parameter("dmg", max(_dmg, low_hp))
	post_mat.set_shader_parameter("time_s", _t)
	bars.queue_redraw()
	heat_w.queue_redraw()
	radar.queue_redraw()
	bust_w.queue_redraw()


func _fmt(n: int) -> String:
	var s = str(n)
	var out = ""
	var c = 0
	for k in range(s.length() - 1, -1, -1):
		out = s[k] + out
		c += 1
		if c % 3 == 0 and k > 0:
			out = "," + out
	return out


func show_end(outcome: String, stats: String) -> void:
	end_panel.visible = true
	end_title.text = outcome
	var col = {"ESCAPED": Color(0.4, 1.0, 0.5), "BUSTED": Color(0.4, 0.6, 1.0), "WRECKED": Color(1.0, 0.45, 0.2)}.get(outcome, Color.WHITE)
	end_title.label_settings.font_color = col
	end_stats.text = stats


# ------------------------------------------------------------------ widgets

class Bars extends Control:
	var hud
	func _draw() -> void:
		if hud.game == null: return
		var P: Car = hud.game.player
		var w = size.x
		# nitro
		var nf: float = P.nitro
		draw_rect(Rect2(0, 0, w, 22), Color(0, 0, 0, 0.5))
		var col = Color(0.3, 0.75, 1.0).lerp(Color(1, 1, 1), hud._nitro_flash)
		for k in 10:
			var x0 = w * k / 10.0 + 2.0
			var seg_w = w / 10.0 - 4.0
			var fill: float = clamp(nf * 10.0 - k, 0.0, 1.0)
			if fill > 0.0:
				draw_rect(Rect2(x0, 3, seg_w * fill, 16), col)
		draw_string(hud.font, Vector2(4, 44), "NITRO", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.6, 0.85, 1.0))
		# damage
		var hf: float = clamp(P.health / P.max_health, 0.0, 1.0)
		draw_rect(Rect2(0, 50, w, 12), Color(0, 0, 0, 0.5))
		var hc = Color(0.35, 0.95, 0.4).lerp(Color(1, 0.2, 0.15), 1.0 - hf)
		draw_rect(Rect2(2, 52, (w - 4) * hf, 8), hc)

class Heat extends Control:
	var hud
	func _star(c: Vector2, r: float) -> PackedVector2Array:
		var pts = PackedVector2Array()
		for k in 10:
			var a = -PI * 0.5 + k * PI / 5.0
			var rr = r if k % 2 == 0 else r * 0.45
			pts.append(c + Vector2(cos(a), sin(a)) * rr)
		return pts
	func _draw() -> void:
		if hud.game == null: return
		var h: int = hud.game.heat
		for k in 5:
			var c = Vector2(size.x - 34.0 - (4 - k) * 66.0, 34.0)
			var on = k < h
			var col = Color(1, 0.85, 0.2) if on else Color(1, 1, 1, 0.18)
			if on and h >= 4:
				col = Color(1, 0.3, 0.2).lerp(Color(1, 0.85, 0.2), 0.5 + 0.5 * sin(hud._t * 8.0 + k))
			draw_colored_polygon(_star(c + Vector2(2, 3), 28.0), Color(0, 0, 0, 0.4))
			draw_colored_polygon(_star(c, 28.0), col)
		var n: int = hud.game.police.chasing().size()
		draw_string(hud.font, Vector2(size.x - 330, 92), "PURSUIT UNITS  %d" % n, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1, 1, 1, 0.85))

class Bust extends Control:
	var hud
	func _draw() -> void:
		if hud.game == null: return
		var b: float = hud.game.police.bust
		if b <= 0.01 or hud.game.state != "play":
			return
		var w = size.x
		draw_rect(Rect2(0, 22, w, 20), Color(0, 0, 0, 0.6))
		var col = Color(0.2, 0.4, 1.0) if fmod(hud._t * 6.0, 1.0) < 0.5 else Color(1.0, 0.15, 0.1)
		draw_rect(Rect2(3, 25, (w - 6) * b, 14), col)
		draw_string(hud.font, Vector2(0, 16), "BUSTED", HORIZONTAL_ALIGNMENT_CENTER, w, 26, Color(1, 1, 1))

class Radar extends Control:
	var hud
	const RANGE := 260.0
	func _draw() -> void:
		if hud.game == null: return
		var g = hud.game
		var P: Car = g.player
		var c = size * 0.5
		var R: float = min(size.x, size.y) * 0.5
		var sc = R / RANGE
		draw_circle(c, R, Color(0.02, 0.05, 0.08, 0.68))
		var pp = P.global_position
		var f = P.fwd()
		var r = P.right()
		var road: RoadNet = g.road
		for p in road.paths:
			if p.chunk_nodes.is_empty():
				continue
			var pts = PackedVector2Array()
			var n: int = p.pts.size()
			var i0 = 0
			if p == P.rp:
				i0 = maxi(0, P.ri - 80)
			var step = 2
			for i in range(i0, n, step):
				var rel: Vector3 = p.pts[i] - pp
				if rel.length() > RANGE * 1.05:
					if pts.size() > 1:
						break
					continue
				pts.append(c + Vector2(rel.dot(r), -rel.dot(f)) * sc)
			if pts.size() > 1:
				var col = Color(0.55, 0.6, 0.65, 0.9) if p.alive else Color(0.35, 0.37, 0.4, 0.7)
				draw_polyline(pts, col, RoadNet.HW * 2.0 * sc, true)
		for rb in g.police.roadblocks:
			var rel2: Vector3 = rb.pos - pp
			if rel2.length() < RANGE:
				var q = c + Vector2(rel2.dot(r), -rel2.dot(f)) * sc
				draw_line(q - Vector2(9, 9), q + Vector2(9, 9), Color(1, 0.15, 0.1), 4)
				draw_line(q - Vector2(9, -9), q + Vector2(9, -9), Color(1, 0.15, 0.1), 4)
		for t in g.traffic.cars:
			if not is_instance_valid(t):
				continue
			var rel3: Vector3 = t.global_position - pp
			if rel3.length() < RANGE:
				draw_circle(c + Vector2(rel3.dot(r), -rel3.dot(f)) * sc, 2.5, Color(0.9, 0.9, 0.9, 0.8))
		var blink = fmod(hud._t * 4.0, 1.0) < 0.5
		for cop in g.police.cops:
			if not is_instance_valid(cop) or cop.wrecked:
				continue
			var rel4: Vector3 = cop.global_position - pp
			var q4 = c + Vector2(rel4.dot(r), -rel4.dot(f)) * sc
			if (q4 - c).length() > R - 6:
				q4 = c + (q4 - c).normalized() * (R - 6)
			var cc = Color(1, 0.15, 0.1) if blink else Color(0.2, 0.4, 1.0)
			if cop.ai.state == "lost":
				cc = Color(0.5, 0.5, 0.5)
			draw_circle(q4, 5.5, cc)
		var tri = PackedVector2Array([c + Vector2(0, -10), c + Vector2(7, 8), c + Vector2(-7, 8)])
		draw_colored_polygon(tri, Color(1, 0.85, 0.2))
		draw_arc(c, R, 0, TAU, 64, Color(1, 1, 1, 0.35), 2.0)

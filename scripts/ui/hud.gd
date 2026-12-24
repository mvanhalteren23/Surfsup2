class_name Hud
extends CanvasLayer
## Everything on screen that isn't the ocean.

signal next_wave
signal paddle_out
signal thumb(id: String, on: bool)
signal setting_changed
signal menu_opened
signal picked
signal daily_go
signal share

const INK := Color(0.02, 0.09, 0.13, 0.66)
const TEAL := Color(0.05, 0.42, 0.46, 0.92)
const ORANGE := Color(0.90, 0.42, 0.12, 0.95)
const SETTINGS := [
	["Help", "assist", 0.0, 1.0],
	["Turn tightness", "radius_back", 3.2, 1.0],
	["Grip", "grip_g", 1.6, 4.4],
	["Pump power", "drive", 0.0, 6.0],
	["Pop power", "pop_power", 0.0, 6.0],
	["Glide", "drag_area", 0.0085, 0.0035],
]
const CHOICES := [
	["Surfer", "who", [["Kai", "kai"], ["Dot", "dot"], ["Chomp", "chomp"]]],
	["Break", "break", [["Reef", "REEF"], ["Mellow", "MELLOW"]]],
	["Swell", "size", [["Small", 0.7], ["Solid", 1.0], ["Big", 1.3]]],
	["Tide", "tide", [["Low", 0.12], ["Mid", 0.5], ["High", 0.88]]],
	["Wind", "wind", [["Offshore", -0.6], ["Glassy", 0.0], ["Onshore", 0.65]]],
	["Time", "hour", [["Dawn", 6.2], ["Morning", 8.5], ["Midday", 12.0], ["Evening", 17.0], ["Sunset", 18.8]]],
]

var picks := {"who": "kai", "break": "REEF", "size": 1.0, "tide": 0.5, "wind": -0.6, "hour": 8.5}

var _speed: Label
var _info: Label
var _hint: Label
var _call: Label
var _call_t := 0.0
var _fps: Label
var _btn := {}
var _ring: Control
var _ring_v := 0.0
var _summary: PanelContainer
var _sum_label: RichTextLabel
var _tune: PanelContainer
var _menu: PanelContainer
var _top: HBoxContainer
var _chips := {}
var _sliders := {}
var _cond: Label
var _daily: PanelContainer
var _daily_btn: Button
var _daily_text: RichTextLabel
var _daily_map: Control
var _daily_wave := {}
var _score: Label
var _again: Button
var _share_btn: Button


func _ready() -> void:
	_speed = _label(44, Vector2(28, 12))
	_info = _label(24, Vector2(30, 22))
	_fps = _label(16, Vector2(30, 98))
	_hint = _center_label(30, 24)
	_call = _center_label(54, 92)
	_call.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))

	_thumb_button("paddle", "PADDLE", -400, TEAL)
	_thumb_button("stand", "STAND\nUP", -205, ORANGE)
	_thumb_button("go", "GO", -205, ORANGE)
	_thumb_button("dive", "DIVE", -205, TEAL)
	_ring = Control.new()
	_ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	add_child(_ring)

	_top = HBoxContainer.new()
	_top.add_theme_constant_override("separation", 10)
	add_child(_top)
	_top.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_top.offset_left = -290
	_top.offset_right = -24
	_top.offset_top = 18
	_top.offset_bottom = 72
	_button("SURF", Vector2(128, 54), INK, _top).pressed.connect(func(): show_menu(true); menu_opened.emit())
	_button("TUNE", Vector2(128, 54), INK, _top).pressed.connect(func(): _tune.visible = not _tune.visible)

	_build_summary()
	_build_tune()
	_build_menu()
	_build_daily()
	_score = _label(38, Vector2(30, 122))
	_score.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
	_score.visible = false


## Zones for TouchInput, so these work while the other thumb is down.
func thumb_zones() -> Array:
	var out := []
	for id in _btn:
		out.append([_btn[id], func(on): thumb.emit(id, on)])
	return out


func is_paused() -> bool:
	return _tune.visible or in_menu()


func in_menu() -> bool:
	return _menu.visible or _daily.visible


func show_menu(on: bool) -> void:
	_menu.visible = on
	_daily.visible = false
	_tune.visible = false
	_summary.visible = false
	_top.visible = not on


func thumbs(shown: Array) -> void:
	for id in _btn:
		_btn[id].visible = id in shown
	_ring.queue_redraw()


func pulse(id: String, on: bool) -> void:
	_btn[id].modulate = Color(1, 1, 1) if not on else Color(1, 1, 1).lerp(Color(1.7, 1.5, 1.1), 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.018))


func dim(id: String, on: bool) -> void:
	_btn[id].modulate = Color(1, 1, 1, 0.45) if on else Color.WHITE


func ring(v: float) -> void:
	_ring_v = v
	_ring.queue_redraw()


func _draw_ring() -> void:
	var b: Button = _btn["paddle"]
	if not b.visible:
		return
	var c := b.global_position + b.size * 0.5
	_ring.draw_arc(c, 98.0, 0, TAU, 64, Color(0, 0.05, 0.08, 0.45), 14.0, true)
	var col := Color(0.35, 0.95, 0.9) if _ring_v > 0.7 else Color(1.0, 0.8, 0.35)
	_ring.draw_arc(c, 98.0, -PI / 2, -PI / 2 + TAU * _ring_v, 64, col, 14.0, true)


func hint(t: String) -> void:
	_hint.text = t


func info(t: String) -> void:
	_info.text = t


func callout(t: String, secs := 1.5) -> void:
	_call.text = t
	_call_t = secs


func sync(sim: BoardSim, dt: float) -> void:
	var riding := sim.mode in [BoardSim.Mode.RIDE, BoardSim.Mode.AIR]
	_speed.visible = riding
	_info.visible = not riding and not in_menu()
	_speed.text = "%d km/h" % roundi(sim.ground_speed() * 3.6)
	_fps.visible = not in_menu()
	_fps.text = "%d fps" % Engine.get_frames_per_second()
	_call_t -= dt
	if sim.in_tube:
		_call.text = "TUBE  %.1f" % sim._tube_run
		_call_t = 0.3
	_call.modulate.a = clampf(_call_t * 3.0, 0.0, 1.0)


func show_summary(sim: BoardSim, title: String, wave_name: String, best: Dictionary) -> void:
	var t := "[font_size=38][b]%s[/b][/font_size]\n[font_size=22][color=#9fd8d8]%s[/color][/font_size]\n" % [title, wave_name]
	t += "[font_size=26]Ride  %.0f s, %.0f m\nTop speed  %.0f km/h\nTurns  %d      Airs  %d\nLongest tube  %.1f s[/font_size]\n" % [sim.ride_time, maxf(sim.distance, 0.0), sim.top_speed * 3.6, sim.turns, sim.airs, sim.tube_best]
	t += "[font_size=22][color=#9fd8d8]Best: %.0f m ride, %.1f s tube[/color][/font_size]" % [best.get("distance", 0.0), best.get("tube", 0.0)]
	_sum_label.text = t
	_again.text = "BACK TO THE LINEUP"
	_share_btn.visible = false
	_place_summary(200)
	_summary.visible = true


func _place_summary(half: int) -> void:
	_summary.offset_top = -half
	_summary.offset_bottom = half


## After a daily ride. fresh = goals ticked for the first time today, by index.
func show_daily_summary(title: String, w: Dictionary, score: RideScore, rec: Dictionary, fresh: Array, new_best: bool, run: int) -> void:
	var t := "[font_size=30][b]%s[/b][/font_size]\n[font_size=46][color=#ffdb73][b]%d[/b][/color][/font_size][font_size=22]  points%s[/font_size]\n" % [title, score.total(), "   NEW BEST" if new_best else "   best %d" % rec["best"]]
	var bits := []
	for k in [["Ride", "ride"], ["Turns", "turns"], ["Tubes", "tubes"], ["Airs and peaks", "airs"], ["Made it", "bonus"]]:
		if score.parts[k[1]] >= 1.0:
			bits.append("%s %d" % [k[0], roundi(score.parts[k[1]])])
	t += "[font_size=20][color=#9fd8d8]%s[/color][/font_size]\n" % "  ".join(bits)
	t += _goal_lines(w, int(rec["goals"]), fresh, 23)
	t += "[font_size=20][color=#9fd8d8]%d day streak[/color][/font_size]" % run
	_sum_label.text = t
	_again.text = "SAME WAVE AGAIN"
	_share_btn.text = "COPY RESULT TO SHARE"
	_share_btn.visible = true
	_place_summary(255)
	_summary.visible = true


func _goal_lines(w: Dictionary, mask: int, fresh: Array, size: int) -> String:
	var t := ""
	for i in 3:
		var got := (mask >> i) & 1 == 1
		t += "[font_size=%d][color=%s]%s  %s%s[/color][/font_size]\n" % [size, "#ffdb73" if got else "#dfe9ea", "★" if got else "☆", Daily.goal_text(w["goals"][i]), "  done!" if i in fresh else ""]
	return t


func set_daily(w: Dictionary, rec: Dictionary, run: int) -> void:
	_daily_wave = w
	var mask := int(rec.get("goals", 0))
	var n := Daily.stars(mask)
	_daily_btn.text = ("STORM  " if w.get("weather") == "storm" else "DAILY WAVE  ") + "★".repeat(n) + "☆".repeat(3 - n)
	var d := Time.get_date_dict_from_unix_time(int(w["day"]) * 86400)
	var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	var tide: String = "Low tide" if w["tide"] < 0.4 else ("Mid tide" if w["tide"] < 0.6 else "High tide")
	var wind: String = "strong offshore" if w["wind"] < -0.55 else ("light offshore" if w["wind"] < -0.12 else ("glassy" if w["wind"] < 0.15 else "onshore"))
	if w.get("weather") == "storm":
		wind = "gale " + ("offshore" if w["wind"] < 0.0 else "onshore")
	var hr := int(w["hour"])
	var t := "[font_size=22][color=#9fd8d8]Daily wave #%d   %s %d[/color][/font_size]\n" % [w["number"], months[d.month - 1], d.day]
	t += "[font_size=44][b]%s[/b][/font_size]\n[font_size=24]%s.[/font_size]\n" % [w["name"], w["blurb"]]
	t += "[font_size=22][color=#9fd8d8]%d ft faces, %d m long. %s, %s, %d %s[/color][/font_size]" % [roundi(float(w["height"]) * 3.28), w["length"], tide, wind, hr if hr <= 12 else hr - 12, "am" if hr < 12 else "pm"]
	var wx: Array = Daily.WEATHER[w.get("weather", "clear")]
	if wx[1] != "":
		t += "\n[font_size=24][color=#ffb35c][b]%s.[/b] %s[/color][/font_size]" % [wx[1], wx[2]]
	_daily_text.text = t
	var g := _goal_lines(w, mask, [], 27)
	g += "[font_size=22][color=#9fd8d8]%s   %d day streak[/color][/font_size]" % ["Best today: %d points" % rec["best"] if rec.has("best") else "Not surfed yet today", run]
	_daily.get_meta("goals").text = g
	_daily_map.queue_redraw()


func show_daily() -> void:
	_menu.visible = false
	_daily.visible = true


func score(v: int, on: bool) -> void:
	_score.visible = on
	_score.text = "%d" % v


func _build_daily() -> void:
	_daily = _panel()
	_daily.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_daily.offset_left = 36
	_daily.offset_right = 856
	_daily.offset_top = -335
	_daily.offset_bottom = 335
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_daily.add_child(v)
	_daily_text = _rich(v)
	_daily_map = Control.new()
	_daily_map.custom_minimum_size = Vector2(0, 112)
	_daily_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_daily_map.draw.connect(_draw_map)
	v.add_child(_daily_map)
	_daily.set_meta("goals", _rich(v))
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(gap)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	v.add_child(h)
	_button("BACK", Vector2(170, 74), Color(1, 1, 1, 0.12), h).pressed.connect(func(): show_menu(true))
	var go := _button("PADDLE OUT", Vector2(0, 74), ORANGE, h)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.add_theme_font_size_override("font_size", 32)
	go.pressed.connect(func():
		show_menu(false)
		daily_go.emit())
	_daily.visible = false


func _rich(parent: Node) -> RichTextLabel:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


## The wave from the beach, drawn the way you'll ride it: right to left. Tall = big, bright = hollow.
func _draw_map() -> void:
	if _daily_wave.is_empty():
		return
	var sz := _daily_map.size
	var secs: Array = _daily_wave["sections"]
	var length: float = _daily_wave["length"]
	var base := sz.y - 26.0
	var n := 90
	var prev := Vector2.ZERO
	for i in n + 1:
		var z := length * i / n
		var hol := 0.0
		var hgt := 1.0
		for k in secs.size():
			if z <= float(secs[k][0]) or k == secs.size() - 1:
				hol = secs[k][3]
				hgt = secs[k][2]
				break
		var fade := smoothstep(0.0, 0.05, float(i) / n) * (1.0 - 0.75 * smoothstep(0.86, 1.0, float(i) / n))
		var pt := Vector2(sz.x * (1.0 - float(i) / n), base - (base - 6.0) * (hgt - 0.55) / 0.55 * fade)
		if i > 0:
			var c := Color(0.06, 0.33, 0.42).lerp(Color(0.45, 0.95, 0.88), smoothstep(0.3, 0.95, hol))
			_daily_map.draw_colored_polygon(PackedVector2Array([Vector2(prev.x, base), prev, pt, Vector2(pt.x, base)]), c)
			_daily_map.draw_line(prev, pt, Color(1, 1, 1, 0.85), 3.0, true)
		prev = pt
	var f := _daily_map.get_theme_default_font()
	_daily_map.draw_string(f, Vector2(sz.x - 200, sz.y - 4), "Take off", HORIZONTAL_ALIGNMENT_RIGHT, 200, 18, Color(0.62, 0.85, 0.85))
	_daily_map.draw_string(f, Vector2(0, sz.y - 4), "Bright = hollow", HORIZONTAL_ALIGNMENT_LEFT, 240, 18, Color(0.62, 0.85, 0.85))


func hide_summary() -> void:
	_summary.visible = false


func load_settings(sim: BoardSim) -> void:
	for s in SETTINGS:
		_sliders[s[1]].set_value_no_signal(inverse_lerp(s[2], s[3], sim.get(s[1])) * 100.0)


func apply_settings(sim: BoardSim) -> void:
	for s in SETTINGS:
		sim.set(s[1], lerpf(s[2], s[3], _sliders[s[1]].value / 100.0))


func refresh_menu() -> void:
	for key in _chips:
		for c in _chips[key]:
			var on: bool = str(picks[key]) == str(c[1])
			var sb: StyleBoxFlat = c[0].get_theme_stylebox("normal")
			sb.bg_color = ORANGE if on else Color(1, 1, 1, 0.12)
			c[0].add_theme_stylebox_override("hover", sb)
	_cond.text = "Faces to about %d ft" % Lineup.feet(picks["break"], float(picks["size"]) * 1.15)


func _build_menu() -> void:
	_menu = _panel()
	# Left side; your surfer stands on the right.
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	_menu.offset_left = 36
	_menu.offset_right = 856
	_menu.offset_top = -335
	_menu.offset_bottom = 335
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 11)
	_menu.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var title := Label.new()
	title.text = "DAWN PATROL 2"
	title.add_theme_font_size_override("font_size", 40)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	_daily_btn = _button("DAILY WAVE", Vector2(330, 56), TEAL, top)
	_daily_btn.pressed.connect(show_daily)
	for ch in CHOICES:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		v.add_child(h)
		var l := Label.new()
		l.text = ch[0]
		l.custom_minimum_size = Vector2(110, 0)
		l.add_theme_font_size_override("font_size", 25)
		h.add_child(l)
		_chips[ch[1]] = []
		for o in ch[2]:
			var b := _button(o[0], Vector2(0, 56), Color(1, 1, 1, 0.12), h)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(func():
				picks[ch[1]] = o[1]
				refresh_menu()
				picked.emit())
			_chips[ch[1]].append([b, o[1]])
	_cond = Label.new()
	_cond.add_theme_font_size_override("font_size", 24)
	_cond.add_theme_color_override("font_color", Color(0.62, 0.85, 0.85))
	v.add_child(_cond)
	var go := _button("PADDLE OUT", Vector2(0, 74), ORANGE, v)
	go.add_theme_font_size_override("font_size", 32)
	go.pressed.connect(func():
		show_menu(false)
		paddle_out.emit())
	refresh_menu()


func _build_summary() -> void:
	_summary = _panel()
	_summary.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_summary.offset_left = -250
	_summary.offset_right = 250
	_summary.offset_top = -200
	_summary.offset_bottom = 200
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	_summary.add_child(v)
	_sum_label = RichTextLabel.new()
	_sum_label.bbcode_enabled = true
	_sum_label.fit_content = true
	_sum_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_sum_label)
	_again = _button("BACK TO THE LINEUP", Vector2(0, 78), ORANGE, v)
	_again.pressed.connect(func(): next_wave.emit())
	_share_btn = _button("COPY RESULT TO SHARE", Vector2(0, 58), TEAL, v)
	_share_btn.pressed.connect(func():
		share.emit()
		_share_btn.text = "COPIED. PASTE IT ANYWHERE")
	_summary.visible = false


func _build_tune() -> void:
	_tune = _panel()
	_tune.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	_tune.offset_left = -470
	_tune.offset_right = -24
	_tune.offset_top = -270
	_tune.offset_bottom = 290
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_tune.add_child(v)
	for s in SETTINGS:
		var l := Label.new()
		l.text = s[0]
		l.add_theme_font_size_override("font_size", 22)
		v.add_child(l)
		var sl := HSlider.new()
		sl.custom_minimum_size = Vector2(0, 36)
		sl.max_value = 100
		sl.value_changed.connect(func(_x): setting_changed.emit())
		v.add_child(sl)
		_sliders[s[1]] = sl
	_tune.visible = false


func _thumb_button(id: String, t: String, x: float, c: Color) -> void:
	var b := _button(t, Vector2(176, 176), c)
	b.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_left = x
	b.offset_right = x + 176
	b.offset_top = -210
	b.offset_bottom = -34
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_font_size_override("font_size", 28)
	b.visible = false
	_btn[id] = b


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.09, 0.13, 0.88)
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(26)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	return p


func _center_label(size: int, top: float) -> Label:
	var l := _label(size, Vector2.ZERO)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	l.offset_left = -480
	l.offset_right = 480
	l.offset_top = top
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _label(size: int, pos: Vector2) -> Label:
	var l := Label.new()
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color(0.01, 0.07, 0.11, 0.85))
	l.add_theme_constant_override("outline_size", 10)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	return l


func _button(t: String, min_size: Vector2, c: Color, parent: Node = null) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 24)
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = c if st != "pressed" else c.lightened(0.25)
		sb.set_corner_radius_all(int(min_size.y * 0.5) if min_size.x == min_size.y else 14)
		b.add_theme_stylebox_override(st, sb)
	(parent if parent != null else self).add_child(b)
	return b

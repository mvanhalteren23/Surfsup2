class_name TouchInput
extends Control
## Two thumbs. Left: a floating stick that points where you want to go on screen.
## Right: your weight. Slide up = drive for speed. Pull down = load up (tighter turns), let go = pop.
## While paddling, holding anywhere on the right paddles.
## Keyboard: WASD = stick, up/down arrows = weight, space = paddle / stand up.

signal right_tap

const STICK_R := 78.0
const LEAN_R := 92.0

var stick := Vector2.ZERO # x: right = up the face, y: up = down the line
var weight := 0.0
var right_held := false
var paddle_mode := false
## Shown around the right thumb.
var charge := 0.0
var flash := 0.0
var enabled := true
## Big thumb buttons: [Control, Callable(pressed: bool)]. Read here rather than as GUI buttons, because
## GUI buttons only hear the first finger and the left thumb is usually already on the stick.
var zones: Array = []
var _zone_touch := {}

var _lid := -1
var _lo := Vector2.ZERO
var _lp := Vector2.ZERO
var _rid := -1
var _ro := Vector2.ZERO
var _rp := Vector2.ZERO
var _rt := 0.0


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func release() -> void:
	for k in _zone_touch:
		_zone_touch[k].call(false)
	_zone_touch.clear()
	_lid = -1
	_rid = -1
	stick = Vector2.ZERO
	weight = 0.0
	right_held = false


func _unhandled_input(e: InputEvent) -> void:
	if not enabled:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			for z in zones:
				var c: Control = z[0]
				if c.is_visible_in_tree() and c.get_global_rect().grow(14).has_point(e.position):
					_zone_touch[e.index] = z[1]
					z[1].call(true)
					return
			if e.position.x < size.x * 0.46 and _lid == -1:
				_lid = e.index
				_lo = e.position
				_lp = e.position
			elif e.position.x >= size.x * 0.46 and _rid == -1:
				_rid = e.index
				_ro = e.position
				_rp = e.position
				_rt = 0.0
				right_held = true
		elif _zone_touch.has(e.index):
			_zone_touch[e.index].call(false)
			_zone_touch.erase(e.index)
		elif e.index == _lid:
			_lid = -1
			stick = Vector2.ZERO
		elif e.index == _rid:
			_rid = -1
			right_held = false
			weight = 0.0
			if _rt < 0.25 and _rp.distance_to(_ro) < 24.0:
				right_tap.emit()
	elif e is InputEventScreenDrag:
		if e.index == _lid:
			_lp = e.position
			var d := _lp - _lo
			# The base follows a long drag, so reversing is always instant.
			if d.length() > STICK_R:
				_lo = _lp - d.normalized() * STICK_R
				d = _lp - _lo
			var m := d.length() / STICK_R
			stick = Vector2.ZERO if m < 0.08 else Vector2(d.x, -d.y).normalized() * pow((m - 0.08) / 0.92, 0.8)
		elif e.index == _rid:
			_rp = e.position
			var dy := _ro.y - _rp.y
			if absf(dy) > LEAN_R:
				_ro.y = _rp.y + signf(dy) * LEAN_R
				dy = _ro.y - _rp.y
			var v := dy / LEAN_R
			weight = 0.0 if absf(v) < 0.1 or paddle_mode else signf(v) * (absf(v) - 0.1) / 0.9


func _process(dt: float) -> void:
	_rt += dt
	flash = maxf(0.0, flash - dt * 2.6)
	if _lid == -1:
		var k := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)))
		stick = stick.lerp(k.limit_length(1.0), minf(1.0, 14.0 * dt))
	if _rid == -1:
		var kw := float(Input.is_key_pressed(KEY_UP)) - float(Input.is_key_pressed(KEY_DOWN))
		weight = lerpf(weight, kw, minf(1.0, 12.0 * dt))
		right_held = Input.is_key_pressed(KEY_SPACE)
	queue_redraw()


func _draw() -> void:
	if not enabled:
		return
	var idle := _lid == -1
	var base := Vector2(170, size.y - 170) if idle else _lo
	var a := 0.16 if idle else 0.34
	draw_circle(base, STICK_R, Color(0.02, 0.08, 0.12, a * 0.7))
	draw_arc(base, STICK_R, 0, TAU, 48, Color(1, 1, 1, a), 3.0, true)
	draw_circle(base + Vector2(stick.x, -stick.y) * STICK_R * 0.8, 27.0, Color(1, 1, 1, a + 0.2))
	if paddle_mode:
		return
	var rb := Vector2(size.x - 130, size.y - 210) if _rid == -1 else _ro
	var ra := 0.16 if _rid == -1 else 0.36
	var hot := Color(1.0, 0.55, 0.18)
	var cool := Color(0.35, 0.95, 0.90)
	draw_line(rb + Vector2(0, -LEAN_R), rb, Color(cool, ra + 0.45 * maxf(weight, 0.0)), 8.0, true)
	draw_line(rb, rb + Vector2(0, LEAN_R), Color(hot, ra + 0.45 * maxf(-weight, 0.0)), 8.0, true)
	var font := ThemeDB.fallback_font
	draw_string(font, rb + Vector2(-60, -LEAN_R - 16), "DRIVE", HORIZONTAL_ALIGNMENT_CENTER, 120, 20, Color(1, 1, 1, ra + 0.35))
	draw_string(font, rb + Vector2(-60, LEAN_R + 34), "LOAD", HORIZONTAL_ALIGNMENT_CENTER, 120, 20, Color(1, 1, 1, ra + 0.35))
	var kp := rb + Vector2(0, -weight * LEAN_R)
	draw_circle(kp, 27.0, Color(1, 1, 1, ra + 0.2).lerp(Color(cool if weight > 0.0 else hot, 0.85), absf(weight)))
	if charge > 0.02:
		draw_arc(kp, 40.0, -PI / 2, -PI / 2 + TAU * charge, 40, Color(hot, 0.95), 9.0, true)
	if flash > 0.0:
		draw_arc(rb, 40.0 + 90.0 * (1.0 - flash), 0, TAU, 48, Color(hot, flash), 7.0, true)

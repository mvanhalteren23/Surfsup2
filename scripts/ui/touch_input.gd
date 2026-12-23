class_name TouchInput
extends Control
## One joystick, wherever your thumb lands. The big thumb buttons are read here too.
## Keyboard: WASD or arrows.

signal tapped

const STICK_R := 84.0

## x: right, y: up. Length 0..1.
var stick := Vector2.ZERO
var enabled := true
var show_stick := true
## Big thumb buttons: [Control, Callable(pressed: bool)]. Read here rather than as GUI buttons, because
## GUI buttons only hear the first finger and the other thumb is usually already on the stick.
var zones: Array = []
var charge := 0.0
var flash := 0.0

var _zone_touch := {}
var _id := -1
var _o := Vector2.ZERO
var _p := Vector2.ZERO
var _start := Vector2.ZERO
var _t := 0.0


func _ready() -> void:
	# Not set_anchors_preset(): that keeps the size at zero, and then nothing here works.
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func release() -> void:
	for k in _zone_touch:
		_zone_touch[k].call(false)
	_zone_touch.clear()
	_id = -1
	stick = Vector2.ZERO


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
			if _id == -1:
				_id = e.index
				_o = e.position
				_p = e.position
				_start = e.position
				_t = 0.0
		elif _zone_touch.has(e.index):
			_zone_touch[e.index].call(false)
			_zone_touch.erase(e.index)
		elif e.index == _id:
			_id = -1
			stick = Vector2.ZERO
			if _t < 0.25 and _p.distance_to(_start) < 24.0:
				tapped.emit()
	elif e is InputEventScreenDrag and e.index == _id:
		_p = e.position
		var d := _p - _o
		# The base follows a long drag, so reversing is always instant.
		if d.length() > STICK_R:
			_o = _p - d.normalized() * STICK_R
			d = _p - _o
		var m := d.length() / STICK_R
		stick = Vector2.ZERO if m < 0.10 else Vector2(d.x, -d.y).normalized() * pow((m - 0.10) / 0.90, 0.7)


func _process(dt: float) -> void:
	_t += dt
	flash = maxf(0.0, flash - dt * 2.6)
	if _id == -1:
		var k := Input.get_vector("ui_left", "ui_right", "ui_down", "ui_up")
		k += Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
			float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)))
		stick = stick.lerp(k.limit_length(1.0), minf(1.0, 14.0 * dt))
	queue_redraw()


func _draw() -> void:
	if not enabled or not show_stick:
		return
	var idle := _id == -1
	var base := Vector2(190, size.y - 180) if idle else _o
	var a := 0.24 if idle else 0.42
	draw_circle(base, STICK_R, Color(0.02, 0.08, 0.12, a * 0.8))
	draw_arc(base, STICK_R, 0, TAU, 56, Color(1, 1, 1, a), 4.0, true)
	for i in 4:
		var d := Vector2.UP.rotated(i * PI / 2)
		var s := d.orthogonal() * 9.0
		draw_colored_polygon([base + d * (STICK_R - 8), base + d * (STICK_R - 22) + s, base + d * (STICK_R - 22) - s], Color(1, 1, 1, a + 0.15))
	var kp := base + Vector2(stick.x, -stick.y) * STICK_R * 0.8
	var hot := Color(1.0, 0.55, 0.18)
	draw_circle(kp, 31.0, Color(1, 1, 1, a + 0.3).lerp(Color(hot, 0.95), charge))
	if flash > 0.0:
		draw_arc(kp, 34.0 + 80.0 * (1.0 - flash), 0, TAU, 48, Color(hot, flash), 7.0, true)

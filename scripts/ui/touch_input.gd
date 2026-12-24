class_name TouchInput
extends Control
## Two joysticks, wherever your thumbs land: left half of the screen steers, right half moves your weight.
## Off the wave there is only steering, and the big thumb buttons are read here too.
## Keyboard: WASD steers, arrows move your weight.

signal tapped

const STICK_R := 84.0
const HOT := Color(1.0, 0.55, 0.18)
const COOL := Color(0.25, 0.88, 0.84)

## x: right, y: up. Length 0..1.
var stick := Vector2.ZERO
var weigh := Vector2.ZERO
var enabled := true
var show_stick := true
## Riding: the right stick is live.
var dual := false
## Big thumb buttons: [Control, Callable(pressed: bool)]. Read here rather than as GUI buttons, because
## GUI buttons only hear the first finger and the other thumb is usually already on the stick.
var zones: Array = []
var charge := 0.0
var flash := 0.0
var balance := 1.0
## Where the weight stick wants to be (y), and how much that matters right now. Shown as a ghost ring.
var ideal := 0.0
var ideal_a := 0.0

## The balance bar: marker -1..1, 0..1 how visible, 0..1 how hard it has got.
var tip := 0.0
var tip_a := 0.0
var tip_hard := 0.0

var _zone_touch := {}
var _zone_from := {}
## Per stick: finger, base, finger position, start, seconds held.
var _s := [{"id": -1, "o": Vector2.ZERO, "p": Vector2.ZERO, "a": Vector2.ZERO, "t": 0.0}, {"id": -1, "o": Vector2.ZERO, "p": Vector2.ZERO, "a": Vector2.ZERO, "t": 0.0}]


func _ready() -> void:
	# Not set_anchors_preset(): that keeps the size at zero, and then nothing here works.
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func release() -> void:
	for k in _zone_touch:
		_zone_touch[k].call(false)
	_zone_touch.clear()
	_zone_from.clear()
	for s in _s:
		s.id = -1
	stick = Vector2.ZERO
	weigh = Vector2.ZERO


func holding(i: int) -> bool:
	return _s[i].id != -1


func _grab(i: int, id: int, p: Vector2) -> void:
	_s[i] = {"id": id, "o": p, "p": p, "a": p, "t": 0.0}


func _drop(i: int) -> void:
	_s[i].id = -1
	if i == 0:
		stick = Vector2.ZERO
	else:
		weigh = Vector2.ZERO


func _unhandled_input(e: InputEvent) -> void:
	if not enabled:
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			for z in zones:
				var c: Control = z[0]
				if c.is_visible_in_tree() and c.get_global_rect().grow(14).has_point(e.position):
					_zone_touch[e.index] = z[1]
					_zone_from[e.index] = e.position
					z[1].call(true)
					return
			var i := 1 if dual and e.position.x > size.x * 0.5 else 0
			if _s[i].id == -1:
				_grab(i, e.index, e.position)
		elif _zone_touch.has(e.index):
			_end_zone(e.index)
			weigh = Vector2.ZERO
		else:
			for i in 2:
				if e.index == _s[i].id:
					var tap: bool = _s[i].t < 0.25 and _s[i].p.distance_to(_s[i].a) < 24.0
					_drop(i)
					if tap and i == 0:
						tapped.emit()
	elif e is InputEventScreenDrag:
		if _zone_touch.has(e.index):
			if dual and _s[1].id == -1:
				# The thumb that pressed STAND UP is already where the weight stick lives. Carry straight on.
				_end_zone(e.index)
				_grab(1, e.index, e.position)
			elif not dual:
				# Sliding on PADDLE shifts your chest along the board.
				weigh = Vector2(clampf((e.position.x - _zone_from[e.index].x) / 70.0, -1.0, 1.0), 0.0)
			return
		for i in 2:
			if e.index == _s[i].id:
				_move(i, e.position)


func _end_zone(id: int) -> void:
	_zone_touch[id].call(false)
	_zone_touch.erase(id)
	_zone_from.erase(id)


func _move(i: int, p: Vector2) -> void:
	var s: Dictionary = _s[i]
	s.p = p
	var d: Vector2 = p - s.o
	# The base follows a long drag, so reversing is always instant.
	if d.length() > STICK_R:
		s.o = p - d.normalized() * STICK_R
		d = p - s.o
	var m := d.length() / STICK_R
	var v := Vector2.ZERO if m < 0.10 else Vector2(d.x, -d.y).normalized() * pow((m - 0.10) / 0.90, 0.7)
	if i == 0:
		stick = v
	else:
		weigh = v


func _process(dt: float) -> void:
	for s in _s:
		s.t += dt
	flash = maxf(0.0, flash - dt * 2.6)
	if not dual and _s[1].id != -1:
		_drop(1)
	if _s[0].id == -1:
		stick = stick.lerp(_keys(KEY_A, KEY_D, KEY_S, KEY_W), minf(1.0, 14.0 * dt))
	if _s[1].id == -1 and _zone_touch.is_empty():
		weigh = weigh.lerp(_keys(KEY_LEFT, KEY_RIGHT, KEY_DOWN, KEY_UP), minf(1.0, 14.0 * dt))
	queue_redraw()


static func _keys(l: Key, r: Key, d: Key, u: Key) -> Vector2:
	return Vector2(float(Input.is_key_pressed(r)) - float(Input.is_key_pressed(l)), float(Input.is_key_pressed(u)) - float(Input.is_key_pressed(d))).limit_length(1.0)


func _draw() -> void:
	if not enabled or not show_stick:
		return
	_pad(0, Vector2(190, size.y - 180), "STEER")
	if dual:
		_pad(1, Vector2(size.x - 190, size.y - 180), "WEIGHT")
	if tip_a > 0.02:
		_bar()


## Keep the marker in the middle with the right thumb.
func _bar() -> void:
	var w := minf(500.0, size.x - 640.0)
	var c := Vector2(size.x * 0.5, size.y - 96.0)
	var edge := absf(tip)
	if edge > 0.6:
		c += Vector2(sin(Time.get_ticks_msec() * 0.07), cos(Time.get_ticks_msec() * 0.09)) * 5.0 * (edge - 0.6) / 0.4
	var h := 26.0
	var box := Rect2(c - Vector2(w * 0.5, h * 0.5), Vector2(w, h))
	draw_rect(box.grow(7), Color(0.02, 0.08, 0.12, 0.62 * tip_a))
	var n := 40
	for k in n:
		var t := (k + 0.5) / n * 2.0 - 1.0
		var col := COOL.lerp(Color(1.0, 0.80, 0.25), smoothstep(0.22, 0.55, absf(t))).lerp(Color(1.0, 0.24, 0.18), smoothstep(0.58, 0.88, absf(t)))
		draw_rect(Rect2(box.position + Vector2(w * k / n, 0), Vector2(w / n + 0.6, h)), Color(col, (0.62 + 0.3 * tip_hard) * tip_a))
	draw_rect(Rect2(c - Vector2(1.5, h * 0.5 + 5), Vector2(3, h + 10)), Color(1, 1, 1, 0.75 * tip_a))
	var m := c + Vector2(tip * w * 0.5, 0)
	draw_circle(m, 24.0, Color(0.02, 0.08, 0.12, 0.8 * tip_a))
	draw_circle(m, 19.0, Color(Color.WHITE.lerp(Color(1.0, 0.35, 0.25), smoothstep(0.5, 0.85, edge)), tip_a))
	draw_string(get_theme_default_font(), c + Vector2(-100, -30), "BALANCE", HORIZONTAL_ALIGNMENT_CENTER, 200, 20, Color(1, 1, 1, 0.8 * tip_a))


func _pad(i: int, rest: Vector2, title: String) -> void:
	var idle: bool = _s[i].id == -1
	var base: Vector2 = rest if idle else _s[i].o
	var a := 0.24 if idle else 0.42
	draw_circle(base, STICK_R, Color(0.02, 0.08, 0.12, a * 0.8))
	draw_arc(base, STICK_R, 0, TAU, 56, Color(1, 1, 1, a), 4.0, true)
	var v := stick
	var hot := Color(HOT, 0.95)
	var heat := 0.0
	if i == 0:
		for k in 4:
			var d := Vector2.UP.rotated(k * PI / 2)
			var s := d.orthogonal() * 9.0
			draw_colored_polygon([base + d * (STICK_R - 8), base + d * (STICK_R - 22) + s, base + d * (STICK_R - 22) - s], Color(1, 1, 1, a + 0.15))
	else:
		v = weigh
		heat = charge
		# Your board from above, nose to the left like on the wave.
		var pts := PackedVector2Array()
		for k in 25:
			var t := k / 24.0
			pts.append(base + Vector2(lerpf(-66, 60, t), -21.0 * pow(sin(PI * lerpf(0.0, 0.86, pow(t, 0.8))), 0.72)))
		for k in 25:
			var t := 1.0 - k / 24.0
			pts.append(base + Vector2(lerpf(-66, 60, t), 21.0 * pow(sin(PI * lerpf(0.0, 0.86, pow(t, 0.8))), 0.72)))
		draw_polyline(pts, Color(1, 1, 1, a + 0.12), 3.0, true)
		# Balance runs round the rim.
		var bc := Color(1.0, 0.28, 0.2).lerp(COOL, smoothstep(0.25, 0.75, balance))
		draw_arc(base, STICK_R + 11.0, -PI / 2, -PI / 2 + TAU * balance, 56, Color(bc, 0.85), 7.0, true)
		if tip_a > 0.05:
			# Which way to push right now.
			for d in [-1.0, 1.0]:
				var on := clampf(-tip * d * 2.2, 0.0, 1.0) * tip_a
				var x := base + Vector2(d * (STICK_R - 4), 0)
				draw_colored_polygon([x + Vector2(d * 16, 0), x + Vector2(-d * 4, -15), x + Vector2(-d * 4, 15)], Color(HOT.lerp(Color.WHITE, 0.2), 0.25 + 0.75 * on))
		elif ideal_a > 0.05:
			draw_arc(base + Vector2(v.x * STICK_R * 0.8, -ideal * STICK_R * 0.8), 36.0, 0, TAU, 40, Color(COOL, 0.75 * ideal_a), 4.0, true)
	if idle:
		var f := get_theme_default_font()
		draw_string(f, base + Vector2(-90, STICK_R + 42), title, HORIZONTAL_ALIGNMENT_CENTER, 180, 20, Color(1, 1, 1, 0.55))
	var kp := base + Vector2(v.x, -v.y) * STICK_R * 0.8
	draw_circle(kp, 31.0, Color(1, 1, 1, a + 0.3).lerp(hot, heat))
	if i == 1 and flash > 0.0:
		draw_arc(kp, 34.0 + 80.0 * (1.0 - flash), 0, TAU, 48, Color(HOT, flash), 7.0, true)

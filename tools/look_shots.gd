extends "res://tools/shots.gd"
## Light and air in every kind of weather, and what a frame costs. -- <dir> [bench]
func wx(kind: String) -> void:
	g.air.set_hour(g._hour, g.wave_view, kind)
	g.wave_view.set_rain(g.air.rain, 1.0 if kind == "storm" else 0.0)
	g.shore.set_tint(g.air.fog_color); g.spray.set_tint(g.air.foam_color); g.rider.set_tint(g.air.foam_color)
func scene(k: int) -> String:
	match k:
		0: session(6.0); ap(func(s): s.stick = Vector2.ZERO); run(200); return "dawn_lineup"
		1: session(6.0); ap(func(s): s.stick = Vector2(0, 0.4); s.weight = 0.6); ride(40, -1.0, 9, 0.5); run(60); return "dawn_ride"
		2: session(8.5); wx("fog"); ap(func(s): s.stick = Vector2(0, 0.4); s.weight = 0.6); ride(40, -1.0, 9, 0.5); run(60); return "fog_ride"
		3: session(12.0); wx("storm"); ap(func(s): s.stick = Vector2(0, 0.4); s.weight = 0.6); ride(40, -1.0, 9, 0.5); run(60); return "storm_ride"
		4: session(12.0); ap(func(s): s.stick = Vector2.ZERO; s.weight = -0.7 if s.tau < 0.5 else 0.3); ride(135, -0.8, 9, 0.4); run(190); return "noon_tube"
		5: session(12.0, "MELLOW"); ap(func(s): s.stick = Vector2.ZERO); run(200); return "noon_lineup"
	return ""
var _t0 := 0
var _name := ""
var _f := 0
func _process(_d: float) -> bool:
	n += 1
	if n < 25: return false
	if n == 25: g.set_process(false)
	if _f == 0:
		if i > 5: quit(); return false
		_name = scene(i); i += 1
	_f += 1
	if _f == 3: _t0 = Time.get_ticks_usec()
	if _f == 9:
		print("%s %.0f ms a frame" % [_name, (Time.get_ticks_usec() - _t0) / 6000.0])
		snap(_name); _f = 0
	return false

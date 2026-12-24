extends SceneTree
## Films the rider up close through each move and lays the frames out as strips.
##   xvfb-run ... godot --rendering-method mobile --script tools/anim_strip.gd -- <dir> [move]
const D := 1.0 / 60.0
var g: Node
var out := "build/anim"
var only := ""
var n := 0
var cam := Camera3D.new()
var queue := []   # [move, frame index]
var strip: Image
var shot := 0
var cur := ""
var c := 0
var pending := false
const FR := 8
## move: [setup, control, warm-up ticks, ticks between frames]
var moves := {}
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0: out = a[0]
	if a.size() > 1: only = a[1]
	DirAccess.make_dir_recursive_absolute(out)
	g = load("res://main.tscn").instantiate(); root.add_child(g)
	root.add_child(cam); cam.fov = 34
	if a.size() > 2: g.hud.picks["who"] = a[2]
	moves = {
		"1_sit": [func(): sit(), func(s): s.stick = Vector2.ZERO, 30, 24],
		"2_paddle": [func(): sit(); g.sim.go(), func(s): if s._stroke_t > 0.42: s.stroke(true), 70, 7],
		"3_popup": [func(): catch_it(), func(s): s.stick = Vector2(0, 0.3), 0, 5],
		"4_carve": [func(): ride(40, -1.3, 11, 0.6), func(s): s.stick = Vector2(-0.95, 0.3) if c < 40 else Vector2(0.95, 0.3); s.weight = -0.9, 8, 9],
		"5_top_turn": [func(): ride(40, -1.2, 11, 0.2), func(s): s.stick = Vector2(0.95, 0.3) if s.height_frac() < 0.7 and c < 70 else Vector2(-0.95, 0.2); c = c if s.height_frac() < 0.7 else 99, 10, 8],
		"6_drive_pop": [func(): ride(40, -1.0, 9, 0.5), func(s): s.stick = Vector2(0, 0.6); s.weight = 1.0 if c < 40 else (-1.0 if c < 75 else 0.0), 10, 11],
		"7_air": [func(): ride(40, -1.2, 11, 0.5), func(s): s.stick = Vector2.ZERO if s.mode == BoardSim.Mode.AIR or c > 95 else (Vector2(-0.9, 0.5) if c < 42 else Vector2(0.95, 0.35)), 72, 10],
		"8_tube": [func(): ride(135, -0.8, 9, 0.4), func(s): s.stick = Vector2.ZERO; s.weight = -0.7 if s.tau < 0.5 else 0.3, 120, 12],
		"0_face": [func(): sit(), func(s): s.stick = Vector2.ZERO, 30, 24],
		"9_wipeout": [func(): ride(40, -1.0, 9, 0.6), func(s): if c == 12: s.wipe("TEST"), 8, 9],
	}
func sit() -> void:
	g.hud.show_menu(false); g.lineup.start("REEF", 1.0, 0.4, -0.6, 8.5, 5); g._sit_at_peak(); g.playing = true
func catch_it() -> void:
	sit()
	while g.lineup.eta(g.lineup.crest_x() + g.sim.pos.x) > 4.8: step()
	g.sim.go()
	while not g.sim.is_wave_carrying() and g.sim.mode == BoardSim.Mode.PRONE:
		if g.sim._stroke_t > 0.42: g.sim.stroke(true)
		step()
	g.sim.try_popup()
func ride(z: float, tau: float, v: float, h: float) -> void:
	sit(); var w: Wave = g.lineup.wave
	g.lineup.advance(w._reef(w.t_break, z) + tau * sqrt(w.height_at(z) / 9.81) - w.time); g.sim.start_riding(z, h, v)
func step() -> void:
	c += 1; g._prev = g._snap(); g.tick(); g.render(g.lineup.wave.time, g.sim.pos, g.sim.fwd, g.sim.normal, D)
func _process(_d: float) -> bool:
	n += 1
	if n < 25: return false
	if n == 25:
		if OS.get_cmdline_user_args().size() > 2: g.rider.set_character(OS.get_cmdline_user_args()[2])
		g.set_process(false); g.hud.visible = false; g.touch.visible = false; g._marker.visible = false
		for m in moves:
			if only == "" or only in m: for i in FR: queue.append([m, i])
	if n % 3 != 0: return false
	if pending:
		var im := root.get_texture().get_image()
		im = im.get_region(Rect2i(im.get_width() / 2 - 210, im.get_height() / 2 - 210, 420, 420)); im.convert(Image.FORMAT_RGB8); im.resize(300, 300)
		strip.blit_rect(im, Rect2i(0, 0, 300, 300), Vector2i(shot * 300, 0))
		pending = false
		if shot == FR - 1: strip.save_png("%s/%s.png" % [out, cur]); print(cur, " ", BoardSim.Mode.keys()[g.sim.mode])
	if queue.is_empty(): quit(); return false
	var q: Array = queue.pop_front()
	var mv: Array = moves[q[0]]
	if q[1] == 0:
		cur = q[0]; strip = Image.create(300 * FR, 300, false, Image.FORMAT_RGB8); g.autopilot = Callable(); c = 0
		g.autopilot = func(_s): pass
		mv[0].call(); c = 0; g.autopilot = mv[1]
		for i in mv[2]: step()
	else:
		for i in mv[3]: step()
	shot = q[1]
	var t: Vector3 = g.sim.pos + g.sim.normal * 0.6
	var from := Vector3(5.6, 1.5, -3.6)
	if g.sim.mode == BoardSim.Mode.WAIT: from = Vector3(5.0, 1.8, -4.0)
	if cur == "0_face":
		t = g.sim.pos + Vector3(0, 0.95, 0); from = Vector3(-1.9, 0.25, -0.9) if shot < 4 else Vector3(-1.2, 0.3, 1.8)
	cam.position = t + from; cam.position.y = maxf(cam.position.y, 1.2); cam.look_at(t); cam.make_current()
	pending = true
	return false

extends SceneTree
## Review screenshots: ... godot --rendering-method mobile --script tools/shots.gd -- <dir>
const D := 1.0 / 60.0
var g: Node
var out := "build/shots"
var n := 0
var i := 0
var c := 0
var steps: Array
func _initialize() -> void:
	if OS.get_cmdline_user_args().size() > 0: out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	g = load("res://main.tscn").instantiate()
	root.add_child(g)
func snap(s: String) -> void:
	root.get_texture().get_image().save_png("%s/%s.png" % [out, s])
	print("%s: %s h%.2f tau%.1f x%.1f z%.0f tube=%s" % [s, BoardSim.Mode.keys()[g.sim.mode], g.sim.height_frac(), g.sim.tau, g.sim.pos.x, g.sim.pos.z, g.sim.in_tube])
func run(k: int) -> void:
	for j in k:
		g._prev = g._snap()
		g.tick()
		g.render(g.lineup.wave.time, g.sim.pos, g.sim.fwd, g.sim.normal, D)
	g._guide(D)
func ap(f: Callable) -> void:
	g.autopilot = f
func session(hour: float, brk := "REEF", wind := -0.6, size := 1.0) -> void:
	g.hud.show_menu(false)
	g.hud.picks = {"break": brk, "size": size, "tide": 0.4, "wind": wind, "hour": hour}
	g.start_session(g.hud.picks)
	g.lineup.start(brk, size, 0.4, wind, hour, 5); g._sit_at_peak()
func ride(z: float, tau: float, v: float, h: float) -> void:
	var w: Wave = g.lineup.wave
	g.lineup.advance(w._reef(w.t_break, z) + tau * sqrt(w.height_at(z) / 9.81) - w.time)
	g.sim.start_riding(z, h, v); g.cam.reset(); c = 0
func _process(_d: float) -> bool:
	n += 1
	if n < 25: return false
	if n == 25:
		g.set_process(false)
		steps = [
			func(): snap("01_menu"),
			func(): session(8.5); ap(func(s): s.stick = Vector2.ZERO); run(260),
			func(): snap("02_lineup"),
			func():
				g.autopilot = func(s):
					if g.lineup.eta(g.lineup.crest_x() + s.pos.x) < 4.5: s.go()
					if s.mode == BoardSim.Mode.PRONE: s.stroke(true) if s._stroke_t > 0.4 else null
				while g.sim.mode == BoardSim.Mode.WAIT: run(5)
				run(150),
			func(): snap("03_paddle"),
			func():
				while not g.sim.is_wave_carrying() and g.sim.mode == BoardSim.Mode.PRONE: run(3)
				run(4),
			func(): snap("04_stand_up"),
			func(): session(8.5); ap(func(s): s.stick = Vector2(0, 0.4); s.weight = 0.6); ride(40, -1.0, 9, 0.5); run(60),
			func(): snap("05_drive"),
			func(): ap(func(s): c += 1; s.stick = Vector2(-0.9, 0.5) if c < 46 else Vector2(0.95, 0.3); s.weight = -0.9); ride(40, -1.2, 11, 0.5); run(66),
			func(): snap("06_bottom_turn"),
			func(): run(26),
			func(): snap("07_climb"),
			func(): ap(func(s): c += 1; s.stick = Vector2(0.95, 0.3) if c < 30 else Vector2(-0.95, 0.1); s.weight = -0.8); run(1); c = 0; run(42),
			func(): snap("08_top_turn"),
			func(): session(17.0); ap(func(s): s.stick = Vector2.ZERO; s.weight = -0.7 if s.tau < 0.5 else 0.3); ride(135, -0.8, 9, 0.4); run(190),
			func(): snap("09_tube"),
			func(): session(8.5); ap(func(s): s.stick = Vector2(0, 0.7)); ride(60, 0.4, 5, 0.3); run(45),
			func(): snap("12_wipeout_or_foam"),
			func(): session(18.8); ap(func(s): s.stick = Vector2(sin(g.lineup.time * 2.2) * 0.8, 0.6); s.weight = 0.0); ride(60, -1.0, 9, 0.5); run(100),
			func(): snap("10_sunset"),
			func(): session(12.0, "MELLOW", 0.65); ap(func(s): s.stick = Vector2(-0.2, 0.8)); ride(50, -0.8, 7, 0.5); run(80),
			func(): snap("11_onshore_mellow"),
			func(): quit()]
	if n % 4 == 0 and i < steps.size():
		steps[i].call(); i += 1
	return false

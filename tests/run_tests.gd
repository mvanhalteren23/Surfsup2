extends SceneTree
## godot --headless --script tests/run_tests.gd   (exit code 1 on failure)
const DT := 1.0 / 60.0
var fails := 0
func ok(c: bool, n: String) -> void:
	print(("[PASS] " if c else "[FAIL] ") + n)
	if not c: fails += 1
func mk(id: String, z: float, tau: float, h: float, v: float) -> BoardSim:
	var w := Wave.new(); w.load_break(id)
	w.time = w._reef(w.t_break, z) + tau * sqrt(w.height_at(z) / 9.81)
	var b := BoardSim.new(w); b.start_riding(z, h, v); return b
func run(b: BoardSim, secs: float, ctl := Callable()) -> void:
	for i in int(secs / DT):
		b.wave.time += DT
		if ctl.is_valid(): ctl.call(b, i * DT)
		b.step(DT)
		if b.mode >= BoardSim.Mode.WIPEOUT: return
func catch_wave(id: String, size: float, tap: float) -> String:
	var l := Lineup.new(); l.start(id, size, 0.5, -0.3, 8, 5)
	var sp := l.takeoff_spot()
	var b := BoardSim.new(l.wave); b.sit(sp.y, sp.x - l.crest_x())
	var gone := false; var nx := 0.0
	for i in 60 * 30:
		l.advance(DT)
		if not gone and l.eta(l.crest_x() + b.pos.x) < 5.0: gone = b.go()
		if tap > 0.0 and i * DT > nx: b.stroke(true); nx = i * DT + tap
		if b.is_wave_carrying(): b.try_popup()
		b.step(DT)
		if gone and b.mode == BoardSim.Mode.WAIT: return "missed"
		if b.mode == BoardSim.Mode.RIDE and b.ride_time > 4.0: return "riding"
		if b.mode >= BoardSim.Mode.WIPEOUT: return b.wipe_reason + str(b.events)
	return "nothing"
func swing(weight: float) -> float:
	var b := mk("REEF", 20, -1.5, 0.5, 10.0)
	var lo := 999.0; var hi := -999.0
	for i in 60 * 5:
		b.wave.time += DT; b.weight = weight
		b.stick = Vector2(1.0 if fmod(i * DT, 1.8) >= 0.9 else -1.0, 0.25); b.step(DT)
		if b.mode >= BoardSim.Mode.WIPEOUT: break
		var line: Vector3 = (Vector3(0, 0, 1) - b.normal * b.normal.z).normalized()
		var a := rad_to_deg(b.fwd.signed_angle_to(line, b.normal))
		if b.mode == BoardSim.Mode.RIDE and i > 40: lo = minf(lo, a); hi = maxf(hi, a)
	return hi - lo
func _initialize() -> void:
	for id in Wave.BREAKS:
		for size in [0.7, 1.0, 1.3]:
			ok(catch_wave(id, size, 0.42) == "riding", "%s x%.1f: tapping a rhythm and standing up gets you riding" % [id, size])
		ok(catch_wave(id, 1.0, 0.0) == "missed", "%s: not paddling lets it roll under you" % id)
		var t := mk(id, 20, -1.0, 0.5, 7.0)
		run(t, 12.0)
		ok(t.mode == BoardSim.Mode.RIDE and t.ground_speed() > 7.0, "%s: hands-off trim holds for 12 s (%.1f m/s)" % [id, t.ground_speed()])
	# Carving: full stick has to swing the board hard, and pulling back must turn tighter, not weaker.
	var n0 := swing(0.0)
	var nb := swing(-1.0)
	ok(n0 > 105.0, "full-stick carving swings the nose %.0f degrees" % n0)
	ok(nb > n0 - 5.0, "loading the board does not weaken the turn (%.0f degrees)" % nb)
	var fwd3 := mk("REEF", 20, -1.0, 0.5, 9.0); run(fwd3, 8.0, func(s, _t): s.weight = 1.0)
	ok(fwd3.mode == BoardSim.Mode.RIDE, "full weight forward for 8 s does not nose dive")
	var pop := mk("REEF", 20, -1.2, 0.5, 9.0); run(pop, 0.6, func(s, _t): s.weight = -1.0; s.stick = Vector2(-1, 0.3))
	var v0 := pop.vel.length(); run(pop, 0.05, func(s, _t): s.weight = 0.0)
	ok(pop.vel.length() > v0 + 1.0, "letting go of a loaded turn pops you forward (+%.1f m/s)" % (pop.vel.length() - v0))
	# Sets keep coming, deterministically.
	var la := Lineup.new(); la.start("REEF", 1.0, 0.5, 0.0, 8, 77)
	var lz := Lineup.new(); lz.start("REEF", 1.0, 0.5, 0.0, 8, 77)
	var good := true
	for k in 40:
		la.next_wave(); lz.next_wave()
		good = good and la.waves[0].hash() == lz.waves[0].hash() and la.waves[1]["t"] > la.waves[0]["t"] + 10.0
	ok(good, "40 waves of sets: evenly spaced and the same every time for one seed")
	# Pumping has to beat coasting, or speed isn't earned.
	var coast := mk("REEF", 20, -1.2, 0.5, 7.0)
	var pump := mk("REEF", 20, -1.2, 0.5, 7.0)
	var sum := [0.0, 0.0]
	run(coast, 8.0, func(s, _t): sum[0] += s.ground_speed())
	var st := {"d": -1.0}
	run(pump, 8.0, func(s, _t):
		sum[1] += s.ground_speed()
		if s.height_frac() > 0.62: st.d = -1.0
		elif s.height_frac() < 0.28: st.d = 1.0
		s.weight = -1.0 if s.height_frac() < 0.42 and st.d < 0.0 else 0.0
		s.stick = Vector2(0.55 * st.d, 0.85))
	ok(sum[1] > sum[0] * 1.04, "pumping is faster than coasting (average %.1f vs %.1f m/s)" % [sum[1] / 480.0, sum[0] / 480.0])
	var fw := mk("REEF", 20, -1.2, 0.5, 7.0); run(fw, 3.0, func(s, _t): s.weight = 0.8)
	var bk := mk("REEF", 20, -1.2, 0.5, 7.0); run(bk, 3.0, func(s, _t): s.weight = -0.8)
	ok(fw.vel.z > bk.vel.z + 1.5, "weight forward is faster than weight back (%.1f vs %.1f)" % [fw.vel.z, bk.vel.z])
	var tube := mk("REEF", 145, -0.8, 0.4, 9.0)
	run(tube, 6.0, func(s, _t): s.weight = -0.7 if s.tau < 0.45 else 0.35)
	ok(tube.tube_best > 1.0, "stalling on the hollow section gets you tubed (%.1f s)" % tube.tube_best)
	var air := mk("REEF", 20, -1.2, 0.45, 8.0)
	var seen := {"a": false}
	run(air, 5.0, func(s, t):
		if s.mode == BoardSim.Mode.AIR and t > 1.0: seen.a = true
		s.weight = -1.0 if seen.a and s.mode == BoardSim.Mode.AIR else 0.0
		s.stick = Vector2.ZERO if seen.a else (Vector2(-0.9, 0.5) if t < 0.7 else Vector2(0.95, 0.35)))
	ok(air.clean_airs >= 1, "loading for the landing counts as clean")
	ok(air.airs >= 1 and air.mode == BoardSim.Mode.RIDE, "bottom turn, off the lip, land it and keep riding")
	# Same inputs, same ride. Ghosts, dailies and leaderboards depend on this.
	var res := []
	for k in 2:
		var d := mk("REEF", 20, -1.2, 0.5, 7.0)
		run(d, 9.0, func(s, t): s.stick = Vector2(sin(t * 2.3), 0.6); s.weight = cos(t) * 0.6)
		res.append(d.pos)
	ok(res[0] == res[1], "deterministic")
	var src := FileAccess.get_file_as_string("res://shaders/wave.gdshader")
	ok("NQ = %d;" % Wave.NQ in src and "NT = %d;" % Wave.NT in src and "NJ = %d;" % Wave.NJ in src and "REEF_N = %d;" % Wave.REEF_N in src, "shader and physics agree on table sizes")


func _process(_d: float) -> bool:
	# Two thumbs at once.
	var ti := TouchInput.new(); ti.size = Vector2(1280, 720); root.add_child(ti); ti.size = Vector2(1280, 720)
	var hit := {"n": 0}
	var btn := Control.new(); btn.position = Vector2(1000, 500); btn.size = Vector2(150, 150); root.add_child(btn)
	ti.zones = [[btn, func(on): hit.n += 1 if on else 10]]
	var ev := InputEventScreenTouch.new(); ev.index = 0; ev.pressed = true; ev.position = Vector2(200, 500); ti._unhandled_input(ev)
	var dr := InputEventScreenDrag.new(); dr.index = 0; dr.position = Vector2(270, 500); ti._unhandled_input(dr)
	var e2 := InputEventScreenTouch.new(); e2.index = 1; e2.pressed = true; e2.position = Vector2(1070, 570); ti._unhandled_input(e2)
	ok(hit.n == 1 and ti.stick.x > 0.8, "second thumb can press a button while the first steers")
	print("%d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
	return true

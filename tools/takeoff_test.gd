extends SceneTree
## Catching waves from different spots and with different paddling.
const DT := 1.0 / 60.0
func attempt(id: String, sz: float, dx: float, dz: float, go_eta: float, tap: float, verbose := false) -> String:
	var l := Lineup.new(); l.start(id, sz, 0.45, -0.3, 7, 5)
	var sp := l.takeoff_spot()
	var b := BoardSim.new(l.wave); b.sit(sp.y + dz, sp.x + dx - l.crest_x())
	var up := ""; var next := 0.0
	for i in 60 * 40:
		l.advance(DT)
		if b.mode == BoardSim.Mode.WAIT and l.eta(l.crest_x() + b.pos.x) < go_eta and up == "": b.go()
		if b.mode == BoardSim.Mode.PRONE and i * DT > next and tap > 0.0: b.stroke(true); next = i * DT + tap
		if b.is_wave_carrying():
			up = "up h%.2f x%.1f tau%.1f steep%.2f" % [b.height_frac(), b.pos.x, b.tau, b.steepness()]
			b.try_popup()
		b.step(DT)
		if verbose and b.mode == BoardSim.Mode.PRONE and i % 15 == 0: print("   x%.1f h%.2f tau%.1f vx%.1f pow%.2f steep%.2f" % [b.pos.x, b.height_frac(), b.tau, b.vel.x, b.paddle_power, b.steepness()])
		if b.mode == BoardSim.Mode.WAIT and b.mode_time < 0.02 and i > 60: return "missed"
		if b.mode == BoardSim.Mode.WIPEOUT: return up + " WIPED " + b.wipe_reason + " after %.1fs" % b.ride_time
		if b.mode == BoardSim.Mode.RIDE and b.ride_time > 5.0: return up + " riding %.0f km/h" % (b.ground_speed() * 3.6)
		if b.mode == BoardSim.Mode.DONE: return up + " done"
	return "?"
func _initialize() -> void:
	attempt("REEF", 1.0, 0, 0, 5.0, 0.4, true)
	for id in ["REEF", "MELLOW"]:
		for sz in [0.75, 1.0, 1.3]:
			print(id, " x", sz, " tap: ", attempt(id, sz, 0, 0, 5.0, 0.4))
		print(id, " no paddling: ", attempt(id, 1.0, 0, 0, 5.0, 0.0))
		print(id, " late go: ", attempt(id, 1.0, 0, 0, 2.6, 0.35))
		for d in [Vector2(-14, 0), Vector2(14, 0), Vector2(0, -12), Vector2(0, 25), Vector2(0, 60)]:
			print(id, " off by ", d, ": ", attempt(id, 1.0, d.x, d.y, 5.0, 0.4))
	quit()

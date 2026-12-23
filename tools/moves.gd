extends SceneTree
## Scripted moves, to see whether real surfing falls out of the forces.
const DT := 1.0 / 60.0
var w: Wave
func ride(label: String, z0: float, lead_tau: float, v0: float, secs: float, ctl: Callable, every := 30) -> BoardSim:
	w = Wave.new(); w.load_break("REEF")
	w.time = w._reef(w.t_break, z0) + lead_tau * sqrt(w.height_at(z0) / 9.81)
	var b := BoardSim.new(w)
	b.start_riding(z0, 0.45, v0)
	print("=== ", label)
	var mem := {}
	for i in int(secs / DT):
		w.time += DT
		ctl.call(b, i * DT, mem)
		b.step(DT)
		if i % every == 0 or b.mode >= BoardSim.Mode.WIPEOUT:
			print("t%.1f %-5s x%.2f h%.2f lead%.1f tau%.1f | gnd %.1f v(%.1f,%.1f,%.1f) rel %.1f load %.1f side %.1f yaw %.1f gap %.2f %s%s" % [i * DT, BoardSim.Mode.keys()[b.mode], b.pos.x, b.height_frac(), b.pos.z - w.break_z(), b.tau, b.ground_speed(), b.vel.x, b.vel.y, b.vel.z, b.speed_water, b.load_g, b.side_g, b.yaw_rate, b.gap, "SLIDE " if b.sliding else "", "TUBE" if b.in_tube else ""])
		if b.mode >= BoardSim.Mode.WIPEOUT: break
	print("   -> ", b.wipe_reason, " top %.1f tube %.1f airs %d turns %d %s" % [b.top_speed, b.tube_time, b.airs, b.turns, b.events])
	return b
func _initialize() -> void:
	ride("pump up/down", 20, -1.6, 6, 8, func(b, t, m):
		if b.height_frac() > 0.72: m.d = -1
		elif b.height_frac() < 0.30: m.d = 1
		b.stick = Vector2(0.65 * m.get("d", -1), 0.75))
	ride("cutback", 20, -2.2, 8, 6, func(b, t, m):
		b.stick = Vector2(0, -1) if t < 1.6 else Vector2(0, 1), 15)
	ride("bottom turn -> straight up", 20, -1.2, 8, 5, func(b, t, m):
		if b.mode == BoardSim.Mode.AIR: m.a = true
		if m.get("a", false): b.stick = Vector2.ZERO
		elif t < 0.7: b.stick = Vector2(-0.9, 0.5)
		else: b.stick = Vector2(0.95, 0.35), 6)
	ride("stall -> tube", 135, -0.8, 9, 7, func(b, t, m):
		b.weight = -0.7 if b.tau < 0.45 else 0.6, 15)
	quit()

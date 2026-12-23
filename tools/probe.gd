extends SceneTree
## Physics probe: prints what the forces do without any rendering.
const DT := 1.0 / 60.0
func _initialize() -> void:
	var w := Wave.new()
	w.load_break("REEF")
	print("H %.2f c %.2f" % [w.height, w.speed])
	for tau in [-6.0, -3.0, -1.0, 0.0, 1.0, 1.4, 3.0]:
		var s := ""
		for q in range(14, 66, 4):
			var p := w._fetch(w._tab[1], Wave.NQ, tau, q)
			s += "(%.2f,%.2f) " % [p.x, p.y]
		print("tau %.1f " % tau, s)
	for v0 in [6.0, 9.0]:
		w.time = w._reef(w.t_break, 20.0) - 0.7
		var b := BoardSim.new(w)
		b.start_riding(20.0 + 0.0, 0.5, v0)
		print("--- trim v0=%.0f" % v0)
		for i in 60 * 14:
			w.time += DT
			b.step(DT)
			if i % 45 == 0 or b.mode >= BoardSim.Mode.WIPEOUT:
				print("t%.1f %s x%.2f y%.2f z%.1f lead%.1f tau%.1f | gnd %.1f line %.1f rel %.1f load %.1f side %.2f fwd(%.2f,%.2f,%.2f) gap %.2f %s" % [i * DT, BoardSim.Mode.keys()[b.mode], b.pos.x, b.pos.y, b.pos.z, b.pos.z - w.break_z(), b.tau, b.ground_speed(), b.vel.z, b.speed_water, b.load_g, b.side_g, b.fwd.x, b.fwd.y, b.fwd.z, b.gap, "SLIDE" if b.sliding else ""])
			if b.mode >= BoardSim.Mode.WIPEOUT:
				print(b.wipe_reason, b.events)
				break
	quit()

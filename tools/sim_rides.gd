extends SceneTree
## Rides each break many times with a simulated casual player (slow reactions, shaky thumbs) and
## prints how rides go. Run before and after any physics change:
##   godot --headless --script tools/sim_rides.gd -- 60
const DT := 1.0 / 60.0
func _initialize() -> void:
	var n := 60
	if OS.get_cmdline_user_args().size() > 0: n = int(OS.get_cmdline_user_args()[0])
	for id in Wave.BREAKS:
		var tot := 0.0; var tube := 0.0; var tubes := 0; var airs := 0; var turns := 0; var top := 0.0; var launches := 0; var caught := 0; var dist := 0.0
		var ends := {}; var attempts := 0; var clips := 0; var clean := 0
		for r in n:
			var rng := RandomNumberGenerator.new(); rng.seed = 1000 + r
			var l := Lineup.new(); l.start(id, 1.0, 0.45, -0.3, 8, 100 + r)
			var w := l.wave; var sp := l.takeoff_spot()
			var b := BoardSim.new(w); b.sit(sp.y + rng.randf_range(-6, 12), sp.x + rng.randf_range(-6, 6) - l.crest_x())
			var tapt := 0.0
			var style := rng.randf(); var tries := {}
			var goal := Vector2.ZERO; var gw := 0.0; var think := 0.0; var phase := 1.0
			for i in 60 * 60:
				l.advance(DT); think -= DT
				if b.mode == BoardSim.Mode.WAIT:
					if i > 60 and b.mode_time < 0.03: break
					if l.eta(l.crest_x() + b.pos.x) < 4.6: b.go()
				if b.mode == BoardSim.Mode.PRONE and i * DT > tapt: b.stroke(true); tapt = i * DT + rng.randf_range(0.3, 0.55)
				if think <= 0.0:
					think = rng.randf_range(0.18, 0.32)
					if b.mode == BoardSim.Mode.PRONE:
						if b.is_wave_carrying(): b.try_popup()
					else:
						if b.height_frac() > 0.68: phase = -1.0
						elif b.height_frac() < 0.22: phase = 1.0
						gw = 0.0
						if b.tau > 0.2: goal = Vector2(-0.1, 0.9); gw = 0.8
						elif b.tau > -0.3: goal = Vector2(phase * 0.5, 0.9); gw = 0.5
						elif b.tau < -3.4: goal = Vector2(-0.6, -0.6); gw = -0.5
						else:
							goal = Vector2(phase * lerpf(0.6, 1.0, style), 0.5); gw = -0.8 if style > 0.4 and rng.randf() < 0.6 else 0.0
							if style > 0.35 and w.hollow_at(b.pos.z + 6.0) > 0.7: gw = -0.8; goal = Vector2(0, 0.6); tries[int(b.pos.z / 80.0)] = 1
						if b.mode == BoardSim.Mode.AIR: goal = Vector2.ZERO; gw = -0.9 if (r + b.airs) % 10 < 7 else 0.0
						goal += Vector2(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.25, 0.25))
				b.stick = b.stick.lerp(goal.limit_length(1.0), 0.2); b.weight = lerpf(b.weight, gw, 0.2)
				b.step(DT)
				if b.mode >= BoardSim.Mode.WIPEOUT: break
			var e := b.wipe_reason; attempts += tries.size(); clean += b.clean_airs
			for ev in b.events: clips += int(ev[0] == "clipped")
			for ev in b.events:
				if ev[0] == "finish": e = ev[1]
				if ev[0] == "missed": e = "missed"
				if ev[0] == "tube": tubes += 1
				if ev[0] == "launch": launches += 1
			if e == "": e = "time"
			ends[e] = ends.get(e, 0) + 1
			if e != "missed": caught += 1
			tot += b.ride_time; tube += b.tube_time; airs += b.airs; turns += b.turns; top = maxf(top, b.top_speed); dist += b.distance
		print("%s  caught %d%% | ride %.1fs, %.0fm | turns %.1f/ride | airs landed %d of %d | tubes made %d of %d tries (%.1fs total) | clean airs %d | lip clips %d | top %.1f m/s" % [id, 100 * caught / n, tot / n, dist / n, float(turns) / n, airs, launches, tubes, attempts, tube, clean, clips, top])
		print("    ends ", ends)
	quit()

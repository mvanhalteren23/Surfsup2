extends SceneTree
## How much can you actually carve? Full stick up the face / down the face, back and forth.
const DT := 1.0 / 60.0
func _initialize() -> void:
	for id in Wave.BREAKS:
		for half in [0.6, 0.9]:
			for wt in [0.0, -1.0, 1.0]:
				var w := Wave.new(); w.load_break(id)
				w.time = w._reef(w.t_break, 20.0) - 1.5 * sqrt(w.height / 9.81)
				var b := BoardSim.new(w); b.start_riding(20.0, 0.5, w.speed)
				var lo := 9.0; var hi := -9.0; var hl := 9.0; var hh := -9.0; var sp := 0.0; var n := 0; var pk := 0.0
				for i in 60 * 10:
					w.time += DT
					var s := 1.0 if fmod(i * DT, half * 2.0) >= half else -1.0
					b.stick = Vector2(s, 0.25)
					b.weight = wt
					b.step(DT)
					if b.mode >= BoardSim.Mode.WIPEOUT: break
					if b.mode != BoardSim.Mode.RIDE or i < 60: continue
					var line: Vector3 = (Vector3(0, 0, 1) - b.normal * b.normal.z).normalized()
					var a := rad_to_deg(b.fwd.signed_angle_to(line, b.normal))
					lo = minf(lo, a); hi = maxf(hi, a); hl = minf(hl, b.height_frac()); hh = maxf(hh, b.height_frac()); sp += b.ground_speed(); n += 1; pk = maxf(pk, absf(b.side_g))
				print("%-7s half %.1fs weight %+.0f | nose swings %4.0f deg | face used %3.0f%% (%.1f m) | peak %.1f g | avg %.0f km/h | lasted %.1fs airs %d %s" % [id, half, wt, hi - lo, (hh - hl) * 100, (hh - hl) * w.height, pk, sp / maxf(n, 1) * 3.6, b.ride_time, b.airs, b.wipe_reason])
	quit()

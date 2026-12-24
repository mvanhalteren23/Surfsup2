extends SceneTree
## How long can the balance bar be held? A person with slow thumbs, against nobody at all.
func _initialize() -> void:
	for assist in [0.7, 0.3]:
		for react in [9.0, 0.35, 0.25, 0.15]:
			var ts := []
			for k in 60:
				var w := Wave.new(); w.load_break("REEF"); var b := BoardSim.new(w); b.assist = assist; b.start_riding(30.0 + k * 1.7, 0.9, 8.0)
				var rng := RandomNumberGenerator.new(); rng.seed = k; var next := 0.0; var t := 0.0; b._peak_t = 1.0
				while b.mode == BoardSim.Mode.RIDE and t < 40.0:
					if t > next and react < 5.0: next = t + react * rng.randf_range(0.8, 1.2); b.tip_in = clampf(-(b.tip * 1.5 + b._tip_v * 0.5) + rng.randf_range(-0.2, 0.2), -1.0, 1.0)
					b._peak_t = 1.0; b._update_tip(1 / 60.0, 5.0); t += 1 / 60.0
				ts.append(t)
			ts.sort(); print("assist %.1f  %s: falls after %.1f s (quick) %.1f (typical) %.1f (best)" % [assist, "no thumb" if react > 5.0 else "reacts every %.2f s" % react, ts[6], ts[30], ts[54]])
	var n := {}; for d in 5000: n[Daily.weather(Daily.FIRST_DAY + d)] = n.get(Daily.weather(Daily.FIRST_DAY + d), 0) + 1
	print("weather over 5000 days ", n); print("next days ", range(10).map(func(d): return Daily.weather(Daily.FIRST_DAY + d)))
	quit()

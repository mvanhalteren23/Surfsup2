extends SceneTree
## Coast vs pump vs load-and-pop: speed down the line over the first seconds, before you outrun the wave.
const DT := 1.0 / 60.0
func _initialize() -> void:
	for id in Wave.BREAKS:
		for style in ["coast", "drive", "carve", "load+pop"]:
			var w := Wave.new(); w.load_break(id); w.time = w._reef(w.t_break, 20.0) - 0.4 * sqrt(w.height / 9.81)
			var b := BoardSim.new(w); b.start_riding(20.0, 0.5, 7.0)
			var d := -1.0; var s := ""
			for i in 60 * 8:
				w.time += DT
				if style == "drive": b.weight = 1.0
				if style in ["carve", "load+pop"]:
					if b.height_frac() > 0.66: d = -1.0
					elif b.height_frac() < 0.30: d = 1.0
					b.stick = Vector2(0.7 * d, 0.8)
				if style == "load+pop": b.weight = -1.0 if (d < 0.0 and b.height_frac() < 0.55) or (d > 0.0 and b.height_frac() < 0.36) else 0.0
				b.step(DT)
				if b.mode >= BoardSim.Mode.WIPEOUT: s += b.wipe_reason; break
				if i % 60 == 59: s += "%.0fm/%.0fkmh  " % [b.pos.z - 20.0, b.ground_speed() * 3.6]
			print("%-7s %-9s %s" % [id, style, s])
	quit()

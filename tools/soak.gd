extends SceneTree
## Plays the real game loop with a bot for a few waves, to catch script errors in the full game.
var g: Node
var t := 0.0
var waves := 0
var bad := 0
var feet := 0.0
var busy := 0
var frames := 0
func _initialize() -> void:
	Engine.max_fps = 0
	g = load("res://main.tscn").instantiate(); root.add_child(g)
	(func(): g.hud.show_menu(false); g.playing = true).call_deferred()
	g.autopilot = func(s):
		if s.mode == BoardSim.Mode.WAIT and g.lineup.current()["n"] != 2 and g.lineup.eta(g.lineup.crest_x() + s.pos.x) < 4.8: s.go()
		if s.mode == BoardSim.Mode.PRONE and s._stroke_t > 0.4: s.stroke(true)
		if s.is_wave_carrying(): s.try_popup()
		s.stick = Vector2(sin(g.lineup.time * 1.9) * 0.8, 0.6) if s.mode == BoardSim.Mode.RIDE else Vector2.ZERO
func _process(d: float) -> bool:
	t += d
	for i in 5:
		# Uneven frame times, like a real phone.
		var t0 := Time.get_ticks_usec()
		g._process([1.0 / 60.0, 1.0 / 120.0, 1.0 / 30.0, 0.07, 1.0 / 60.0][i])
		busy += Time.get_ticks_usec() - t0
		frames += 1
		for k in 7:
			var v: Vector3 = g.rider._o[k]
			if not v.is_finite() or v.length() > 6.0: bad += 1
		if g.sim.mode == BoardSim.Mode.RIDE and g.sim.popup_t >= 1.0 and g.sim.mode_time > 0.4:
			feet = maxf(feet, g.rider._o[5].distance_to(Vector3(0.05, 0.16, -0.40)))
	if g._summary_up:
		if waves == 0 and DisplayServer.get_name() != "headless" and g.hud._summary.visible:
			waves += 1
			return false
		if DisplayServer.get_name() != "headless" and waves == 1:
			root.get_texture().get_image().save_png("build/summary.png")
			g.hud._summary.visible = false; g.hud._tune.visible = true; waves += 1
			return false
		if DisplayServer.get_name() != "headless" and waves == 2:
			waves += 1; return false
		if DisplayServer.get_name() != "headless":
			root.get_texture().get_image().save_png("build/tune.png")
			quit()
		print("wave done: %s %.0fs %.0fm turns %d airs %d %s" % [BoardSim.Mode.keys()[g.sim.mode], g.sim.ride_time, g.sim.distance, g.sim.turns, g.sim.airs, g.sim.wipe_reason])
		waves += 1
		if waves >= 6:
			print("limbs out of place: %d | front foot strays %.3f m | game code %.2f ms per frame" % [bad, feet, busy / 1000.0 / frames])
			quit()
		if waves % 2 == 0: g.back_to_lineup()
		else:
			g.hud.picks["break"] = ["REEF", "MELLOW"][(waves / 2) % 2]; g.start_session(g.hud.picks)
	return t > 400.0

extends SceneTree
## Plays the real game loop with a bot for a few waves, to catch script errors in the full game.
var g: Node
var t := 0.0
var waves := 0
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
	for i in 5: g._process(1.0 / 60.0)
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
		if waves >= 6: quit()
		if waves % 2 == 0: g.back_to_lineup()
		else:
			g.hud.picks["break"] = ["REEF", "MELLOW"][(waves / 2) % 2]; g.start_session(g.hud.picks)
	return t > 400.0

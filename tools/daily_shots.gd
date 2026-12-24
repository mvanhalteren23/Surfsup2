extends "res://tools/shots.gd"
## Pictures of the wake and the daily challenge. -- <dir>
func daily_ride(z: float, tau: float) -> void:
	g.start_daily(); var w: Wave = g.lineup.wave
	g.lineup.advance(w._reef(w.t_break, z) + tau * sqrt(w.height_at(z) / 9.81) - w.time); g.sim.start_riding(z, 0.5, 9.0); g.cam.reset(); c = 0
func _process(_d: float) -> bool:
	n += 1
	if n < 25: return false
	if n == 25:
		g.set_process(false); g.daily_log = {g.daily.day: {"best": 2310, "goals": 1, "tries": 3}, g.daily.day - 1: {"goals": 3}}; g._new_day(g.daily.day)
		steps = [
			func(): snap("d1_menu"),
			func(): g.hud.show_daily(); g.render(g.lineup.wave.time, g.sim.pos, g.sim.fwd, g.sim.normal, D),
			func(): snap("d2_daily"),
			func():
				session(8.5); g.autopilot = func(s):
					if g.lineup.eta(g.lineup.crest_x() + s.pos.x) < 5.5: s.go()
					if s.mode == BoardSim.Mode.PRONE: s.stroke(true) if s._stroke_t > 0.4 else null
				while g.sim.mode == BoardSim.Mode.WAIT: run(5)
				run(130),
			func(): snap("d3_paddle"),
			func(): session(8.5); ap(func(s): s.stick = Vector2(0, 0.4); s.weight = 0.6); ride(40, -1.5, 9, 0.5); run(110),
			func(): snap("d4_trim"),
			func(): session(12.0); ap(func(s): c += 1; s.stick = Vector2(0.95 if c % 100 < 45 else -0.95, 0.35); s.weight = -0.5; s.lean = s.lean_want); ride(40, -1.4, 11, 0.4); run(150),
			func(): snap("d5_carve"),
			func(): session(17.0); ap(func(s): s.stick = Vector2.ZERO; s.weight = -0.7 if s.tau < 0.5 else 0.3); ride(135, -0.8, 9, 0.4); run(190),
			func(): snap("d6_tube"),
			func(): ap(func(s): c += 1; s.stick = Vector2(0.9 if c % 90 < 45 else -0.9, 0.45); s.lean = s.lean_want); daily_ride(40, -1.2); run(200),
			func(): snap("d7_daily_ride"),
			func(): g.sim.wipe("LIP TO THE HEAD"); run(110),
			func(): snap("d8_result"),
			func(): quit()]
	if n % 4 == 0 and i < steps.size(): steps[i].call(); i += 1
	return false

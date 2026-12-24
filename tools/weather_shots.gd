extends "res://tools/daily_shots.gd"
## The weather, the balance bar and the tube. -- <dir>
func sky(k: String, hour: float) -> void:
	g.daily["weather"] = k; g.daily["mult"] = 1.0; g.daily["gusts"] = 0.8 if k == "storm" else 0.0; g.daily["hour"] = hour; g.daily["wind"] = -0.9 if k == "storm" else -0.05
	g.daily["height"] = 6.4; g.on_daily = true; g.hud.set_daily(g.daily, {}, 0); g.start_daily(); 
func _process(_d: float) -> bool:
	n += 1
	if n < 25: return false
	if n == 25:
		g.set_process(false)
		steps = [
			func(): sky("storm", 9.0); g.hud.show_daily(); g.render(g.lineup.wave.time, g.sim.pos, g.sim.fwd, g.sim.normal, D),
			func(): snap("w1_menu"),
			func(): g.hud.show_menu(false); ap(func(s): c += 1; s.stick = Vector2(0.9 if c % 100 < 45 else -0.9, 0.4); s.lean = s.lean_want); daily_ride(50, -1.2); run(110),
			func(): g.air._next_strike = 0.0; run(2),
			func(): snap("w2_storm"),
			func(): ap(func(s): s.stick = Vector2.ZERO; s.weight = -0.7 if s.tau < 0.5 else 0.3; s.tip_in = clampf(-s.tip * 0.7, -1, 1)); daily_ride(135, -0.8); run(170),
			func(): snap("w3_storm_tube"),
			func(): sky("rain", 14.0); ap(func(s): s.stick = Vector2(0.75 if s.height_frac() < 0.86 else -0.1, 0.6); s.tip_in = clampf(-s.tip * 0.8, -1, 1)); daily_ride(40, -2.0); run(100),
			func(): snap("w4_rain_peak"),
			func(): sky("fog", 7.0); ap(func(s): c += 1; s.stick = Vector2(0.9 if c % 100 < 45 else -0.9, 0.4); s.lean = s.lean_want); daily_ride(50, -1.2); run(110),
			func(): snap("w5_fog"),
			func(): sky("storm", 17.5); g.autopilot = func(s): pass; run(30),
			func(): snap("w6_storm_lineup"),
			func(): quit()]
	if n % 4 == 0 and i < steps.size(): steps[i].call(); i += 1
	return false

extends RefCounted
## A casual simulated player: slow reactions, shaky thumbs, both sticks. Rides one wave of a lineup.
## tube_mood below 0 = a tube hunter, who stalls until the lip covers him and only then runs for it.
const DT := 1.0 / 60.0
static func ride(l: Lineup, sd: int, tube_mood := 0.35) -> Dictionary:
	var rng := RandomNumberGenerator.new(); rng.seed = 1000 + sd
	var w := l.wave; var sp := l.takeoff_spot()
	var b := BoardSim.new(w); b.sit(sp.y + rng.randf_range(-4, 9), sp.x + rng.randf_range(-5, 5) - l.crest_x())
	var score := RideScore.new(); score.mult = float(l.daily.get("mult", 1.0)); var style := rng.randf(); var tapt := 0.0; var think := 0.0; var phase := 1.0; var end := "time"; var missed := false; var tipping := 0.0
	var goal := Vector2.ZERO; var joy := Vector2.ZERO; var body := Vector2.ZERO; var bgoal := Vector2.ZERO
	for i in 60 * 120:
		l.advance(DT); think -= DT
		if b.mode == BoardSim.Mode.WAIT and l.eta(l.crest_x() + b.pos.x) < 4.6: b.go()
		if b.mode == BoardSim.Mode.PRONE and i * DT > tapt: b.stroke(true); tapt = i * DT + rng.randf_range(0.3, 0.55)
		if think <= 0.0:
			think = rng.randf_range(0.18, 0.32)
			tipping = clampf(-(b.tip * 1.5 + b._tip_v * 0.5) + rng.randf_range(-0.2, 0.2), -1.0, 1.0)
			if b.mode == BoardSim.Mode.PRONE:
				if b.is_wave_carrying(): b.try_popup()
			else:
				if b.height_frac() > 0.66: phase = -1.0
				elif b.height_frac() < 0.24: phase = 1.0
				goal = Vector2(0.0, phase * lerpf(0.65, 1.0, style))
				if b.tau > -0.1: goal = Vector2(-0.9, phase * 0.4)
				elif b.tau < -5.2: goal = Vector2(0.8, phase * 0.4)
				elif style > tube_mood and w.hollow_at(b.pos.z + 6.0) > 0.7: goal = Vector2(0.85, 0.0)
				if tube_mood < 0.0 and w.hollow_at(b.pos.z + 3.0) > 0.55:
					var hold := clampf((0.36 - b.height_frac()) * 3.0, -0.6, 0.6)
					if b.tau < -0.2: goal = Vector2(0.85, hold)
					elif b.tau < 0.75: goal = Vector2(-0.15, hold)
					else: goal = Vector2(-1.0, hold)
				if b.mode == BoardSim.Mode.AIR: goal = Vector2(0, -1.0)
				bgoal = Vector2(-0.7 if goal.x < -0.5 else (0.6 if goal.x > 0.5 else (0.55 if goal.y < -0.3 else -0.35)), goal.y * 0.8) + Vector2(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.25, 0.25))
				if b.mode == BoardSim.Mode.AIR: bgoal = Vector2(0.6, 0)
				goal += Vector2(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.25, 0.25))
		joy = joy.lerp(goal.limit_length(1.0), 0.2); body = body.lerp(bgoal.limit_length(1.0), 0.2)
		if b.mode in [BoardSim.Mode.RIDE, BoardSim.Mode.AIR]: RideControl.apply(b, joy, Vector2(body.x if not b.tip_on else tipping, body.y))
		b.step(DT)
		for e in b.events:
			score.feed(e)
			if e[0] == "missed": missed = true
			if e[0] == "finish": end = e[1]
		b.events.clear()
		if b.ride_time > 0.0: score.sync_distance(b.distance)
		if missed or b.mode >= BoardSim.Mode.WIPEOUT: break
	if b.wipe_reason != "": end = b.wipe_reason
	if missed: end = "missed"
	return {"sim": b, "score": score, "end": end}

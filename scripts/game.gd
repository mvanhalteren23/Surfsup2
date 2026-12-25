extends Node3D
## Wires the simulation to the screen. The sim always advances in fixed 1/60 s ticks, whatever the
## display does, and the picture is interpolated between ticks.

const TICK := 1.0 / 60.0
## Jumps and tubes play this many times slower.
const SLOW_MO := 1.5
const SAVE := "user://dawn2.cfg"
## Bump when the feel defaults change, so old saved sliders don't hide the new tuning.
const FEEL_VERSION := 2

var lineup := Lineup.new()
var sim: BoardSim
var wave_view := WaveView.new()
var rider := RiderView.new()
var shore := ShoreView.new()
var air := Atmosphere.new()
var spray := SprayView.new()
var cam := SurfCamera.new()
var mirror := MirrorView.new()
var hud := Hud.new()
var touch := TouchInput.new()
var sounds := Sounds.new()
var best := {}
## Daily challenge: today's wave, the current ride's score, and {day: {best, goals, tries}}.
var daily := {}
var on_daily := false
var score := RideScore.new()
var daily_log := {}
var _day_t := 0.0
var playing := false
## Tools and tests can drive the sim themselves.
var autopilot := Callable()

var _marker := MeshInstance3D.new()
var _acc := 0.0
var _prev := {}
var _slow := 1.0
var _paddle_btn := false
var _summary_up := false
var _set_called := false
var _hour := 8.0
var _guard := SmoothGuard.new()
var _coached := 0
## Landing reminders left to show.
var _air_coach := 4
## Seconds of balance bar help left to show.
var _bar_coach := 8.0


func _ready() -> void:
	lineup.start("REEF", 1.0, 0.5, -0.6, 8.5, 1)
	sim = BoardSim.new(lineup.wave)
	add_child(wave_view)
	wave_view.setup(lineup.wave)
	add_child(air)
	air.setup()
	add_child(rider)
	rider.setup()
	wave_view.followers.append(rider._wake_mat)
	add_child(shore)
	shore.setup()
	wave_view.fx.append_array([rider._wake_mat, rider._board_mat, rider._body_mat, shore.land_mat])
	add_child(mirror)
	mirror.setup(rider)
	add_child(spray)
	spray.setup()
	add_child(_marker)
	_build_marker()
	cam.far = 1800.0
	cam.near = 0.08
	add_child(cam)
	cam.make_current()
	add_child(sounds)
	var tl := CanvasLayer.new()
	tl.layer = 0
	add_child(tl)
	tl.add_child(touch)
	add_child(hud)
	hud.next_wave.connect(back_to_lineup)
	hud.paddle_out.connect(func(): start_session(hud.picks))
	hud.daily_go.connect(start_daily)
	hud.share.connect(func(): DisplayServer.clipboard_set(Daily.share_text(daily, daily_log.get(daily["day"], {}), Daily.streak(daily_log, daily["day"]))))
	hud.thumb.connect(_on_thumb)
	hud.setting_changed.connect(_on_setting)
	hud.menu_opened.connect(func(): touch.release())
	hud.picked.connect(func(): rider.set_character(hud.picks["who"]))
	touch.zones = hud.thumb_zones()
	touch.tapped.connect(func(): if sim.is_wave_carrying(): sim.try_popup())
	_load()
	hud.load_settings(sim)
	hud.refresh_menu()
	_new_day(Daily.today())
	start_session(hud.picks)
	playing = false
	hud.show_menu(true)


func start_session(p: Dictionary) -> void:
	on_daily = false
	rider.set_character(p.get("who", rider.who))
	var seed_v := int(Time.get_unix_time_from_system()) % 100000
	lineup.start(p["break"], p["size"], p["tide"], p["wind"], p["hour"], seed_v)
	_hour = p["hour"]
	playing = true
	_sit_at_peak()
	_save()


func start_daily() -> void:
	_new_day(Daily.today())
	on_daily = true
	rider.set_character(hud.picks.get("who", rider.who))
	lineup.start_daily(daily)
	_hour = daily["hour"]
	playing = true
	_sit_at_peak()
	_save()
	hud.callout("STORM WARNING" if daily["weather"] == "storm" else "%s, #%d" % [str(daily["name"]).to_upper(), daily["number"]], 2.6)


## Midnight brings a new wave. Whoever is out on yesterday's gets to finish the ride.
func _new_day(day: int) -> void:
	if daily.is_empty() or int(daily["day"]) != day:
		daily = Daily.make(day)
	hud.set_daily(daily, daily_log.get(day, {}), Daily.streak(daily_log, day))


func back_to_lineup() -> void:
	lineup.skip_to_next(11.0 if on_daily else 13.0)
	if not on_daily:
		_hour = minf(19.0, _hour + 0.12)
	_sit_at_peak()


func _sit_at_peak() -> void:
	var sp := lineup.takeoff_spot()
	sim.wave = lineup.wave
	sim.sit(sp.y + 7.0, sp.x - 6.0 - lineup.crest_x())
	_summary_up = false
	_set_called = false
	score = RideScore.new()
	score.mult = float(daily.get("mult", 1.0)) if on_daily else 1.0
	_acc = 0.0
	hud.hide_summary()
	touch.enabled = true
	touch.release()
	rider.clear_wake()
	cam.reset()
	_new_wave_in_view()
	var sky: String = daily.get("weather", "clear") if on_daily else "clear"
	air.set_hour(_hour, wave_view, sky)
	sounds.weather = sky
	wave_view.set_rain(air.rain, 1.0 if sky == "storm" else 0.0)
	shore.set_tint(air.fog_color)
	spray.set_tint(air.foam_color)
	rider.set_tint(air.foam_color)
	_prev = _snap()


func _new_wave_in_view() -> void:
	wave_view.set_wave(lineup.wave)
	wave_view.set_swells(lineup.swells())


func _snap() -> Dictionary:
	return {"p": sim.pos, "f": sim.fwd, "n": sim.normal, "t": lineup.wave.time}


func _process(dt: float) -> void:
	if _guard.tick(dt):
		get_viewport().scaling_3d_scale = _guard.scale
		# The reflection is the first thing to go when a phone is struggling.
		mirror.allowed = _guard.scale > 0.79
	dt = minf(dt, 0.1)
	var run := playing and not hud.is_paused()
	var big := (sim.mode == BoardSim.Mode.AIR and sim._real_air) or (sim.mode == BoardSim.Mode.RIDE and sim.in_tube)
	var want := 1.0 / SLOW_MO if big else 1.0
	_slow = lerpf(_slow, want, 1.0 - exp(-9.0 * dt))
	if run:
		_acc += dt * _slow
	while _acc >= TICK:
		_acc -= TICK
		_prev = _snap()
		tick()
	var k := _acc / TICK
	var p: Vector3 = _prev["p"].lerp(sim.pos, k)
	var f: Vector3 = _prev["f"].slerp(sim.fwd, k).normalized() if _prev["f"].dot(sim.fwd) > -0.9 else sim.fwd
	var n: Vector3 = _prev["n"].lerp(sim.normal, k).normalized()
	render(lerpf(_prev["t"], lineup.wave.time, k), p, f, n, dt * _slow if run else 0.0)
	sounds.sync(sim, dt, not run)
	_guide(dt)
	_day_t += dt
	if _day_t > 5.0:
		_day_t = 0.0
		if hud.in_menu() and Daily.today() != int(daily["day"]):
			_new_day(Daily.today())


func tick() -> void:
	if autopilot.is_valid():
		autopilot.call(sim)
	else:
		if sim.mode in [BoardSim.Mode.RIDE, BoardSim.Mode.AIR]:
			RideControl.apply(sim, touch.stick, touch.weigh)
		elif sim.mode == BoardSim.Mode.WAIT:
			# Same view, same stick: up = out to sea, left = down the line.
			sim.stick = Vector2(-touch.stick.y, -touch.stick.x)
		else:
			sim.stick = Vector2(0.0, -touch.stick.x)
			sim.weight = -touch.weigh.x
		sim.paddling = _paddle_btn
	lineup.advance(TICK)
	sim.step(TICK)
	if sim.mode == BoardSim.Mode.WAIT and sim.pos.x < -maxf(30.0, lineup.wave.height * 8.0):
		_hand_over()
	_drain()


## This one has gone by. The next wave becomes the frame everything is drawn in.
func _hand_over() -> void:
	var wx := lineup.crest_x() + sim.pos.x
	var old := sim.pos.x
	lineup.next_wave()
	sim.change_wave(lineup.wave, wx - lineup.crest_x())
	cam.shift_x(sim.pos.x - old)
	_new_wave_in_view()
	_set_called = false
	_prev = _snap()


func render(t: float, p: Vector3, f: Vector3, n: Vector3, dt: float) -> void:
	wave_view.sync(t, p)
	# In the menu, away from the action, your surfer stands up to be looked at.
	var show_off: bool = hud.in_menu() and sim.mode == BoardSim.Mode.WAIT
	if rider.showcase != show_off:
		rider.showcase = show_off
		rider._snap = true
		cam.reset()
	cam.showcase = show_off
	rider.sync(sim, p, f, n, get_process_delta_time() if show_off else dt)
	var cx := lineup.crest_x()
	shore.sync(cx)
	spray.sync(lineup.wave, lineup.wave.break_z())
	cam.sync(sim, p, maxf(dt, 0.0001))
	wave_view.set_board(p, f, n, sim.gap if sim.mode == BoardSim.Mode.AIR else 0.0)
	mirror.sync(cam, sim, p, n, wave_view, air)
	if air.sync(dt, cam):
		# Far lightning takes a while to be heard.
		sounds.thunder(air.strike_delay, air.strike_power)
	var sp := lineup.takeoff_spot()
	var mx := sp.x - cx
	_marker.visible = playing and not show_off and sim.mode == BoardSim.Mode.WAIT and sim.assist > 0.25 and mx > 4.0
	_marker.position = Vector3(mx, 0.12, sp.y)
	_marker.rotation.y += dt * 0.6


func _on_thumb(id: String, on: bool) -> void:
	if not playing:
		return
	match id:
		"paddle":
			_paddle_btn = on
			if on:
				sim.stroke(true)
		"stand":
			if on:
				sim.try_popup()
		"go":
			if on:
				sim.go()
		"dive":
			if on:
				sim.dive()


func _drain() -> void:
	if sim.mode in [BoardSim.Mode.RIDE, BoardSim.Mode.AIR]:
		score.sync_distance(sim.distance)
	for e in sim.events:
		var worth := score.feed(e)
		match e[0]:
			"go":
				sounds.shot("paddle", 0.8)
			"stroke":
				sounds.shot("paddle", 0.35 + 0.45 * e[1])
				_buzz(12)
			"missed":
				hud.callout("IT ROLLED UNDER YOU")
			"dive":
				sounds.shot("dive", 0.8)
			"washed":
				hud.callout("WASHED IN")
				sounds.shot("wipeout", 0.7, 1.2)
				cam.kick(0.7)
				_buzz(80)
			"gust":
				hud.callout("GUST!", 0.8)
				sounds.shot("gust", 0.8)
				_buzz(35)
			"peak":
				hud.callout("PEAK  %.1f s" % e[1] + _plus(worth))
			"popup":
				hud.callout("CRITICAL DROP" if e[1] > 0.22 else "UP AND RIDING")
				sounds.shot("popup", 0.8)
				_coached += 1
				_buzz(30)
			"early_stand":
				hud.callout("TOO EARLY")
			"pop":
				touch.flash = 1.0
				sounds.shot("pop", 0.35 + 0.5 * e[1], 0.9 + 0.3 * e[1])
				_buzz(int(18 + 30 * e[1]))
			"turn":
				var name := "BOTTOM TURN" if e[3] < 0.35 else ("TOP TURN" if e[3] > 0.68 else "CARVE")
				if e[1] > 2.5:
					name = "CUTBACK"
				hud.callout(name + _plus(worth), 0.9)
				sounds.shot("carve", clampf(e[2] * 0.28, 0.25, 0.95))
				_buzz(22)
			"clipped":
				hud.callout("LIP CLIPPED YOU")
				rider.burst(sim.pos + sim.normal * 1.2, Vector3(3, 2, 0))
				sounds.shot("land", 0.6, 1.2)
				cam.kick(0.6)
				_buzz(70)
			"launch":
				rider.burst(sim.pos, sim.vel * 0.5 + Vector3.UP * 2.0)
				sounds.shot("carve", 0.7, 1.25)
				_buzz(25)
			"air":
				var t: String = "AIR  %.1f s" % e[1] if e[2] < 200.0 else "AIR %d" % (int(round(e[2] / 180.0)) * 180)
				hud.callout((t if e[3] else t + "  (stiff)") + _plus(worth))
				rider.burst(sim.pos, sim.normal * 6.0)
				if e[3]:
					_air_coach -= 1
				sounds.shot("land", 0.9)
				cam.kick(0.5)
				_buzz(45)
			"tube":
				hud.callout("TUBE  %.1f s" % e[1] + _plus(worth))
				sounds.shot("spit", 0.9)
				_buzz(60)
			"wipeout":
				rider.burst(sim.pos, Vector3(1, 7, 1))
				sounds.shot("wipeout", 0.95)
				cam.kick(1.0)
				_buzz(120)
	sim.events.clear()


func _plus(worth: int) -> String:
	return "  +%d" % worth if on_daily and worth > 0 else ""


func _guide(dt: float) -> void:
	hud.sync(sim, dt)
	hud.score(score.total(), on_daily and playing and sim.mode in [BoardSim.Mode.RIDE, BoardSim.Mode.AIR])
	touch.charge = sim.charge
	touch.show_stick = playing
	touch.dual = playing and sim.mode in [BoardSim.Mode.RIDE, BoardSim.Mode.AIR]
	touch.balance = sim.balance
	touch.ideal = sim.lean_want
	touch.ideal_a = lerpf(touch.ideal_a, smoothstep(0.2, 0.6, absf(sim.lean_want)) if sim.mode == BoardSim.Mode.RIDE else 0.0, minf(1.0, 10.0 * dt))
	touch.tip = sim.tip
	touch.tip_a = move_toward(touch.tip_a, 1.0 if playing and sim.tip_on else 0.0, dt * (6.0 if sim.tip_on else 3.0))
	touch.tip_hard = clampf(sim.tip_t / 8.0, 0.0, 1.0)
	if sim.tip_on and absf(sim.tip) > 0.62 and Engine.get_process_frames() % 9 == 0:
		_buzz(12)
	if not playing:
		hud.thumbs([])
		hud.hint("")
		return
	match sim.mode:
		BoardSim.Mode.WAIT:
			_guide_lineup()
		BoardSim.Mode.PRONE:
			var ready := sim.is_wave_carrying()
			hud.thumbs(["paddle", "stand"])
			hud.ring(sim.paddle_power)
			hud.pulse("stand", ready)
			hud.info(_wave_text())
			if ready:
				hud.hint("It has you. STAND UP!")
			elif sim.paddle_power < 0.7:
				hud.hint("Tap PADDLE in rhythm. Slide it left to lean in")
			else:
				hud.hint("Good. Keep it full until the wave lifts you")
		BoardSim.Mode.RIDE:
			hud.thumbs([])
			if sim.tip_on:
				if _bar_coach > 0:
					hud.hint("Right thumb left and right. Stay in the middle")
					_bar_coach -= dt
				else:
					hud.hint("")
			elif sim.balance < 0.32 or sim._still_t > 1.6:
				hud.hint("Lean with the turn!" if sim.lean_match < -0.15 else "Losing your balance! Keep moving")
				if sim.balance < 0.3 and Engine.get_process_frames() % 12 == 0:
					_buzz(15)
			elif sim.foam_meter > 0.25:
				hud.hint("Whitewater! Steer left, front foot")
			elif sim.tau > 0.3 and not sim.in_tube and lineup.wave.hollow_at(sim.pos.z) > 0.25:
				hud.hint("Lip's throwing. Stay low")
			elif not sim.in_tube and sim.tau > -2.4 and lineup.wave.hollow_at(sim.pos.z + 9.0) > 0.7:
				hud.hint("Tube ahead! Steer right, back foot")
			elif sim.tau < -5.0 and sim.ride_time > 2.5:
				hud.hint("Too far ahead. Steer right to cut back")
			elif _coached <= 3 and sim.ride_time < 4.0:
				hud.hint("Left thumb steers. Right thumb leans")
			elif _coached <= 3 and sim.ride_time < 9.0:
				hud.hint("Drop on your back foot, climb on your front")
			else:
				hud.hint("")
		BoardSim.Mode.AIR:
			hud.thumbs([])
			hud.hint("Hold down to land it" if _air_coach > 0 and sim._real_air and sim.vel.y < 1.0 else "")
		BoardSim.Mode.WIPEOUT, BoardSim.Mode.DONE:
			hud.thumbs([])
			hud.info("")
			hud.hint("")
			if not _summary_up and (sim.mode_time > 1.5 or sim.mode == BoardSim.Mode.DONE):
				_end_ride()
		_:
			hud.thumbs([])
			hud.hint("")


func _guide_lineup() -> void:
	var wx := lineup.crest_x() + sim.pos.x
	var eta := lineup.eta(wx)
	var w := lineup.current()
	hud.info(_wave_text() + "\n%s   %s" % [lineup.tide_name(), lineup.wind_name()])
	if not on_daily and int(w["n"]) == 1 and eta < 15.0 and not _set_called:
		_set_called = true
		hud.callout("SET COMING", 2.0)
		sounds.shot("set", 0.7)
	# How far through its life the wave will be when it gets here.
	var h := lineup.wave.height_at(sim.pos.z)
	var tau_here := sim.tau + eta / sqrt(h / 9.81)
	var broken := tau_here > 0.9
	if broken and eta > -0.5 and eta < 4.5:
		hud.thumbs(["dive"])
		hud.pulse("dive", eta < 1.3)
		hud.hint("It'll break on you. DIVE as it reaches you" if sim.tumble <= 0.0 else "")
		return
	hud.thumbs(["go"])
	var good := eta > 2.8 and eta < 6.5
	hud.pulse("go", good)
	if eta > 9.0 or eta < 1.2:
		hud.dim("go", true)
	var sp := lineup.takeoff_spot()
	var dz := sp.y - sim.pos.z
	if sim.tumble > 0.0:
		hud.hint("")
	elif eta < 1.2:
		hud.hint("Let that one go")
	elif good:
		hud.hint("Take it? Hit GO" if absf(dz) < 26.0 else "GO, or wait for one closer to you")
	elif absf(dz) > 9.0:
		hud.hint("Peak is %d m to your %s" % [roundi(absf(dz)), "left" if dz > 0.0 else "right"])
	else:
		hud.hint("You're in the spot. Wait for it")


func _wave_text() -> String:
	var w := lineup.current()
	var eta := maxf(0.0, lineup.eta(lineup.crest_x() + sim.pos.x))
	if on_daily:
		return "%s   %d ft   %d s" % [daily["name"], roundi(float(daily["height"]) * 3.28), roundi(eta)]
	return "Wave %d of %d   %d ft   %d s" % [w["n"], w["of"], Lineup.feet(lineup.break_id, w["size"]), roundi(eta)]


func _end_ride() -> void:
	_summary_up = true
	touch.enabled = false
	touch.release()
	best["distance"] = maxf(best.get("distance", 0.0), sim.distance)
	best["tube"] = maxf(best.get("tube", 0.0), sim.tube_best)
	_save()
	if on_daily:
		_end_daily()
		return
	var title := sim.wipe_reason.capitalize() if sim.mode == BoardSim.Mode.WIPEOUT else "Clean ride"
	var w := lineup.current()
	hud.show_summary(sim, title, "%d ft, wave %d of %d" % [Lineup.feet(lineup.break_id, w["size"]), w["n"], w["of"]], best)


func _end_daily() -> void:
	var day: int = daily["day"]
	var rec: Dictionary = daily_log.get(day, {"best": 0, "goals": 0, "tries": 0})
	var fresh := []
	for i in 3:
		if Daily.met(daily["goals"][i], sim, score) and (int(rec["goals"]) >> i) & 1 == 0:
			rec["goals"] = int(rec["goals"]) | (1 << i)
			fresh.append(i)
	var better := score.total() > int(rec["best"])
	rec["best"] = maxi(int(rec["best"]), score.total())
	rec["tries"] = int(rec["tries"]) + 1
	daily_log[day] = rec
	_save()
	var run := Daily.streak(daily_log, day)
	hud.set_daily(daily, rec, run)
	var title := sim.wipe_reason.capitalize() if sim.mode == BoardSim.Mode.WIPEOUT else "Clean ride"
	hud.show_daily_summary(title, daily, score, rec, fresh, better, run)
	if not fresh.is_empty():
		sounds.shot("set", 0.6, 1.4)
		_buzz(60)


func _build_marker() -> void:
	var t := TorusMesh.new()
	t.inner_radius = 2.3
	t.outer_radius = 2.55
	t.rings = 40
	t.ring_segments = 6
	_marker.mesh = t
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.62, 0.22, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_marker.material_override = m
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _on_setting() -> void:
	hud.apply_settings(sim)
	_save()


func _buzz(ms: int) -> void:
	Input.vibrate_handheld(ms)


func _save() -> void:
	var c := ConfigFile.new()
	for k in best:
		c.set_value("best", k, best[k])
	for k in hud.picks:
		c.set_value("session", k, hud.picks[k])
	c.set_value("daily", "log", daily_log)
	c.set_value("feel", "version", FEEL_VERSION)
	for s in Hud.SETTINGS:
		c.set_value("feel", s[1], sim.get(s[1]))
	c.save(SAVE)


func _load() -> void:
	var c := ConfigFile.new()
	if c.load(SAVE) != OK:
		return
	if c.has_section("best"):
		for k in c.get_section_keys("best"):
			best[k] = c.get_value("best", k)
	daily_log = c.get_value("daily", "log", {})
	for k in hud.picks:
		hud.picks[k] = c.get_value("session", k, hud.picks[k])
	if int(c.get_value("feel", "version", 0)) == FEEL_VERSION:
		for s in Hud.SETTINGS:
			sim.set(s[1], c.get_value("feel", s[1], sim.get(s[1])))

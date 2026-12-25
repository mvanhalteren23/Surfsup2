extends SceneTree
## godot --headless --script tests/run_tests.gd   (exit code 1 on failure)
const DT := 1.0 / 60.0
var fails := 0
var _g: Node
var _frame := 0
var _h0 := 0.0
var _keep := ""
func press(i: int, on: bool, p: Vector2) -> void:
	var e := InputEventScreenTouch.new(); e.index = i; e.pressed = on; e.position = p; root.push_input(e, true)
func drag(i: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new(); e.index = i; e.position = p; root.push_input(e, true)
func tap(b: Control) -> void:
	for on in [true, false]:
		var e := InputEventMouseButton.new(); e.button_index = MOUSE_BUTTON_LEFT; e.pressed = on; e.position = b.get_global_rect().get_center(); e.global_position = e.position; root.push_input(e, true)
## Rides in the real game with real thumbs. dir(t) = left thumb, body(t) = right thumb (null = not on the screen).
func thumb(secs: float, dir: Callable, body := Callable()) -> Dictionary:
	_g.hud.show_menu(false); _g.start_session(_g.hud.picks); _g.lineup.start("REEF", 1.0, 0.5, -0.3, 8, 5); _g._sit_at_peak()
	var w: Wave = _g.lineup.wave
	_g.lineup.advance(w._reef(w.t_break, w.shift + 20.0) - 0.8 - w.time)
	_g.sim.start_riding(w.shift + 20.0, 0.5, 8.0)
	_g._guide(DT)
	var at := Vector2(200, 450); var rt := Vector2(1000, 450)
	press(0, true, at)
	if body.is_valid(): press(1, true, rt)
	var lo := 9.0; var hi := -9.0; var t := 0.0; var bal := 0.0; var n := 0; var match_sum := 0.0
	while t < secs and _g.sim.mode in [BoardSim.Mode.RIDE, BoardSim.Mode.AIR]:
		drag(0, at + dir.call(t) * 85.0)
		if body.is_valid(): drag(1, rt + body.call(t) * 85.0)
		_g.touch._process(DT); _g._process(DT); t += DT; n += 1
		bal += _g.sim.balance; match_sum += _g.sim.lean_match
		if t > 0.8 and _g.sim.mode == BoardSim.Mode.RIDE: lo = minf(lo, _g.sim.height_frac()); hi = maxf(hi, _g.sim.height_frac())
	press(0, false, at)
	if body.is_valid(): press(1, false, rt)
	return {"used": hi - lo, "dist": _g.sim.distance, "secs": t, "balance": bal / maxi(n, 1), "match": match_sum / maxi(n, 1), "end": _g.sim.wipe_reason}
func ok(c: bool, n: String) -> void:
	print(("[PASS] " if c else "[FAIL] ") + n)
	if not c: fails += 1
func mk(id: String, z: float, tau: float, h: float, v: float) -> BoardSim:
	var w := Wave.new(); w.load_break(id)
	w.time = w._reef(w.t_break, z) + tau * sqrt(w.height_at(z) / 9.81)
	var b := BoardSim.new(w); b.start_riding(z, h, v); return b
func run(b: BoardSim, secs: float, ctl := Callable()) -> void:
	for i in int(secs / DT):
		b.wave.time += DT
		if ctl.is_valid(): ctl.call(b, i * DT)
		b.step(DT)
		if b.mode >= BoardSim.Mode.WIPEOUT: return
func catch_wave(id: String, size: float, tap: float) -> String:
	var l := Lineup.new(); l.start(id, size, 0.5, -0.3, 8, 5)
	var sp := l.takeoff_spot()
	var b := BoardSim.new(l.wave); b.sit(sp.y, sp.x - l.crest_x())
	var gone := false; var nx := 0.0
	for i in 60 * 30:
		l.advance(DT)
		if not gone and l.eta(l.crest_x() + b.pos.x) < 5.0: gone = b.go()
		if tap > 0.0 and i * DT > nx: b.stroke(true); nx = i * DT + tap
		if b.is_wave_carrying(): b.try_popup()
		b.step(DT)
		if gone and b.mode == BoardSim.Mode.WAIT: return "missed"
		if b.mode == BoardSim.Mode.RIDE and b.ride_time > 1.6: return "riding"
		if b.mode >= BoardSim.Mode.WIPEOUT: return b.wipe_reason + str(b.events)
	return "nothing"
func swing(weight: float) -> float:
	var b := mk("REEF", 20, -1.5, 0.5, 10.0)
	var lo := 999.0; var hi := -999.0
	for i in 60 * 5:
		b.wave.time += DT; b.weight = weight
		b.stick = Vector2(1.0 if fmod(i * DT, 1.8) >= 0.9 else -1.0, 0.25); b.step(DT)
		if b.mode >= BoardSim.Mode.WIPEOUT: break
		var line: Vector3 = (Vector3(0, 0, 1) - b.normal * b.normal.z).normalized()
		var a := rad_to_deg(b.fwd.signed_angle_to(line, b.normal))
		if b.mode == BoardSim.Mode.RIDE and i > 40: lo = minf(lo, a); hi = maxf(hi, a)
	return hi - lo
func _initialize() -> void:
	for id in Wave.BREAKS:
		for size in [0.7, 1.0, 1.3]:
			ok(catch_wave(id, size, 0.42) == "riding", "%s x%.1f: tapping a rhythm and standing up gets you riding" % [id, size])
		ok(catch_wave(id, 1.0, 0.0) == "missed", "%s: not paddling lets it roll under you" % id)
		var t := mk(id, 20, -1.0, 0.5, 7.0)
		run(t, 12.0)
		ok(t.wipe_reason == "LOST YOUR BALANCE" and t.ride_time > 1.5 and t.ride_time < 4.5, "%s: doing nothing drops you (%s after %.1f s)" % [id, t.wipe_reason, t.ride_time])
	# Carving: full stick has to swing the board hard, and pulling back must turn tighter, not weaker.
	var n0 := swing(0.0)
	var nb := swing(-1.0)
	ok(n0 > 105.0, "full-stick carving swings the nose %.0f degrees" % n0)
	ok(nb > n0 - 5.0, "loading the board does not weaken the turn (%.0f degrees)" % nb)
	var fwd3 := mk("REEF", 20, -1.0, 0.5, 9.0); run(fwd3, 8.0, func(s, t): s.weight = 1.0; s.stick = Vector2(sin(t * 3.0) * 0.4, 0.8))
	ok(fwd3.mode == BoardSim.Mode.RIDE, "full weight forward for 8 s does not nose dive")
	var pop := mk("REEF", 20, -1.2, 0.5, 9.0); run(pop, 0.6, func(s, _t): s.weight = -1.0; s.stick = Vector2(-1, 0.3))
	var v0 := pop.vel.length(); run(pop, 0.05, func(s, _t): s.weight = 0.0)
	ok(pop.vel.length() > v0 + 1.0, "letting go of a loaded turn pops you forward (+%.1f m/s)" % (pop.vel.length() - v0))
	# Sets keep coming, deterministically.
	var la := Lineup.new(); la.start("REEF", 1.0, 0.5, 0.0, 8, 77)
	var lz := Lineup.new(); lz.start("REEF", 1.0, 0.5, 0.0, 8, 77)
	var good := true
	for k in 40:
		la.next_wave(); lz.next_wave()
		good = good and la.waves[0].hash() == lz.waves[0].hash() and la.waves[1]["t"] > la.waves[0]["t"] + 10.0
	ok(good, "40 waves of sets: evenly spaced and the same every time for one seed")
	# Pumping has to beat coasting, or speed isn't earned.
	var coast := mk("REEF", 20, -1.2, 0.5, 7.0)
	var pump := mk("REEF", 20, -1.2, 0.5, 7.0)
	var sum := [0.0, 0.0]
	run(coast, 8.0, func(s, _t): sum[0] += s.ground_speed())
	var st := {"d": -1.0}
	run(pump, 8.0, func(s, _t):
		sum[1] += s.ground_speed()
		if s.height_frac() > 0.62: st.d = -1.0
		elif s.height_frac() < 0.28: st.d = 1.0
		s.weight = -1.0 if s.height_frac() < 0.42 and st.d < 0.0 else 0.0
		s.stick = Vector2(0.55 * st.d, 0.85))
	ok(sum[1] > sum[0] * 1.04, "pumping is faster than coasting (average %.1f vs %.1f m/s)" % [sum[1] / 480.0, sum[0] / 480.0])
	var fw := mk("REEF", 20, -1.2, 0.5, 7.0); run(fw, 3.0, func(s, _t): s.weight = 0.8)
	var bk := mk("REEF", 20, -1.2, 0.5, 7.0); run(bk, 3.0, func(s, _t): s.weight = -0.8)
	ok(fw.vel.z > bk.vel.z + 1.5, "weight forward is faster than weight back (%.1f vs %.1f)" % [fw.vel.z, bk.vel.z])
	var tube := mk("REEF", 145, -0.8, 0.4, 9.0)
	run(tube, 6.0, func(s, _t): RideControl.apply(s, Vector2(0.85, 0.0) if s.tau < 0.5 else Vector2(-0.5, -0.1)))
	ok(tube.tube_best > 1.0, "stalling on the hollow section gets you tubed (%.1f s)" % tube.tube_best)
	var air := mk("REEF", 20, -1.2, 0.45, 8.0)
	var seen := {"a": false}
	run(air, 5.0, func(s, t):
		if s.mode == BoardSim.Mode.AIR and t > 1.0: seen.a = true
		s.weight = -1.0 if seen.a and s.mode == BoardSim.Mode.AIR else 0.0
		s.stick = (Vector2.ZERO if s.mode == BoardSim.Mode.AIR else Vector2(sin(t * 5.0) * 0.4, 0.7)) if seen.a else (Vector2(-0.9, 0.5) if t < 0.7 else Vector2(0.95, 0.35)))
	ok(air.clean_airs >= 1, "loading for the landing counts as clean")
	ok(air.airs >= 1 and air.mode == BoardSim.Mode.RIDE, "bottom turn, off the lip, land it and keep riding")
	# Same inputs, same ride. Ghosts, dailies and leaderboards depend on this.
	var res := []
	for k in 2:
		var d := mk("REEF", 20, -1.2, 0.5, 7.0)
		run(d, 9.0, func(s, t): s.stick = Vector2(sin(t * 2.3), 0.6); s.weight = cos(t) * 0.6)
		res.append(d.pos)
	ok(res[0] == res[1], "deterministic")
	var src := FileAccess.get_file_as_string("res://shaders/wave_shape.gdshaderinc")
	ok("NQ = %d;" % Wave.NQ in src and "NT = %d;" % Wave.NT in src and "NJ = %d;" % Wave.NJ in src and "REEF_N = %d;" % Wave.REEF_N in src, "shader and physics agree on table sizes")


func _process(_d: float) -> bool:
	if _frame == 0:
		var sg := SmoothGuard.new()
		for i in 1200: sg.tick(1 / 110.0)
		ok(is_equal_approx(sg.scale, 1.0), "a fast phone draws at full sharpness")
		for i in 400: sg.tick(1 / 45.0)
		ok(sg.scale < 0.8 and sg.scale >= SmoothGuard.LOWEST, "a slow spell lowers the 3D sharpness (%.2f)" % sg.scale)
		var low := sg.scale
		for i in 20000: sg.tick(1 / 100.0)
		ok(low < 0.8 and sg.scale > 0.95, "it comes back when there's room (%.2f)" % sg.scale)
	if _frame == 0:
		# Daily challenge: same date, same wave; fair and different every day.
		var same := true; var names := {}; var rep := 0
		for k in 365:
			var d := Daily.make(Daily.FIRST_DAY + k)
			same = same and str(d) == str(Daily.make(Daily.FIRST_DAY + k))
			names[d.name + str(d.sections)] = 1
			if k > 0 and Daily.make(Daily.FIRST_DAY + k - 1).style == d.style: rep += 1
			if d.goals.size() != 3 or d.length < 100.0 or d.length > 480.0: same = false
		ok(same and names.size() == 365, "a year of daily waves: repeatable, all different")
		ok(rep < 25, "the same kind of wave rarely comes twice running (%d in a year)" % rep)
		ok(Daily.make(Daily.FIRST_DAY + 3).style == "heavy" and Daily.number(Daily.FIRST_DAY) == 1, "26 Dec 2026 is a big Saturday")
		var wx := {}
		for k in 3000: wx[Daily.weather(Daily.FIRST_DAY + k)] = wx.get(Daily.weather(Daily.FIRST_DAY + k), 0) + 1
		ok(absf(wx.storm / 3000.0 - 0.20) < 0.03, "about one day in five is a storm (%.0f%%)" % (wx.storm / 30.0))
		var lg := {100: {"goals": 1}, 101: {"goals": 4}, 102: {"goals": 0}}
		ok(Daily.streak(lg, 101) == 2 and Daily.streak(lg, 102) == 2 and Daily.streak(lg, 103) == 0, "streaks count days with a goal, and today isn't lost until it's over")
		var l1 := Lineup.new(); l1.start_daily(Daily.make(Daily.FIRST_DAY)); var h1 := l1.wave.height; var t1 := l1.wave.t_break[200]
		l1.skip_to_next(11.0); ok(l1.wave.height == h1 and l1.wave.t_break[200] == t1, "the daily wave is identical every try")
		var sc := RideScore.new(); var p1 := sc.feed(["turn", 1.5, 1.5, 0.5]); var p2 := sc.feed(["turn", 1.5, 1.5, 0.5]); var p3 := sc.feed(["turn", 1.5, 1.5, 0.9])
		ok(p2 < p1 and p3 > p2, "repeating a move scores less, variety scores more (%d, %d, %d)" % [p1, p2, p3])
	# The real game, driven by real touch events. Everything above can pass while the joystick is dead
	# (it was, for three releases), so nothing ships without this.
	_frame += 1
	if _frame > 100: return last_checks() if _frame == 103 else false
	if _frame > 6:
		print("[FAIL] script error in the touch tests"); quit(1); return true
	if _frame == 1:
		_g = load("res://main.tscn").instantiate(); root.add_child(_g)
		return false
	if _frame < 4: return false
	_g.set_process(false)
	ok(_g.touch.size.x > 100.0 and _g.touch.size.y > 100.0, "the touch layer covers the screen (%s)" % _g.touch.size)
	var updown := func(t): return Vector2(0, -1) if fmod(t, 1.4) >= 0.7 else Vector2(0, 1)
	var solo := thumb(10.0, updown)
	ok(solo.used > 0.7, "left thumb alone carves %.0f%% of the face" % (solo.used * 100))
	var both := thumb(10.0, updown, func(t): return updown.call(t) * 0.8)
	ok(both.used > 0.7, "both thumbs together carve %.0f%% of the face" % (both.used * 100))
	ok(both.balance > solo.balance + 0.1, "leaning with the turns keeps you steadier (balance %.2f vs %.2f)" % [both.balance, solo.balance])
	var anti := thumb(10.0, updown, func(t): return -updown.call(t))
	ok(anti.secs < 6.0 and anti.end == "LEANED THE WRONG WAY", "leaning against every turn drops you (%s after %.1f s)" % [anti.end, anti.secs])
	var left := thumb(2.0, func(t): return Vector2(-1, 0.2 * sin(t * 6.0)))
	var right := thumb(2.0, func(t): return Vector2(1, 0.2 * sin(t * 6.0)))
	ok(left.dist > right.dist + 4.0, "steering left races ahead, right slows down (%.0f m vs %.0f m in 2 s)" % [left.dist, right.dist])
	var wig := func(t): return Vector2(0, 0.45 * sin(t * 6.0))
	var ff := thumb(2.5, wig, func(_t): return Vector2(-1, 0))
	var bf := thumb(2.5, wig, func(_t): return Vector2(1, 0))
	ok(ff.dist > bf.dist + 3.0, "front foot is faster than back foot (%.0f m vs %.0f m in 2.5 s)" % [ff.dist, bf.dist])
	var none := thumb(12.0, func(_t): return Vector2.ZERO)
	ok(none.secs < 5.0, "no input: off the board after %.1f s" % none.secs)
	var frozen := thumb(20.0, func(_t): return Vector2(0, -0.5), func(_t): return Vector2(-0.5, 0))
	ok(frozen.secs < 8.0, "both thumbs frozen: off after %.1f s" % frozen.secs)
	# A button and the stick at the same time.
	_g._sit_at_peak(); _g.sim.go(); _g._guide(0.016)
	var pb: Control = _g.hud._btn["paddle"]
	press(0, true, Vector2(200, 450)); press(1, true, pb.get_global_rect().get_center())
	ok(_g._paddle_btn and _g.touch.holding(0), "one thumb steers while the other paddles")
	drag(1, pb.get_global_rect().get_center() + Vector2(-60, 0)); _g.tick()
	ok(_g.sim.weight > 0.5, "sliding forward on PADDLE puts your weight forward (%.2f)" % _g.sim.weight)
	# The thumb on STAND UP becomes the weight stick without lifting.
	press(1, false, Vector2.ZERO); _g.sim.start_riding(30.0, 0.5, 8.0); _g.touch._zone_touch[1] = (func(_o): pass); _g.touch._zone_from[1] = Vector2(1100, 500); _g._guide(DT)
	drag(1, Vector2(1100, 500)); drag(1, Vector2(1100, 430))
	ok(_g.touch.weigh.y > 0.5, "the STAND UP thumb carries on as the weight stick")
	# The balance bar, by thumb. Held in the tube spot so only the bar decides.
	var held := {}
	for kind in ["none", "good", "wrong"]:
		_g.hud.show_menu(false); _g.start_session(_g.hud.picks); _g.lineup.start("REEF", 1.0, 0.5, -0.3, 8, 5); _g._sit_at_peak()
		_g.sim.start_riding(60.0, 0.9, 8.0); _g._guide(DT); press(1, true, Vector2(1000, 450)); var secs := 0.0; var shown := false
		while _g.sim.mode == BoardSim.Mode.RIDE and secs < 7.0:
			var x := 0.0 if kind == "none" else clampf(-(_g.sim.tip * 1.5 + _g.sim._tip_v * 0.5), -1, 1) * (1.0 if kind == "good" else -1.0)
			if int(secs / DT) % 12 == 0: drag(1, Vector2(1000 + x * 80.0, 450))
			RideControl.apply(_g.sim, Vector2(0, 0.3), _g.touch.weigh); _g.sim._peak_t = 1.0; _g.sim._update_tip(DT, 5.0); _g._guide(DT); secs += DT
			shown = shown or _g.touch.tip_a > 0.9
		held[kind] = secs; press(1, false, Vector2(1000, 450))
		if kind == "good": ok(shown, "the balance bar shows")
	ok(held.good > held.none + 2.0 and held.none < 5.0 and held.wrong < held.none, "right thumb holds the bar (%.1f s; no thumb %.1f s; wrong way %.1f s)" % [held.good, held.none, held.wrong])
	# Slow motion: the same half second of real time moves the wave 1.5 times less in the air.
	_g.sim.start_riding(60.0, 0.6, 9.0); _g.sim.mode = BoardSim.Mode.AIR; _g.sim._real_air = true; _g.sim.pos += Vector3(6, 6, 0); _g.sim.vel = Vector3(0, 6, 8); _g._slow = 1.0 / _g.SLOW_MO; _g._acc = 0.0
	var w0: float = _g.lineup.wave.time
	for i in 30: _g._process(DT)
	ok(absf((_g.lineup.wave.time - w0) - 0.5 / 1.5) < 0.04, "jumps run 1.5 times slower (%.2f s of ride in 0.50 s)" % (_g.lineup.wave.time - w0))
	# Daily, from the menu to the result, by touch.
	var keep: String = FileAccess.get_file_as_string(_g.SAVE)
	_g.daily_log = {}; _g.hud.show_menu(true); _g._new_day(Daily.today())
	tap(_g.hud._daily_btn); ok(_g.hud._daily.visible, "DAILY WAVE opens today's wave")
	var gos: Array = _g.hud._daily.find_children("*", "Button", true, false).filter(func(x): return x.text == "PADDLE OUT")
	tap(gos[0]); ok(_g.on_daily and _g.playing and not _g.hud.in_menu() and _g.lineup.break_id == Daily.ID, "PADDLE OUT starts it")
	_g.sim.go(); press(1, false, Vector2.ZERO)
	for i in 90:
		if i % 25 == 0: _g.sim.stroke(true)
		_g._process(DT)
	ok(_g.rider._wake_mi.visible and _g.rider._wake_n > 15, "paddling leaves a wake (%d marks)" % _g.rider._wake_n)
	_g.sim.start_riding(20.0, 0.5, 9.0); _g.rider.clear_wake(); _g._guide(DT); press(0, true, Vector2(200, 450)); var seen_score := false; var seen_mirror := false; var _path: Array[Vector3] = []
	for i in 240:
		drag(0, Vector2(200, 450) + updown.call(i * DT) * 85.0); _g.touch._process(DT); _g._process(DT); _path.append(_g.sim.pos)
		seen_mirror = seen_mirror or (_g.mirror._on and _g.sim.mode == BoardSim.Mode.RIDE)
		seen_score = seen_score or (_g.score.total() > 60 and _g.hud._score.visible)
	ok(_g.rider._wake_n > 25, "riding leaves a wake (%d marks)" % _g.rider._wake_n)
	var near_line := 0; var marks := 0; var gaps := 0; var r_ = _g.rider
	for i in range(1, r_._wake_n):
		var a: Vector4 = r_._wa[i]
		if a.z > 2.5: break
		marks += 1
		if a.w <= 0.0: gaps += 1
		var at: Vector3 = _g.lineup.wave.point(a.x, a.y); var best_d := 99.0
		for q: Vector3 in _path: best_d = minf(best_d, q.distance_to(at))
		if best_d < 3.2: near_line += 1
	ok(marks > 25 and near_line > marks * 0.8, "the wake follows the line you rode (%d of %d marks)" % [near_line, marks])
	ok(r_._wa[0].w <= 0.0 or _g.lineup.wave.point(r_._wa[0].x, r_._wa[0].y).distance_to(_g.sim.pos) < 1.4, "the wake starts at the board")
	ok(gaps < marks * 0.35, "small skips don't cut the wake (%d gaps)" % gaps)
	ok(seen_mirror, "the surfer is mirrored in the water while riding")
	ok(seen_score, "the score climbs while you ride (%d)" % _g.score.total())
	press(0, false, Vector2(200, 450)); _g.sim.wipe("TEST")
	for i in 130: _g._process(DT)
	ok(_g.hud._summary.visible and int(_g.daily_log[Daily.today()]["tries"]) == 1, "the result is shown and saved")
	_h0 = _g.lineup.wave.height; _keep = keep; _frame = 100
	return false
## A frame later, when the result card has been laid out.
func last_checks() -> bool:
	tap(_g.hud._again); ok(_g.sim.mode == BoardSim.Mode.WAIT and _g.on_daily and _g.lineup.wave.height == _h0, "SAME WAVE AGAIN gives the same wave")
	_g._save(); _g.daily_log = {}; _g._load(); ok(_g.daily_log.has(Daily.today()), "the daily record survives a restart")
	if _keep != "": FileAccess.open(_g.SAVE, FileAccess.WRITE).store_string(_keep)
	else: DirAccess.remove_absolute(ProjectSettings.globalize_path(_g.SAVE))
	print("%d failure(s)" % fails)
	quit(1 if fails > 0 else 0)
	return true

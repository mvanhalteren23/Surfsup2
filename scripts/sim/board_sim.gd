class_name BoardSim
extends RefCounted
## Surfer + board as a real body pushed around by real forces: gravity, buoyancy/planing lift, drag along
## the board and side force from rail and fins. Nothing sets the speed directly. Trim speed, pumping,
## stalling, drops and airs all come out of the balance of these forces.
##
## Runs in the wave frame (see Wave). No randomness: same wave + same inputs = same ride.

enum Mode { WAIT, PRONE, RIDE, AIR, WIPEOUT, DONE }

const G := 9.81
const SUBSTEPS := 4
const RHO_HALF := 500.0

# --- tunables (the ones worth exposing are in the in-game TUNE panel) ---
var mass := 80.0
## Drag area of a planing board, trimmed flat (m^2).
var drag_area := 0.0052
## Side force per (m/s)^2 of flow across the fins and rail.
var fin_k := 95.0
## Most side force the rail can hold, in g. Past this the tail slides.
var grip_g := 3.0
## Tightest turn radius (m) weight back, and with weight forward.
var radius_back := 2.0
var radius_fwd := 5.2
## 0 = raw simulation, 1 = full help with trim, turns and landings.
var assist := 0.7
var paddle_force := 125.0
## Leg drive while the rail is loaded, m/s^2 per g of side load. This is what pumping is.
var drive := 3.2
## Speed (m/s) you get from letting go of a full load at the right moment.
var pop_power := 3.2

# --- inputs, set each tick ---
## x: + = up the face, - = down the face. y: + = down the line, - = back toward the curl.
var stick := Vector2.ZERO
## + = lean in and drive for speed. - = crouch over the tail: tightens turns and loads the board like a
## spring. Let go and it pops. Held while going straight, it stalls you (that's how you wait for the tube).
var weight := 0.0
## Which rail you stand on: + = into the wave, - = out toward the beach. Leaning with a turn makes it
## tighter, faster and steadier. Leaning against it tips you off.
var lean := 0.0
## Right thumb left/right, for the balance bar.
var tip_in := 0.0
var paddling := false

# --- state ---
var wave: Wave
var mode: Mode = Mode.WAIT
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var fwd := Vector3(1, 0, 0)
var normal := Vector3.UP
var q := 60.0
var gap := 0.0
var bank := 0.0
var yaw_rate := 0.0
var load_g := 1.0
var side_g := 0.0
var sliding := false
var speed_water := 0.0
var tau := -10.0
var foam := 0.0
var foam_meter := 0.0
var crouch := 0.3
var in_tube := false
var popup_t := 0.0
var wipe_reason := ""
var mode_time := 0.0
var air_spin := 0.0
## 0..1 how loaded the spring is, and what the last pop gave.
var charge := 0.0
## 0..1 how well you're paddling. Has to be up when the wave lifts you, or it rolls under.
var paddle_power := 0.0
## Paddling around while sitting: speed over the reef, x toward the beach, y down the line.
var drift := Vector2.ZERO
## > 0 while being rolled by a broken wave.
var tumble := 0.0
## > 0 just after the lip clipped you. A second hit in that time takes you out.
var clip_t := 0.0
## 1 = solid on your feet, 0 = you're off. Standing still loses it, and so does leaning the wrong way.
var balance := 1.0
## Where the turn wants your weight (-1..1, like `lean`), and how well you're matching it (-1..1).
var lean_want := 0.0
var lean_match := 0.0

## The balance bar. In the tube, and once you're perched on the peak, you teeter: -1 and 1 are off, 0 is
## solid. It starts gentle and gets harder the longer you stay (tip_t seconds so far).
var tip := 0.0
var tip_on := false
var tip_t := 0.0
## 0..1, how hard a storm gust is shoving right now.
var gust := 0.0

# --- ride log ---
var ride_time := 0.0
var top_speed := 0.0
var tube_time := 0.0
var tube_best := 0.0
var air_best := 0.0
var airs := 0
var clean_airs := 0
var turns := 0
var distance := 0.0
## [name, value] events for the HUD, sounds and haptics. The view drains this.
var events: Array = []

var _air_t := 0.0
var _tube_run := 0.0
var _turn_dir := 0
var _turn_arc := 0.0
var _turn_peak := 0.0
var _gap_prev := 0.0
var _slow_t := 0.0
var _real_air := false
var _load_t := 0.0
var _stroke_t := 1.0
var _dive_t := 0.0
var _still_ref := Vector4.ZERO
var _still_t := 0.0
var _spin_armed := false
var _tip_v := 0.0
var _tip_seed := 0.0
var _peak_t := 0.0
var _peak_run := 0.0


func _init(w: Wave) -> void:
	wave = w


## Sitting on the board out the back, facing the horizon.
func sit(z: float, x: float) -> void:
	_reset_log()
	mode = Mode.WAIT
	mode_time = 0.0
	pos = Vector3(x, 0, z)
	q = wave.find_q(pos)
	_float()
	drift = Vector2.ZERO
	vel = Vector3(-wave.speed, 0, 0)
	fwd = Vector3(-1, 0, 0)
	paddle_power = 0.0
	tumble = 0.0


## The next wave takes over as the frame of reference.
func change_wave(w: Wave, new_x: float) -> void:
	wave = w
	pos.x = new_x
	q = wave.find_q(pos)
	_float()
	_gap_prev = 0.0


## Spin round and start paddling for this wave.
func go() -> bool:
	if mode != Mode.WAIT or tumble > 0.0:
		return false
	mode = Mode.PRONE
	mode_time = 0.0
	paddle_power = 0.0
	vel = Vector3(drift.x - wave.speed, 0, drift.y)
	events.append(["go"])
	return true


func back_to_sitting() -> void:
	mode = Mode.WAIT
	mode_time = 0.0
	drift = Vector2(vel.x + wave.speed, vel.z).limit_length(2.0)


## One arm stroke. Tapping a steady rhythm beats just holding the button.
func stroke(tapped: bool) -> void:
	if mode != Mode.PRONE or _stroke_t < 0.16:
		return
	var good := smoothstep(0.16, 0.34, _stroke_t)
	_stroke_t = 0.0
	paddle_power = minf(1.0, paddle_power + (0.21 if tapped else 0.15) * good)
	# Arms top out at about 3.5 m/s over the reef; the wave has to do the rest.
	var over_reef := vel.x + wave.speed
	# Chest forward planes sooner.
	vel += fwd * minf(0.9 * good, maxf(0.0, 3.6 + 0.5 * weight - over_reef))
	events.append(["stroke", good])


func dive() -> void:
	if mode == Mode.WAIT and _dive_t <= 0.0:
		_dive_t = 1.3
		events.append(["dive"])


func is_diving() -> bool:
	return _dive_t > 0.0


## Drop straight into a ride (tests, tuning, camera work).
func start_riding(z: float, height_frac: float, line_speed: float) -> void:
	_reset_log()
	mode = Mode.RIDE
	mode_time = 1.0
	popup_t = 1.0
	var best := 40.0
	var h := wave.height_at(z)
	for i in range(Wave.Q_CREST, Wave.Q_TROUGH + 1):
		if wave.point(z, i).y <= h * height_frac:
			best = i
			break
	q = best
	pos = wave.point(z, q)
	vel = Vector3(0, 0, line_speed)
	_surface()
	var w := _flow()
	fwd = (vel - w)
	fwd = (fwd - normal * fwd.dot(normal)).normalized()


func _reset_log() -> void:
	events.clear()
	ride_time = 0.0
	top_speed = 0.0
	tube_time = 0.0
	tube_best = 0.0
	air_best = 0.0
	airs = 0
	clean_airs = 0
	clip_t = 0.0
	balance = 1.0
	_still_ref = Vector4.ZERO
	lean = 0.0
	lean_want = 0.0
	lean_match = 0.0
	_still_t = 0.0
	tip = 0.0
	tip_on = false
	tip_t = 0.0
	tip_in = 0.0
	gust = 0.0
	_tip_v = 0.0
	_peak_t = 0.0
	_peak_run = 0.0
	turns = 0
	distance = 0.0
	foam_meter = 0.0
	bank = 0.0
	yaw_rate = 0.0
	popup_t = 0.0
	wipe_reason = ""
	in_tube = false
	_tube_run = 0.0
	_turn_dir = 0
	_turn_arc = 0.0
	_slow_t = 0.0
	air_spin = 0.0
	charge = 0.0
	_load_t = 0.0
	gap = 0.0
	_gap_prev = 0.0


func try_popup() -> bool:
	if mode != Mode.PRONE:
		return false
	# Nose heavy on a steep drop: you stand up already tipping.
	balance = clampf(1.0 - 0.7 * maxf(weight, 0.0) * smoothstep(0.15, 0.6, steepness()), 0.3, 1.0)
	mode = Mode.RIDE
	mode_time = 0.0
	popup_t = 0.0
	# Standing up before the wave is carrying you just sinks the board.
	if not is_wave_carrying():
		events.append(["early_stand", 0.0])
	else:
		events.append(["popup", clampf(steepness() / 0.7, 0.0, 1.0)])
	return true


## True once the wave is pushing the board along at about its own speed.
func is_wave_carrying() -> bool:
	return mode == Mode.PRONE and vel.x > -2.2 and height_frac() > 0.22 and tau < Wave.TAU_LAND and pos.x > 0.0


func steepness() -> float:
	return clampf(1.0 - normal.y, 0.0, 1.0)


func height_frac() -> float:
	return pos.y / maxf(0.1, wave.height_at(pos.z))


## Speed over the reef, which is what a GPS watch would show.
func ground_speed() -> float:
	return (vel + Vector3(wave.speed, 0, 0)).length()


func step(dt: float) -> void:
	mode_time += dt
	_stroke_t += dt
	if mode == Mode.WAIT:
		_step_sit(dt)
		return
	if mode == Mode.PRONE:
		_paddle(dt)
	if mode == Mode.WIPEOUT:
		_step_wipeout(dt)
		return
	if mode == Mode.DONE:
		return
	var h := dt / SUBSTEPS
	for i in SUBSTEPS:
		_substep(h)
		if mode == Mode.WIPEOUT or mode == Mode.DONE:
			return
	_after_step(dt)


## Sit on the surface. Past the end of the wave's own table the sea is flat.
func _float() -> void:
	if pos.x > wave.height_at(pos.z) * (Wave.FLAT - 1.0):
		q = Wave.NQ - 1.5
		pos.y = wave.chop_at(pos.x, 0.0, pos.z)
	else:
		q = wave.closest_q(pos, q)
		pos = wave.point(pos.z, q)


func _step_sit(dt: float) -> void:
	_dive_t = maxf(0.0, _dive_t - dt)
	var want := stick * 3.4 # already in world directions while sitting
	drift = drift.lerp(want, 1.0 - exp(-1.8 * dt))
	_surface()
	# A broken wave in the face: duck under it or get washed in.
	if tumble <= 0.0 and foam > 0.3 and pos.x < wave.height_at(pos.z) * 2.4 and pos.x > 0.0 and _dive_t <= 0.0:
		tumble = 1.7
		events.append(["washed"])
	if tumble > 0.0:
		tumble -= dt
		drift.x = lerpf(drift.x, 8.0, 1.0 - exp(-3.0 * dt))
		fwd = fwd.rotated(Vector3.UP, 4.0 * dt)
	else:
		var look := Vector3(-1, 0, 0)
		if drift.length() > 0.8:
			look = Vector3(drift.x, 0, drift.y).normalized()
		var err := Vector3(fwd.x, 0, fwd.z).normalized().signed_angle_to(look, Vector3.UP)
		fwd = Vector3(fwd.x, 0, fwd.z).normalized().rotated(Vector3.UP, clampf(err, -2.4 * dt, 2.4 * dt))
	pos.x += (drift.x - wave.speed) * dt
	pos.z += drift.y * dt
	_float()
	pos -= Vector3.UP * (0.9 * sin(PI * clampf(_dive_t / 1.3, 0, 1)))
	_surface()
	fwd = (fwd - normal * fwd.dot(normal)).normalized()
	vel = Vector3(drift.x - wave.speed, 0, drift.y)
	crouch = 1.0


func _paddle(dt: float) -> void:
	if paddling and _stroke_t > 0.46:
		stroke(false)
	paddle_power = maxf(0.0, paddle_power - dt * 0.20)
	# A little current that eases you toward the right spot for the wave you chose.
	var ideal := wave.takeoff_x(pos.z) - (wave.break_x() + wave.speed * wave.time)
	if pos.x > wave.height * 2.5:
		pos.x += clampf(ideal - pos.x, -2.6, 2.6) * assist * dt


func _surface() -> Vector3:
	q = wave.closest_q(pos, q)
	var p := wave.point(pos.z, q)
	var a := wave.point(pos.z, q - 0.6)
	var b := wave.point(pos.z, q + 0.6)
	var tz := wave.point(pos.z + 0.25, q) - wave.point(pos.z - 0.25, q)
	var n := tz.cross(b - a).normalized() # +z x +x = +y on flat water
	if n.length_squared() < 0.5:
		n = Vector3.UP
	normal = n
	gap = (pos - p).dot(n)
	tau = wave.tau_at(pos.z)
	foam = Wave.foam_from_tau(tau) * smoothstep(5.0, 2.2, pos.x / wave.height_at(pos.z))
	return p


## Water velocity where the board is.
func _flow() -> Vector3:
	var a := wave.point(pos.z, q - 0.6)
	var b := wave.point(pos.z, q + 0.6)
	return (a - b).normalized() * wave.flow_speed(pos.y, foam)


func _substep(dt: float) -> void:
	_surface()
	var prone := mode == Mode.PRONE
	var acc := Vector3(0, -G, 0)
	# The gap closes with the water's own motion too, so measure its real rate.
	var gap_rate := clampf((gap - _gap_prev) / dt, -14.0, 14.0)
	_gap_prev = gap

	if gap > 0.10 and not prone and mode != Mode.AIR and gap_rate > 0.4:
		_launch()
	if mode == Mode.AIR:
		if gap <= 0.0 and _air_t > 0.05:
			_land(gap_rate)
			if mode == Mode.WIPEOUT:
				return
		else:
			_step_air(dt)
			vel += acc * dt
			pos += vel * dt
			return

	var w := _flow()
	var rel := vel - w
	rel -= normal * rel.dot(normal)
	var spd := rel.length()
	speed_water = spd

	# Planing lift / buoyancy: a stiff, well damped cushion that can push but never pull.
	var lift := 0.0
	if gap < 0.0:
		lift = clampf(-gap * 640.0 - gap_rate * 42.0, 0.0, 6.0 * G)
	acc += normal * lift
	load_g = lerpf(load_g, lift / G, minf(1.0, 30.0 * dt))

	fwd = (fwd - normal * fwd.dot(normal)).normalized()
	var side := fwd.cross(normal)
	var vf := rel.dot(fwd)
	var vs := rel.dot(side)

	# Rail and fins resist sideways flow until they let go.
	var k := fin_k * (0.35 if prone else 1.0) / mass
	var side_acc := -k * spd * vs
	var cap := grip_g * G * clampf(0.55 + 0.45 * load_g, 0.4, 1.6) * lerpf(1.0, 0.55, foam) * (1.0 + 0.22 * maxf(lean_match, 0.0))
	sliding = absf(side_acc) > cap and spd > 3.0
	side_acc = clampf(side_acc, -cap, cap)
	side_acc = clampf(side_acc, -absf(vs) / dt, absf(vs) / dt)
	acc += side * side_acc
	side_g = lerpf(side_g, side_acc / G, minf(1.0, 25.0 * dt))

	# Drag. Weight back sinks the tail and brakes; below planing speed the board ploughs.
	var area := drag_area
	if prone:
		area *= 1.5 * (1.0 - 0.3 * weight)
	elif weight > 0.0:
		area *= 1.0 - 0.45 * weight
	else:
		# Crouching into a turn is free. Sitting on the tail in a straight line is a brake.
		area *= 1.0 + 12 * weight * weight * (1.0 - smoothstep(0.2, 0.6, maxf(absf(bank), absf(stick.x)))) * smoothstep(0.12, 0.5, _load_t)
	area *= 1.0 + 2.6 * smoothstep(4.2, 1.6, spd)
	area *= 1.0 + 1.6 * foam
	var drag := RHO_HALF * area * spd * spd / mass + absf(side_acc) * 0.055
	if spd > 0.01:
		acc -= rel / spd * minf(drag, spd / dt)
	if prone:
		# The wave takes hold of a board that is already moving, and slides under one that isn't.
		var lift_on := smoothstep(0.16, 0.50, height_frac()) * (1.0 - smoothstep(0.90, 1.0, height_frac()))
		if pos.x > 0.0 and vel.x < 2.5:
			acc.x += (3.0 + 9.0 * assist) * lift_on * smoothstep(0.30, 0.75, paddle_power + 0.15 * weight)
	elif not prone and spd > 3.0:
		# Pushing through a loaded rail turns leg strength into speed: good turns pay, coasting doesn't.
		acc += fwd * drive * clampf(absf(side_g) - 0.75, 0.0, 1.6) * (1.0 + 0.5 * lean_match)
		# The pocket carries you along with it when a big turn leaves you a little deep.
		acc.z += 3.0 * assist * smoothstep(-0.9, 0.4, tau) * smoothstep(wave.peel_at(pos.z) + 1.0, wave.peel_at(pos.z) - 4.0, vel.z) * (1.0 - foam) * (0.25 if weight < -0.3 and absf(stick.x) < 0.3 else 1.0)
		# Coming out of a cutback: legs drive you back the way you want to go.
		if stick.y > 0.2 and stick.length() > 0.1:
			acc.z += 3.0 * assist * stick.y * smoothstep(4.0, 0.0, vel.z) * (1.0 - 0.6 * foam)
		acc += fwd * 1.6 * maxf(weight, 0.0) * smoothstep(0.05, 0.3, height_frac())

	if not prone and gust > 0.0:
		acc.x += gust * 2.4 * (1.0 if wave.wind >= 0.0 else -1.0)
	acc += _crest_save(w.normalized())
	_steer(dt, w, spd, vf, prone)
	vel += acc * dt
	pos += vel * dt


## The rider: turns "I want to go that way" into rail pressure. The board only turns as fast as its
## speed and the weight on the tail allow.
## Forgiveness at the top: a rider stalling on the crest gets a nudge back down the face.
func _crest_save(up_face: Vector3) -> Vector3:
	var h := wave.height_at(pos.z)
	if mode != Mode.RIDE or height_frac() < 0.74 or pos.x < -0.6 * h or weight > 0.85:
		return Vector3.ZERO
	if pos.y + vel.y * absf(vel.y) / (2.0 * G) > h * 1.12:
		return Vector3.ZERO
	return -up_face * 22.0 * assist * smoothstep(0.74, 0.96, height_frac())


func _steer(dt: float, w: Vector3, spd: float, vf: float, prone: bool) -> void:
	var line := (Vector3(0, 0, 1) - normal * normal.z).normalized()
	var up_face := line.cross(normal).normalized() # toward the crest
	if up_face.dot(-w) > 0.0:
		up_face = -up_face
	var target: Vector3
	if prone:
		target = Vector3(1.0, 0, 0.15 + stick.y * 0.5 - stick.x * 0.3)
	else:
		var mag := clampf(stick.length(), 0.0, 1.0)
		# Hands off: hold a clean line at mid-face.
		# (a lower one under the lip, where there is room to stand).
		var hf := height_frac()
		var line_h := lerpf(0.46, 0.27, smoothstep(-0.35, 0.5, tau))
		var climb := clampf((line_h - hf) * 2.2 - vel.y * 0.22, -0.7, 0.7) * assist
		var want := line + up_face * climb
		if mag > 0.05:
			var ang := atan2(stick.x, stick.y)
			var asked := line * cos(ang) + up_face * sin(ang)
			# Too slow to fly off the top? Bend the climb into a turn instead of drifting over the back.
			var rise := vel.y * vel.y / (2.0 * G) + hf * wave.height_at(pos.z)
			if hf > 0.70 and rise < wave.height_at(pos.z) * 1.12:
				var over := clampf(smoothstep(0.70, 0.92, hf) * assist * 1.3, 0.0, 1.0)
				asked = asked.lerp(line - up_face * 0.75, over)
			want = want.lerp(asked, smoothstep(0.05, 0.45, mag))
		want = want.normalized()
		# The water streams up the face, so a board holding a level line points a little down it.
		var v_along := maxf(vel.length(), 5.0)
		# Climbing, ignore it and point the board where the stick says. Dropping, lean into it, or the
		# flow carries you up while you're asking to go down.
		var push := smoothstep(0.2, 0.8, mag)
		var comp := lerpf(0.72, lerpf(0.95, 0.20, smoothstep(-0.25, 0.25, stick.x)), push)
		target = want * v_along - w * comp
	target = (target - normal * target.dot(normal)).normalized()
	var err := fwd.signed_angle_to(target, normal)
	if absf(err) > 2.7 and not prone:
		# Straight back: go round over the top of the turn from low, or down and under from high.
		var go_up := height_frac() < 0.62
		var s := signf(fwd.signed_angle_to(up_face, normal))
		err = absf(err) * (s if go_up else -s)

	var tail := clampf(0.5 - weight * 0.5, 0.0, 1.0)
	var radius := lerpf(radius_fwd, radius_back, tail)
	if prone:
		radius = 1.0
	var max_rate := clampf(maxf(vf, 3.5) / radius, 0.0, 7.0)
	if not prone:
		# Climbing turns are negative bank. Weight on that rail helps it bite; on the other one it washes out.
		lean_want = lerpf(lean_want, clampf(-bank * 1.2, -1.0, 1.0), minf(1.0, 14.0 * dt))
		lean_match = clampf(lean * lean_want * 1.3, -1.0, 1.0)
		max_rate *= (1.0 + (0.34 if lean_match > 0.0 else 0.30) * lean_match) * lerpf(0.8, 1.0, smoothstep(0.0, 0.6, balance))
	var want_bank := clampf(err * 3.4 - yaw_rate * 0.08 - (0.0 if prone else lean * 0.30), -1.0, 1.0)
	bank = move_toward(bank, want_bank, 13.0 * dt)
	yaw_rate = bank * max_rate
	fwd = fwd.rotated(normal, yaw_rate * dt)


func _launch() -> void:
	mode = Mode.AIR
	mode_time = 0.0
	_air_t = 0.0
	air_spin = 0.0
	_real_air = false
	_spin_armed = false
	if vel.y > 1.4 and height_frac() > 0.7:
		# The lip soaks up most of the climb. A big air takes a big run-up.
		vel.y = minf(vel.y * 0.58, 5.3)
		# The pitching lip kicks the board out in front of the wave, so the arc comes down on the face.
		var hang := 2.0 * vel.y / G + 0.25
		var land_x := wave.height_at(pos.z) * 0.42
		vel.x = lerpf(vel.x, clampf((land_x - pos.x) / hang, -1.5, 3.0), clampf(assist * 1.3, 0.0, 1.0))
		events.append(["launch", vel.y])
		_real_air = true


func _step_air(dt: float) -> void:
	_air_t += dt
	# The stick is usually still held from the turn that launched you. It only spins you once it has
	# been let go and pushed again.
	if absf(stick.x) < 0.25:
		_spin_armed = true
	var spin := -stick.x * 7.5
	if absf(stick.x) < 0.25 or not _spin_armed:
		spin = 0.0
		# Hands off: nose swings round to where you're going so you can land it.
		var w := _flow()
		var travel := vel - w * 0.6
		travel.y = 0.0
		var flat_f := Vector3(fwd.x, 0, fwd.z)
		if travel.length() > 1.0 and flat_f.length() > 0.1:
			spin = clampf(flat_f.signed_angle_to(travel, Vector3.UP) * 7.0, -5.0, 5.0) * assist
	yaw_rate = lerpf(yaw_rate, spin, minf(1.0, 9.0 * dt))
	fwd = fwd.rotated(Vector3.UP, yaw_rate * dt).normalized()
	air_spin += yaw_rate * dt
	# Nose follows the arc.
	var pitch_target := clampf(vel.y * 0.09, -0.75, 0.6)
	fwd = (Vector3(fwd.x, 0, fwd.z).normalized() + Vector3.UP * lerpf(fwd.y, pitch_target, minf(1.0, 6.0 * dt))).normalized()
	bank = lerpf(bank, 0.0, 4.0 * dt)
	load_g = 0.0
	side_g = 0.0
	speed_water = vel.length()
	air_best = maxf(air_best, gap)


func _land(gap_rate: float) -> void:
	var rel := vel - _flow()
	rel -= normal * rel.dot(normal)
	var f := (fwd - normal * fwd.dot(normal)).normalized()
	var off := absf(f.angle_to(rel)) if rel.length() > 1.5 else 0.0
	var hard := -gap_rate
	var big := _air_t > 0.30
	if big and (off > lerpf(0.6, 1.25, assist) or hard > lerpf(7.5, 12.5, assist)):
		wipe("SIDEWAYS LANDING" if off > lerpf(0.6, 1.25, assist) else "LANDED TOO FLAT")
		return
	# Knees bent (thumb pulled down to LOAD) soaks up the landing and keeps your speed. Stiff legs cost
	# you, and a stiff landing from high up throws you off.
	var soft := weight < -0.3
	if big and not soft and hard > lerpf(6.0, 10.5, assist):
		wipe("STIFF LANDING")
		return
	if big and _real_air:
		airs += 1
		if soft:
			clean_airs += 1
		events.append(["air", _air_t, absf(rad_to_deg(air_spin)), soft])
	mode = Mode.RIDE
	mode_time = 1.0
	fwd = f
	# Knees soak up part of the hit.
	vel -= normal * minf(0.0, vel.dot(normal)) * 0.35 * assist
	if big and not soft:
		vel *= lerpf(0.66, 0.80, assist)


func _after_step(dt: float) -> void:
	var h := wave.height_at(pos.z)
	if mode == Mode.PRONE:
		crouch = 1.0
		# The wave went under you.
		if pos.x < -h * 0.8:
			events.append(["missed"])
			back_to_sitting()
		elif tau > Wave.TAU_LAND and pos.x < h * 2.2:
			wipe("CAUGHT BY THE LIP")
		return

	popup_t = minf(1.0, popup_t + dt / 0.6)
	_update_charge(dt)
	_update_balance(dt)
	if mode == Mode.WIPEOUT:
		return
	ride_time += dt
	distance += vel.z * dt
	top_speed = maxf(top_speed, ground_speed())

	in_tube = mode == Mode.RIDE and wave.in_tube(pos)
	if in_tube:
		tube_time += dt
		_tube_run += dt
		tube_best = maxf(tube_best, _tube_run)
	elif _tube_run > 0.0:
		if _tube_run > 0.35 and foam < 0.3:
			events.append(["tube", _tube_run])
		_tube_run = 0.0

	_update_tip(dt, h)
	if mode == Mode.WIPEOUT:
		return

	var want_crouch := clampf(0.22 + 0.25 * maxf(0.0, load_g - 1.0) + 0.25 * absf(bank) + 0.55 * maxf(-weight, 0.0) + 0.2 * maxf(weight, 0.0), 0.0, 0.95)
	if in_tube or (tau > 0.0 and pos.x < h * 1.6):
		want_crouch = 1.0
	if mode == Mode.AIR:
		want_crouch = 0.8
	crouch = lerpf(crouch, want_crouch, minf(1.0, 9.0 * dt))

	_track_turns(dt)
	clip_t = maxf(0.0, clip_t - dt)
	if mode == Mode.RIDE and clip_t < 1.9:
		_check_lip(h)
	if mode == Mode.WIPEOUT:
		return

	# Whitewater: you can outrun it, but it soaks up your balance.
	if foam > 0.25 and mode == Mode.RIDE:
		foam_meter += dt * foam * lerpf(1.6, 0.8, assist)
		if foam_meter >= 1.0:
			wipe("SWALLOWED BY THE WHITEWATER")
			return
	else:
		foam_meter = maxf(0.0, foam_meter - dt * 0.8)

	# Pearling: nose buried at the bottom of a steep drop with your weight forward.
	if assist < 0.35 and mode == Mode.RIDE and weight > 0.55 and load_g > 2.4 and fwd.y < -0.30 and height_frac() < 0.4:
		wipe("NOSE DIVE")
		return

	# The ride is over when the wave leaves you behind.
	if pos.x < -h * 0.9 and mode == Mode.RIDE:
		_finish("kicked_out")
		return
	if speed_water < 3.0 and mode == Mode.RIDE:
		_slow_t += dt
	else:
		_slow_t = 0.0
	if _slow_t > 1.6 or pos.x > h * (Wave.FLAT - 1.5):
		_finish("faded")
	elif pos.z > wave.ride_length + 35.0:
		_finish("channel")


## Surfing is constant correction. Let go of both sticks, or freeze them in one place, and you start to
## wobble and then fall. Any real movement of the stick steadies you again.
func _update_balance(dt: float) -> void:
	var g := wave.gust_now()
	if g > 0.45 and gust <= 0.45 and mode == Mode.RIDE:
		events.append(["gust", g])
	gust = g
	if mode != Mode.RIDE or popup_t < 1.0:
		return
	if tip_on:
		# The bar is in charge up here.
		balance = minf(1.0, balance + 0.3 * dt)
		_still_t = 0.0
		return
	var now := Vector4(stick.x, stick.y, lean, weight)
	if now.distance_to(_still_ref) > 0.35:
		_still_ref = now
		_still_t = 0.0
	_still_t += dt
	var hands_off := now.length() < 0.1
	var grace := 0.5 if hands_off else (3.0 if in_tube else 1.8)
	if _still_t < grace:
		# A hard turn pulls you off your feet unless your weight goes with it.
		var hard := absf(lean_want) * smoothstep(0.6, 2.0, absf(side_g))
		var ease := lerpf(1.35, 0.75, assist)
		var d := 0.45 + 1.3 * maxf(lean_match, 0.0) - ease * (2.6 * hard * (1.0 - clampf(lean_match * 1.6, 0.0, 1.0)) + 1.5 * maxf(-lean_match, 0.0) + 1.1 * gust * (1.0 - maxf(lean_match, 0.0)))
		if d < 0.0 and absf(lean) < 0.15:
			# Not using your weight makes you wobbly and slow to turn. It doesn't throw you off by itself.
			d = d * smoothstep(0.35, 0.55, balance)
		balance = clampf(balance + d * dt, 0.0, 1.0)
		if balance <= 0.0:
			wipe("LEANED THE WRONG WAY")
		return
	balance -= dt / (lerpf(1.3, 2.2, assist) if hands_off else lerpf(2.2, 4.0, assist))
	if balance <= 0.0:
		balance = 0.0
		wipe("LOST YOUR BALANCE")


## Teetering in the tube or on the peak: an upside-down pendulum that the right thumb has to keep upright.
## The water shoves it about, and both the shoves and the fall speed grow with time.
func _update_tip(dt: float, h: float) -> void:
	var hf := height_frac()
	var up_top := mode == Mode.RIDE and popup_t >= 1.0 and hf > 0.80 and pos.x > -0.9 * h
	_peak_t = _peak_t + dt if up_top else maxf(0.0, _peak_t - 3.0 * dt)
	var on := mode == Mode.RIDE and (in_tube or _peak_t > 0.35 or (tip_on and hf > 0.74 and _peak_t > 0.0))
	if not on:
		if _peak_run > 1.0:
			events.append(["peak", _peak_run])
		_peak_run = 0.0
		tip_on = false
		tip = move_toward(tip, 0.0, 2.5 * dt)
		_tip_v = 0.0
		# Ducking out for a moment doesn't start you fresh.
		tip_t = maxf(0.0, tip_t - 1.5 * dt)
		return
	if not tip_on:
		tip_on = true
		_tip_seed = fmod(absf(pos.z) * 0.73, TAU)
	tip_t += dt
	if not in_tube:
		_peak_run += dt
	var hard := minf(4.5, 0.85 + 0.40 * tip_t + 0.025 * tip_t * tip_t) * lerpf(1.6, 0.85, assist)
	var shove := sin(tip_t * 2.1 + _tip_seed) + 0.6 * sin(tip_t * 3.7 + _tip_seed * 1.7)
	_tip_v += (tip * 1.7 * hard + shove * 1.05 * hard + gust * 1.6 * signf(shove) + tip_in * 7.5 - _tip_v * 2.4) * dt
	tip += _tip_v * dt
	if absf(tip) >= 1.0:
		tip = signf(tip)
		wipe("LOST IT IN THE TUBE" if in_tube else "FELL OFF THE PEAK")


## The spring in the legs. Loads faster with the rail buried, releases when the thumb lets go.
func _update_charge(dt: float) -> void:
	if weight < -0.3:
		_load_t += dt
		charge = minf(1.0, charge + dt * (1.3 + 0.9 * clampf(absf(side_g), 0.0, 2.0)) * absf(weight))
		return
	_load_t = 0.0
	if charge > 0.18 and weight > -0.15:
		if mode == Mode.RIDE:
			# Best when you let go coming out of a turn; still worth something flat.
			var timing := lerpf(0.55, 1.0, smoothstep(0.4, 1.4, absf(side_g)))
			# Stepping onto the front foot as you let go is a real pump.
			vel += fwd * pop_power * charge * timing * (1.0 + 0.35 * maxf(weight, 0.0))
			if height_frac() > 0.62 and vel.y > 0.5:
				vel += Vector3.UP * 1.3 * charge
			events.append(["pop", charge * timing])
		charge = 0.0
	charge = maxf(0.0, charge - dt * 2.0)


## Does the falling lip land on the rider?
func _check_lip(h: float) -> void:
	if tau < lerpf(0.25, 0.55, assist) or tau > Wave.TAU_LAND + 1.4:
		return
	var body := lerpf(1.55, 0.75, crouch)
	var head := pos + normal * body
	var hp := Vector2(head.x, head.y)
	var tol := lerpf(0.30, 0.12, assist)
	var last := wave.jet_point(pos.z, 2)
	for j in range(3, Wave.NJ):
		var p := wave.jet_point(pos.z, j)
		var c := Geometry2D.get_closest_point_to_segment(hp, last, p)
		if c.distance_to(hp) < tol:
			var soft_lip := wave.hollow_at(pos.z) < 0.35
			if soft_lip or (clip_t <= 0.0 and assist > 0.3):
				# A crumbling lip only shoves you. A pitching one gives you one warning.
				clip_t = 2.6
				vel += Vector3(2.2, -1.6, 0.0)
				vel.z *= 0.86
				events.append(["clipped"])
				return
			wipe("LIP TO THE HEAD" if c.y > h * 0.35 else "CLIPPED BY THE CURTAIN")
			return
		last = p


func _track_turns(dt: float) -> void:
	if mode != Mode.RIDE:
		return
	var d := 0
	if absf(yaw_rate) > 0.9:
		d = 1 if yaw_rate > 0.0 else -1
	if d != 0 and d == _turn_dir:
		_turn_arc += absf(yaw_rate) * dt
		_turn_peak = maxf(_turn_peak, absf(side_g))
	else:
		if _turn_arc > 1.1 and _turn_peak > 0.9:
			turns += 1
			events.append(["turn", _turn_arc, _turn_peak, height_frac()])
		_turn_dir = d
		_turn_arc = 0.0
		_turn_peak = 0.0


func wipe(reason: String) -> void:
	mode = Mode.WIPEOUT
	mode_time = 0.0
	wipe_reason = reason
	in_tube = false
	events.append(["wipeout", reason])


func _finish(how: String) -> void:
	mode = Mode.DONE
	mode_time = 0.0
	in_tube = false
	events.append(["finish", how])


func _step_wipeout(dt: float) -> void:
	_surface()
	var w := _flow()
	vel = vel.lerp(w * 0.35, minf(1.0, 2.2 * dt))
	vel.y -= G * dt * (1.0 if gap > 0.0 else -0.6)
	pos += vel * dt
	fwd = fwd.rotated(Vector3.UP, 5.0 * dt)

class_name RideControl
extends RefCounted
## Two joysticks -> surfing. Both read the way the screen looks (the camera is on the beach side and the
## nose points left):
##   LEFT, where you go:       up = climb, down = drop, left = race ahead, right = slow down / cut back.
##   RIGHT, where you stand:   left = front foot, right = back foot, up = lean into the wave, down = lean
##                             out toward the beach.
## Push both the same way and they add up: lean into the climb and it turns harder and holds; back foot
## while you drop, front foot as you climb, and you pump. Lean against the turn and you lose your balance.
## In the tube and on the peak a balance bar shows: right thumb left and right keeps it in the middle.
## Both: x right, y up, length 0..1.


static func apply(sim: BoardSim, joy: Vector2, body := Vector2.ZERO) -> void:
	var m := joy.length()
	var used := clampf(body.length() * 1.4, 0.0, 1.0)
	sim.lean = body.y
	sim.tip_in = body.x
	if sim.tip_on:
		# Left and right go into staying upright, not up and down the board.
		body.x *= 0.3
	if m < 0.08:
		sim.stick = Vector2.ZERO
		sim.weight = -body.x
		return
	if sim.mode == BoardSim.Mode.AIR:
		# Left and right spin you. Steering down or standing on the back foot bends your knees to land.
		sim.stick = Vector2(joy.x, 0.0) if absf(joy.x) > 0.35 else Vector2.ZERO
		sim.weight = -1.0 if joy.y < -0.3 or body.x > 0.3 or body.y < -0.3 else 0.0
		return
	var ahead := maxf(-joy.x, 0.0)
	var slow := maxf(joy.x, 0.0)
	# Always keep some speed down the line unless you ask to slow up.
	var line := 0.6 + 0.6 * ahead
	# Slowing down: stall in the pocket (that's how you get tubed), cut back when you've raced ahead of it.
	# Not straight after standing up, when being a little ahead is normal.
	var far := smoothstep(-4.2, -5.4, sim.tau) * smoothstep(1.5, 2.5, sim.ride_time)
	line = lerpf(line, lerpf(0.35, -0.8, far), slow)
	var climb := joy.y * (1.0 - 0.35 * slow * far)
	sim.stick = Vector2(climb, line).limit_length(1.0)
	if m < 0.5:
		sim.stick *= 0.5 + m
	# With the right thumb resting, your legs do a fair job by themselves. Using it does it properly.
	var auto := 0.0
	if joy.y < -0.3:
		auto = joy.y * 0.6
	elif joy.y <= 0.3:
		auto = ahead - slow * (1.0 - far)
	sim.weight = clampf(lerpf(auto, 0.0, used) - body.x, -1.0, 1.0)

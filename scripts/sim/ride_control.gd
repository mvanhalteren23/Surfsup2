class_name RideControl
extends RefCounted
## One joystick -> surfing. The camera looks at the wave from the beach side, so the stick is simply
## where you want to go on screen:
##   up = climb the face, down = drop down it, left = race ahead, right = slow down.
## Dropping loads your legs and climbing releases them, so up-down-up-down builds speed by itself.
## `joy`: x right, y up, length 0..1.


static func apply(sim: BoardSim, joy: Vector2) -> void:
	var m := joy.length()
	if m < 0.08:
		sim.stick = Vector2.ZERO
		sim.weight = 0.0
		return
	if sim.mode == BoardSim.Mode.AIR:
		# Left and right spin you. Down bends your knees for the landing.
		sim.stick = Vector2(joy.x, 0.0) if absf(joy.x) > 0.35 else Vector2.ZERO
		sim.weight = -1.0 if joy.y < -0.3 else 0.0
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
	if joy.y < -0.3:
		sim.weight = joy.y # crouch and load while dropping
	elif joy.y > 0.3:
		sim.weight = 0.0 # let go: the pop
	else:
		sim.weight = ahead - slow * (1.0 - far)

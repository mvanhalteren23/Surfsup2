class_name SurfCamera
extends Camera3D
## Sitting: behind you, looking out to sea. Riding: behind the rider looking down the line with the wave
## on the right, so "right = up the face" never flips. In the tube it drops in low behind you.

var _look := Vector3.ZERO
var _ready_once := false
var _tube := 0.0
var _kick := 0.0
var _t := 0.0


func reset() -> void:
	_ready_once = false


## A thump for landings and wipeouts.
func kick(a: float) -> void:
	_kick = maxf(_kick, a)


func sync(sim: BoardSim, p: Vector3, dt: float) -> void:
	_t += dt
	var h := sim.wave.height_at(p.z)
	var off := Vector3(4.0, 2.1, -6.4)
	var look := Vector3(-0.5, 0.75, 6.0)
	var smooth := 7.0
	var want_fov := lerpf(60.0, 76.0, clampf((sim.ground_speed() - 8.0) / 10.0, 0.0, 1.0))
	match sim.mode:
		BoardSim.Mode.WAIT:
			off = Vector3(6.4, 1.7, 1.5)
			look = Vector3(-14.0, 0.9, -0.6)
			smooth = 3.2
			want_fov = 47.0
		BoardSim.Mode.PRONE:
			# Swing round so you can see the wave coming up behind you.
			off = Vector3(4.4, 1.9, -5.4)
			look = Vector3(-3.4, 0.9, 2.4)
			smooth = 3.4
			want_fov = 68.0
		BoardSim.Mode.AIR:
			off = Vector3(5.2, 1.5, -6.6)
			look = Vector3(-0.2, 0.3, 4.5)
		BoardSim.Mode.WIPEOUT, BoardSim.Mode.DONE:
			off = Vector3(8.0, 3.4, -6.5)
			look = Vector3(0, 0.6, 2.0)
			smooth = 2.2
	var under_lip := sim.mode == BoardSim.Mode.RIDE and sim.tau > 0.2 and sim.pos.x < h * 1.5 and sim.wave.hollow_at(p.z) > 0.25
	_tube = move_toward(_tube, 1.0 if sim.in_tube or under_lip else 0.0, dt * 2.2)
	var tb := smoothstep(0.0, 1.0, _tube)
	off = off.lerp(Vector3(0.85, 0.95, -3.4), tb)
	look = look.lerp(Vector3(0.7, 0.95, 6.0), tb)
	want_fov = lerpf(want_fov, 86.0, tb)
	smooth = lerpf(smooth, 11.0, tb)

	var target := p + off
	var surf_y := sim.wave.chop
	if target.x < h * (Wave.FLAT - 1.0) and target.x > -h * Wave.BACK:
		surf_y = sim.wave.point(target.z, sim.wave.find_q(target)).y
	target.y = maxf(target.y, surf_y + lerpf(1.0, 0.45, tb))
	var lk := p + look
	if not _ready_once:
		position = target
		_look = lk
		fov = want_fov
		_ready_once = true
	var k := 1.0 - exp(-smooth * dt)
	var kz := 1.0 - exp(-maxf(smooth, 13.0 if sim.mode in [BoardSim.Mode.RIDE, BoardSim.Mode.AIR] else 0.0) * dt)
	# Follow x tightly while sitting: the wave frame slides past quickly.
	var kx := 1.0 if sim.mode == BoardSim.Mode.WAIT and _settled else k
	position = Vector3(lerpf(position.x, target.x, kx), lerpf(position.y, target.y, k), lerpf(position.z, target.z, kz))
	var kl := 1.0 - exp(-(smooth + 3.0) * dt)
	_look = Vector3(lerpf(_look.x, lk.x, 1.0 if kx == 1.0 else kl), lerpf(_look.y, lk.y, kl), lerpf(_look.z, lk.z, maxf(kz, kl)))
	fov = lerpf(fov, want_fov, 1.0 - exp(-4.0 * dt))
	_kick = lerpf(_kick, 0.0, 1.0 - exp(-7.0 * dt))
	look_at(_look, Vector3.UP)
	if _kick > 0.003:
		h_offset = sin(_t * 61.0) * _kick * 0.16
		v_offset = cos(_t * 53.0) * _kick * 0.20
	else:
		h_offset = 0.0
		v_offset = 0.0


## The whole frame of reference jumps when the next wave takes over; jump with it.
func shift_x(d: float) -> void:
	position.x += d
	_look.x += d


var _settled: bool:
	get: return _ready_once

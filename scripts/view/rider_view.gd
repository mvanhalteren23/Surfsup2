class_name RiderView
extends Node3D
## The surfer, posed from the physics: crouch, lean, load and weight all come from the sim. Every character
## in CAST is a mesh on the same skeleton, so a move made for one works for all of them.

## id: name, how round they are (lifts them off the board lying and sitting), shine, board colours.
const CAST := {
	"kai": {"name": "Kai", "round": 0.0, "rough": 0.55, "nose": Color(0.95, 0.42, 0.16), "pad": Color(0.12, 0.13, 0.15)},
	"dot": {"name": "Dot", "round": 0.085, "rough": 0.85, "nose": Color(0.36, 0.25, 0.55), "pad": Color(1.0, 0.44, 0.38)},
	"chomp": {"name": "Chomp", "round": 0.045, "rough": 0.42, "nose": Color(0.97, 0.66, 0.14), "pad": Color(0.20, 0.41, 0.23)},
}
const TAIL := [Vector3(0, 0.99, -0.06), Vector3(0, 0.97, -0.24), Vector3(0, 0.95, -0.42), Vector3(0, 0.93, -0.60), Vector3(0, 0.92, -0.78)]

var who := ""
## Standing on show in the menu instead of sitting in the lineup.
var showcase := false
var _body: MeshInstance3D
var _tail_dir: Array[Vector3] = [Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK]
var _tail_id: Array[int] = []
var _dt := 0.016
var _lean := 0.0
var _tip := 0.0
var _board: MeshInstance3D
var _key := SpotLight3D.new()
var _sk: Skeleton3D
var _id := {}
var _gr := {}
var _lr := {}
## Joint targets now and how fast they are moving (see _pose for the order).
var _o := [Vector3(0, 0.2, 0.16), Vector3.UP, Vector3.FORWARD, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.FORWARD, Vector3.FORWARD, Vector3.FORWARD]
var _v := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _look := Vector3.FORWARD
var _prone := 0.0
var _snap := true
var _t := 0.0
var _lead := 0.0
var _ext := 0.0
var _squash := 0.0
var _fall := 0.0
var _claim := 0.0
var _tube_t := 0.0
var _done_t := 0.0
var _was_prone := false
var _last_charge := 0.0
var _last_mode := BoardSim.Mode.WAIT
var _last_stroke := 1.0
var _phase := 0.0
var _pgoal := 0.0
var _leash := ImmediateMesh.new()
# Wipeout body: hip, chest, head, front hand, back hand, front foot, back foot.
var _rag := false
var _rag_t := 0.0
var _rag_acc := 0.0
var _rag_basis := Basis.IDENTITY
var _pt := []
var _pv := []
var _bv := Vector3.ZERO
var _bw := Vector3.ZERO
const _ORDER := {
	"Hips": "", "Spine": "Hips", "Spine1": "Spine", "Spine2": "Spine1", "Neck": "Spine2", "Head": "Neck",
	"RightShoulder": "Spine2", "RightArm": "RightShoulder", "RightForeArm": "RightArm", "RightHand": "RightForeArm",
	"LeftShoulder": "Spine2", "LeftArm": "LeftShoulder", "LeftForeArm": "LeftArm", "LeftHand": "LeftForeArm",
	"RightUpLeg": "Hips", "RightLeg": "RightUpLeg", "RightFoot": "RightLeg",
	"LeftUpLeg": "Hips", "LeftLeg": "LeftUpLeg", "LeftFoot": "LeftLeg",
}
var _spray: CPUParticles3D
var _drops: CPUParticles3D
var _splash: CPUParticles3D
var _wake_mi := MeshInstance3D.new()
const WAKE_ROWS := 72
const WAKE_LIFE := 3.6
## How much of the water's own speed carries a wake mark up the face. It leaves the tail with the water (so it
## lines up with the board), then settles to this. At 1 it all washes over the back and away from your line.
const WAKE_CARRY := 0.10
const WAKE_SETTLE := 0.12
## Where the board has been, newest first. The shader puts it on the water. See shaders/wake.gdshader.
var _wa := PackedVector4Array()
var _wb := PackedVector4Array()
var _wake_n := 0
var _wake_t := 0.0
var _wake_v := 0.0
var _wake_wave: Wave
var _wake_flip := 0
var _wake_prone := false
var _wake_last := Vector3.ZERO
var _body_mat: ShaderMaterial
var _wake_mat := ShaderMaterial.new()
var _board_mat := ShaderMaterial.new()
var _spray_mats: Array[StandardMaterial3D] = []
var _roll := 0.0


func setup() -> void:
	_board = MeshInstance3D.new()
	_board_mat.shader = preload("res://shaders/board.gdshader")
	_board_mat.set_shader_parameter("noise_t", preload("res://assets/tex/skin.png"))
	_board.material_override = _board_mat
	_board.mesh = _board_mesh()
	add_child(_board)
	_load_rig()
	set_character("kai")
	var lm := MeshInstance3D.new()
	lm.mesh = _leash
	var lmat := _mat(Color(0.95, 0.42, 0.14), 0.6)
	lmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.material_override = lmat
	add_child(lm)

	_fill_light()
	_spray = _particles(300, 0.75, 0.24, true)
	_drops = _particles(260, 0.95, 0.022, false)
	_splash = _particles(130, 1.2, 0.55, true)
	_splash.one_shot = true
	_splash.explosiveness = 0.92
	_splash.emitting = false
	_wake_mi.mesh = _wake_grid()
	_wake_mi.custom_aabb = AABB(Vector3(-300, -30, -400), Vector3(600, 80, 1100))
	_wake_mi.visible = false
	_wake_mat.set_shader_parameter("u_life", WAKE_LIFE)
	_wa.resize(WAKE_ROWS)
	_wb.resize(WAKE_ROWS)
	_wake_mi.top_level = true
	_wake_mat.shader = preload("res://shaders/wake.gdshader")
	_wake_mat.set_shader_parameter("foam_t", preload("res://assets/tex/foam.png"))
	_wake_mi.material_override = _wake_mat
	_wake_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wake_mi)


func set_character(id: String) -> void:
	if id == who or not CAST.has(id):
		return
	who = id
	_body.mesh = load("res://assets/%s.res" % id)
	_board_mat.set_shader_parameter("nose", CAST[id]["nose"])
	_board_mat.set_shader_parameter("pad", CAST[id]["pad"])


func set_tint(c: Color) -> void:
	for m in _spray_mats:
		m.albedo_color = Color(c, 0.9)
	_wake_mat.set_shader_parameter("tint", c)


## New wave: drop the wake and start the pose fresh.
func clear_wake() -> void:
	_wake_n = 0
	_snap = true
	_rag = false
	_was_prone = false
	_claim = 0.0
	_board.transform = Transform3D.IDENTITY


func burst(at: Vector3, v: Vector3) -> void:
	_splash.global_position = at
	_splash.direction = v.normalized() if v.length() > 0.1 else Vector3.UP
	_splash.initial_velocity_min = maxf(2.0, v.length() * 0.5)
	_splash.initial_velocity_max = maxf(4.0, v.length() * 1.3)
	_splash.restart()


## `p`, `f`, `n` are the interpolated position, nose direction and surface normal.
func sync(sim: BoardSim, p: Vector3, f: Vector3, n: Vector3, dt: float) -> void:
	var up := n
	if sim.mode == BoardSim.Mode.AIR:
		up = n.lerp(Vector3.UP, clampf(sim.gap * 1.5, 0.0, 0.8))
	up = (up - f * up.dot(f)).normalized()
	var right := f.cross(up).normalized()
	_roll = lerpf(_roll, clampf(-sim.bank * 0.95 * clampf(sim.speed_water / 9.0, 0.3, 1.0), -0.95, 0.95), minf(1.0, 13.0 * dt))
	var b := Basis(right, up, -f).rotated(f, _roll)
	if sim.mode == BoardSim.Mode.WIPEOUT or sim.tumble > 0.0:
		if _rag:
			b = _rag_basis
	elif sim.mode == BoardSim.Mode.WAIT:
		b = b.rotated(right, 0.045 * sin(_t * 1.1)).rotated(f, 0.055 * sin(_t * 0.83 + 1.0))
	elif sim.mode == BoardSim.Mode.AIR and sim._real_air:
		# Tweak the board out at the top of the grab.
		var tw := smoothstep(0.15, 0.45, sim.mode_time) * (1.0 - smoothstep(-1.5, -4.0, sim.vel.y))
		b = b.rotated(f, [0.35, -0.55, -0.40][sim.airs % 3] * tw)
	global_transform = Transform3D(b, p + up * 0.03)
	_pose(sim, dt)
	_fx(sim, p, f, up, right, dt)


## Where everything should be this moment. The springs in _follow() turn it into motion with weight.
## Order: hip, body up, chest facing, front hand, back hand, front foot, back foot, front knee, back knee, toes.
func _pose(sim: BoardSim, dt: float) -> void:
	_t += dt
	_dt = dt
	_watch(sim, dt)
	var tumbling := sim.mode == BoardSim.Mode.WIPEOUT or sim.tumble > 0.0
	if tumbling:
		_ragdoll(sim, dt)
		return
	if _rag:
		_rag = false
		for i in 10:
			_v[i] = Vector3.ZERO
	# The board comes back under you.
	_board.transform = _board.transform.interpolate_with(Transform3D.IDENTITY, 1.0 - exp(-8.0 * dt))

	var pose: Array
	var look := Vector3(0, 0.02, -1)
	var prone := 0.0
	var stiff := 1.0
	if showcase:
		_board.transform = Transform3D.IDENTITY
		_lead = 0.10 * sin(_t * 0.8)
		pose = _stand_pose(sim, 0.12 + 0.05 * sin(_t * 1.6))
		pose[3] = pose[0] + (pose[1] as Vector3) * 0.45 + Vector3(-0.34, -0.10, -0.36)
		pose[4] = pose[0] + (pose[1] as Vector3) * 0.45 + Vector3(-0.10, -0.22, 0.50)
		_look = Vector3(-1, 0.05, -0.25).normalized()
		_prone = 0.0
		_follow(pose, 1.0, dt)
		_solve(_o, _look, 0.0)
		_draw_leash(false)
		return
	var standing := sim.mode in [BoardSim.Mode.RIDE, BoardSim.Mode.AIR] or (sim.mode == BoardSim.Mode.DONE and sim.ride_time > 0.0 and _done_t < 0.7)
	if standing:
		pose = _stand_pose(sim)
		var turn_look := -_lead * 0.7
		look = Vector3(-0.22, -0.07, -1).rotated(Vector3.UP, turn_look)
		if sim.popup_t < 1.0 and _was_prone:
			var r := _popup_pose(sim.popup_t, pose)
			pose = r[0]
			prone = r[1]
			stiff = 2.6
			look = look.lerp(Vector3(0, 0.1, -1), 1.0 - sim.popup_t)
	elif sim.mode == BoardSim.Mode.PRONE or sim.is_diving() or (sim.mode == BoardSim.Mode.WAIT and sim.drift.length() > 1.1):
		pose = _paddle_pose(sim, dt)
		prone = 1.0
		_was_prone = true
		if sim.is_diving():
			pose[1] = Vector3(0, -0.12, -1).normalized()
			look = Vector3(0, -0.5, -1)
	else:
		pose = _sit_pose()
		look = Vector3(0, 0.03, -1).rotated(Vector3.UP, 0.55 * sin(_t * 0.37) * smoothstep(0.1, 0.7, absf(sin(_t * 0.23))))
	_prone = lerpf(_prone, prone, 1.0 - exp(-14.0 * dt))
	_look = _look.lerp(look.normalized(), 1.0 - exp(-7.0 * dt)).normalized()
	if not standing:
		pose[0] += Vector3(0, CAST[who]["round"], 0)
	_follow(pose, stiff, dt)
	_solve(_o, _look, _prone)
	_draw_leash(false)


## Things that happen: pops, landings, tube exits, strokes.
func _watch(sim: BoardSim, dt: float) -> void:
	if _last_charge > 0.2 and sim.charge < _last_charge - 0.15 and sim.weight > -0.2:
		_ext = _last_charge
	_last_charge = sim.charge
	_ext = move_toward(_ext, 0.0, dt * 3.4)
	if _last_mode == BoardSim.Mode.AIR and sim.mode == BoardSim.Mode.RIDE:
		_squash = clampf(_fall / 7.0, 0.15, 1.0)
	_fall = maxf(0.0, -sim.vel.y) if sim.mode == BoardSim.Mode.AIR else 0.0
	_squash = move_toward(_squash, 0.0, dt * 1.9)
	if sim.in_tube:
		_tube_t += dt
	elif _tube_t > 0.0:
		if _tube_t > 0.9 and sim.mode == BoardSim.Mode.RIDE and sim.foam < 0.3:
			_claim = 1.5
		_tube_t = 0.0
	_claim = maxf(0.0, _claim - dt)
	if sim.mode == BoardSim.Mode.DONE:
		_done_t += dt
	else:
		_done_t = 0.0
	if sim._stroke_t < _last_stroke:
		_pgoal += PI
	_last_stroke = sim._stroke_t
	if sim.mode == BoardSim.Mode.WAIT and _last_mode != BoardSim.Mode.WAIT:
		_was_prone = false
	_last_mode = sim.mode
	_lean = lerpf(_lean, sim.lean if sim.mode == BoardSim.Mode.RIDE else 0.0, 1.0 - exp(-12.0 * dt))
	_tip = lerpf(_tip, sim.tip if sim.tip_on else 0.0, 1.0 - exp(-14.0 * dt))
	# Positive = turning right, up the face. Shoulders and eyes go first, the board follows.
	_lead = lerpf(_lead, clampf(-sim.yaw_rate * 0.36, -1.0, 1.0), 1.0 - exp(-11.0 * dt))


func _stand_pose(sim: BoardSim, stand_tall := -1.0) -> Array:
	var w := sim.weight if stand_tall < 0.0 else 0.0
	var tuck := maxf(w, 0.0) * 0.8
	var c := clampf(maxf(sim.crouch, 0.86 * tuck) + 0.10 * maxf(0.0, sim.load_g - 1.4) + 0.65 * _squash - 0.55 * _ext, 0.0, 1.05)
	if stand_tall >= 0.0:
		c = stand_tall
	var sway := Vector3(sin(_t * 1.9), sin(_t * 2.7 + 1.0), sin(_t * 1.3 + 2.0)) * 0.018
	var l := _lead
	# Right foot forward, chest open to the beach. Hips drop inside the turn, chest winds into it.
	var hip := Vector3(0.12 * c + 0.10 * l, lerpf(0.95, 0.47, c) + 0.10 * _ext, 0.05 - w * 0.19) + sway * 0.6
	# Your right thumb: hips and shoulders go out over that rail.
	hip.x += 0.13 * _lean
	# Teetering: the whole body goes the way the marker does, arms out the other way.
	hip.z += 0.10 * _tip
	var up := Vector3(-0.32 * c - 0.05 + 0.20 * l + 0.24 * _lean, 1.0, 0.42 * _tip - 0.10 - 0.95 * tuck + 0.16 * maxf(-w, 0.0)).normalized()
	var face := Vector3(-1, 0.05 - 0.15 * c, -0.35 - 0.25 * tuck).rotated(Vector3.UP, -0.75 * l).normalized()
	var ch := hip + up * 0.45
	var hf := ch + Vector3(-0.26, -0.12 - 0.12 * c, -0.44)
	var hb := ch + Vector3(0.14, 0.04 - 0.10 * c, 0.50)
	# Left, down the face: front hand reaches for the water, back arm swings over the top.
	var tl := smoothstep(0.15, 0.75, -l) * (1.0 - tuck)
	hf = hf.lerp(Vector3(-0.66, 0.20, -0.42), tl)
	hb = hb.lerp(ch + Vector3(0.16, 0.22, 0.50), tl)
	# Right, up the face: front arm leads high across the body, back hand trails low.
	var tr := smoothstep(0.15, 0.75, l) * (1.0 - tuck)
	hf = hf.lerp(ch + Vector3(-0.08, 0.06, -0.58), tr)
	hb = hb.lerp(Vector3(0.56, 0.26, 0.52), tr)
	# Driving: low and tight, front hand slicing ahead, back hand tucked behind.
	hf = hf.lerp(ch + Vector3(-0.10, -0.10, -0.56), tuck)
	hb = hb.lerp(hip + Vector3(0.24, 0.16, 0.26), tuck)
	# Popping: arms fly up as the legs drive.
	hf += Vector3(-0.05, 0.34, -0.05) * _ext
	hb += Vector3(0.05, 0.38, 0.05) * _ext
	# Soaking up a landing: arms float while the body sinks.
	hf.y += 0.30 * _squash
	hb.y += 0.36 * _squash
	var ff := Vector3(0.05, 0.16, -0.40)
	var fb := Vector3(0.02, 0.16, 0.42)

	if sim.mode == BoardSim.Mode.AIR and sim._real_air:
		var a := sim.mode_time
		var hold := smoothstep(0.10, 0.26, a) * (1.0 - smoothstep(-2.0, -4.2, sim.vel.y))
		hip = hip.lerp(Vector3(0.10, 0.46, 0.02), hold)
		ch = hip + up * 0.45
		match sim.airs % 3:
			0: # indy: back hand to the toe rail
				hb = hb.lerp(Vector3(-0.27, 0.10, 0.06), hold)
				hf = hf.lerp(ch + Vector3(-0.10, 0.42, -0.42), hold)
				up = up.lerp(Vector3(-0.55, 1, 0.15).normalized(), hold)
			1: # melon: front hand to the heel rail
				hf = hf.lerp(Vector3(0.28, 0.10, -0.10), hold)
				hb = hb.lerp(ch + Vector3(0.05, 0.46, 0.40), hold)
				up = up.lerp(Vector3(0.30, 1, -0.25).normalized(), hold)
			2: # stalefish: back hand behind the legs to the heel rail
				hb = hb.lerp(Vector3(0.29, 0.10, 0.16), hold)
				hf = hf.lerp(ch + Vector3(-0.32, 0.36, -0.36), hold)
				up = up.lerp(Vector3(0.18, 1, 0.30).normalized(), hold)
		# Coming down: legs reach for the water, arms wheel for balance.
		var drop := smoothstep(-2.0, -4.2, sim.vel.y)
		hip.y += 0.18 * drop
		hf += Vector3(0.0, 0.24 * sin(_t * 9.0), 0.14 * cos(_t * 9.0)) * drop
		hb += Vector3(0.0, 0.26 * sin(_t * 9.0 + 2.4), 0.14 * cos(_t * 9.0 + 2.4)) * drop
	elif sim.in_tube:
		hip.y = minf(hip.y, 0.50)
		ch = hip + up * 0.45
		hb = Vector3(0.70, 0.66 + 0.03 * sin(_t * 11.0), 0.12) # fingers in the wall
		hf = ch + Vector3(-0.12, -0.02, -0.55)
	elif _claim > 0.0 and absf(l) < 0.45 and w > -0.3:
		var k := smoothstep(0.0, 0.25, _claim) * smoothstep(1.5, 1.2, _claim)
		hf = hf.lerp(ch + Vector3(-0.22, 0.56, -0.18), k)
		hb = hb.lerp(ch + Vector3(0.12, 0.54, 0.26), k)
		up = up.lerp(Vector3(0.12, 1, 0.05).normalized(), k)
	if sim.clip_t > 2.0:
		# The lip caught you: duck and cover.
		var k2 := smoothstep(2.0, 2.3, sim.clip_t)
		hip.y -= 0.20 * k2
		up = up.lerp(Vector3(-0.6, 0.8, -0.2).normalized(), k2)
		hb = hb.lerp(hip + Vector3(-0.05, 0.72, 0.06), k2)
	var rough := clampf(maxf(sim.foam_meter * 1.4, 1.15 - sim.balance * 1.3), 0.0, 1.0)
	var teeter := absf(_tip)
	if teeter > 0.05 and not sim.in_tube:
		hf = hf.lerp(ch + Vector3(-0.24, 0.10 + 0.30 * sin(_t * 8.0), -0.56), teeter)
		hb = hb.lerp(ch + Vector3(0.12, 0.12 + 0.30 * sin(_t * 8.0 + 2.2), 0.60), teeter)
	elif teeter > 0.05:
		hf += Vector3(0.0, 0.22 * teeter * sin(_t * 9.0), 0.0)
	if rough > 0.02:
		hip += Vector3(sin(_t * 17.0), sin(_t * 23.0), 0) * 0.05 * rough
		hf += Vector3(sin(_t * 13.0), cos(_t * 19.0), sin(_t * 11.0)) * 0.17 * rough
		hb += Vector3(cos(_t * 12.0), sin(_t * 16.0), cos(_t * 14.0)) * 0.17 * rough
	hf += Vector3(sway.y, sway.x, sway.z)
	hb += Vector3(sway.z, -sway.y, sway.x)
	return [hip, up, face, hf, hb, ff, fb, Vector3(-1, 0.3, -0.5 - 0.3 * l), Vector3(-1, 0.3, 0.15 - 0.5 * c), Vector3(-0.85, 0, -0.5)]


## Hands plant, push up, feet sweep under you, land low, then rise into your stance.
func _popup_pose(p: float, stance: Array) -> Array:
	var keys := [
		[0.0, [Vector3(0, 0.19, 0.26), Vector3(0, 0.30, -1), Vector3(0, -1, -0.26), Vector3(0.25, 0.10, -0.28), Vector3(-0.25, 0.10, -0.28), Vector3(0.10, 0.15, 1.10), Vector3(-0.10, 0.15, 1.10), Vector3(0.3, -1, 0), Vector3(-0.3, -1, 0), Vector3(0, 0, 1)], 1.0],
		[0.28, [Vector3(0, 0.40, 0.30), Vector3(0, 0.55, -0.85), Vector3(0, -0.85, -0.55), Vector3(0.25, 0.10, -0.30), Vector3(-0.25, 0.10, -0.30), Vector3(0.10, 0.13, 1.06), Vector3(-0.08, 0.13, 1.06), Vector3(0.3, -1, 0), Vector3(-0.3, -1, 0), Vector3(0, -0.3, 1)], 1.0],
		[0.52, [Vector3(0.10, 0.66, 0.16), Vector3(-0.10, 0.28, -0.95), Vector3(-0.35, -0.92, -0.2), Vector3(0.22, 0.10, -0.42), Vector3(-0.24, 0.10, -0.32), Vector3(0.12, 0.34, 0.16), Vector3(0.04, 0.20, 0.52), Vector3(-0.6, 0.4, -1), Vector3(-0.8, 0.4, -0.3), Vector3(-0.6, -0.2, -0.6)], 0.25],
		[0.74, [Vector3(0.15, 0.48, 0.08), Vector3(-0.42, 1, -0.30), Vector3(-1, -0.1, -0.4), Vector3(-0.34, 0.38, -0.56), Vector3(0.34, 0.52, 0.38), stance[5], stance[6], stance[7], stance[8], stance[9]], 0.0],
		[1.0, stance, 0.0]]
	for i in keys.size() - 1:
		if p <= keys[i + 1][0]:
			var k := smoothstep(0.0, 1.0, inverse_lerp(keys[i][0], keys[i + 1][0], p))
			var o := []
			for j in 10:
				o.append((keys[i][1][j] as Vector3).lerp(keys[i + 1][1][j], k))
			return [o, lerpf(keys[i][2], keys[i + 1][2], k)]
	return [stance, 0.0]


## Crawl stroke. Each tap is one arm; the shoulders roll with it and the feet flutter.
func _paddle_pose(sim: BoardSim, dt: float) -> Array:
	if sim.mode == BoardSim.Mode.WAIT:
		_pgoal += dt * 5.5
	_pgoal = maxf(_pgoal, _phase)
	_phase = move_toward(_phase, _pgoal, dt * (4.0 + 3.4 * (_pgoal - _phase)))
	var r := sin(_phase)
	var hf := _stroke_path(_phase, 1.0)
	var hb := _stroke_path(_phase + PI, -1.0)
	var kick := sin(_phase * 2.0) * 0.06
	return [Vector3(-0.015 * r, 0.19, 0.26), Vector3(0.03 * r, 0.30 + 0.03 * cos(_phase * 2.0), -1).normalized(),
		Vector3(0.34 * r, -1, -0.26).normalized(), hf, hb,
		Vector3(0.10, 0.17 + kick, 1.10), Vector3(-0.10, 0.17 - kick, 1.10), Vector3(0.3, -1, 0), Vector3(-0.3, -1, 0), Vector3(0, 0, 1)]


## In at the front, pull deep alongside the board, out past the hip, elbow high on the way back.
static func _stroke_path(a: float, side: float) -> Vector3:
	var z := lerpf(-1.02, 0.12, 0.5 - 0.5 * cos(a))
	var s := sin(a)
	if s >= 0.0:
		return Vector3(side * (0.30 + 0.05 * s), 0.10 - 0.42 * s, z)
	return Vector3(side * (0.32 + 0.20 * -s), 0.10 + 0.36 * -s, z)


## Upright, legs in the water, hands sculling, never quite still.
func _sit_pose() -> Array:
	var br := sin(_t * 1.5) * 0.012
	var lean := 0.05 * sin(_t * 0.6)
	var sc := _t * 2.1
	return [Vector3(lean * 0.3, 0.20, 0.20), Vector3(-lean, 1, 0.06 + br).normalized(), Vector3(-lean * 2.0, 0, -1).normalized(),
		Vector3(0.42 + 0.07 * cos(sc), 0.08 + 0.02 * sin(sc * 2.0), -0.10 + 0.13 * sin(sc)),
		Vector3(-0.42 - 0.07 * cos(sc + 0.8), 0.08 + 0.02 * sin(sc * 2.0 + 1.0), -0.10 + 0.13 * sin(sc + 0.8)),
		Vector3(0.40, -0.46 + 0.03 * sin(sc * 0.7), -0.16 + 0.09 * sin(sc * 0.7)), Vector3(-0.40, -0.46 + 0.03 * cos(sc * 0.7), -0.16 - 0.09 * sin(sc * 0.7)),
		Vector3(0.75, 0.35, -1), Vector3(-0.75, 0.35, -1), Vector3(0, -0.55, -1)]


## Damped springs: hips are heavy, hands are loose and overshoot.
const _FREQ := [5.2, 4.6, 4.2, 3.5, 3.3, 9.0, 9.0, 5.0, 5.0, 8.0]
const _DAMP := [0.80, 0.70, 0.75, 0.52, 0.50, 1.0, 1.0, 1.0, 1.0, 1.0]


func _follow(pose: Array, stiff: float, dt: float) -> void:
	if _snap:
		_snap = false
		_o = pose.duplicate()
		for i in 10:
			_v[i] = Vector3.ZERO
		return
	var n := maxi(1, ceili(dt / 0.009))
	var h := dt / n
	for i in 10:
		var f: float = TAU * _FREQ[i] * stiff
		var d: float = lerpf(_DAMP[i], 0.95, clampf(stiff - 1.0, 0.0, 1.0))
		for k in n:
			# Implicit step: stays stable however stiff the spring or slow the frame.
			_v[i] = (_v[i] + (pose[i] - _o[i]) * f * f * h) / (1.0 + 2.0 * d * f * h + f * f * h * h)
			_o[i] += _v[i] * h


# ---------- wipeouts: a loose body in moving water, tied to the board by the leash ----------

## [from, to, longest, shortest]
const _LINKS := [[0, 1, 0.45, 0.45], [1, 2, 0.28, 0.28], [1, 3, 0.60, 0.22], [1, 4, 0.60, 0.22], [0, 5, 0.86, 0.34], [0, 6, 0.86, 0.34], [2, 0, 0.75, 0.52], [5, 6, 1.10, 0.22], [3, 4, 1.25, 0.25]]


func _ragdoll(sim: BoardSim, dt: float) -> void:
	if not _rag:
		_rag = true
		_rag_t = 0.0
		_rag_basis = global_basis.orthonormalized()
		var ch: Vector3 = _o[0] + (_o[1] as Vector3).normalized() * 0.45
		_pt = [_o[0], ch, ch + (_o[1] as Vector3).normalized() * 0.28, _o[3], _o[4], _o[5], _o[6]]
		# Thrown the way you were going, feet stopping before the head does.
		var inv := _rag_basis.inverse()
		var fling := inv * (sim.vel * 0.35 + Vector3(1.6, 2.6, 0.0))
		_pv = []
		for i in 7:
			_pv.append((fling * [0.9, 1.15, 1.3, 1.2, 1.0, 0.5, 0.6][i] + Vector3(sin(i * 2.4), cos(i * 1.7), sin(i * 3.1)) * 0.9) / 60.0)
		_bv = inv * Vector3(-0.8, 3.6, -1.2)
		_bw = Vector3(5.5, 2.2, 7.5)
		_rag_acc = 0.0
	_rag_t += dt
	_rag_acc = minf(_rag_acc + dt, 0.1)
	while _rag_acc >= 1.0 / 60.0:
		_rag_acc -= 1.0 / 60.0
		_rag_step(sim)
	var up: Vector3 = (_pt[1] - _pt[0]).normalized()
	var face := (_pt[4] - _pt[3] as Vector3).cross(up)
	if face.length() < 0.15:
		face = _o[2]
	_o[2] = (_o[2] as Vector3).lerp(face.normalized(), 1.0 - exp(-8.0 * dt)).normalized()
	_o[0] = _pt[0]
	_o[1] = up
	for i in 4:
		_o[3 + i] = _pt[3 + i]
	_o[7] = _o[2]
	_o[8] = _o[2]
	_o[9] = ((_o[2] as Vector3) - up * 0.8).normalized()
	_look = _look.lerp(((_pt[2] - _pt[1] as Vector3) * 0.4 + _o[2]).normalized(), 1.0 - exp(-10.0 * dt)).normalized()
	_prone = lerpf(_prone, 0.0, 1.0 - exp(-10.0 * dt))
	_solve(_o, _look, _prone, 1.0)
	_draw_leash(true)


func _rag_step(sim: BoardSim) -> void:
	var h := 1.0 / 60.0
	var inv := _rag_basis.inverse()
	var g := inv * Vector3(0, -9.8, 0)
	var n := inv * sim.normal
	# The washing machine: violent at first, letting go after a second or so.
	var churn := 34.0 * exp(-_rag_t * 1.5) + 2.5
	# The face is curved, so measure depth where the body actually is.
	var hip_deep := _depth(sim, _pt[0], n)
	for i in 7:
		var p: Vector3 = _pt[i]
		var deep: float = hip_deep + (_pt[0] - p as Vector3).dot(n)
		var a := g
		if deep > 0.0:
			a = -g * minf(0.25 + deep * 3.2, 2.2) + g * 0.25
			a += Vector3(sin(_rag_t * 7.0 + p.y * 3.0 + i), cos(_rag_t * 8.3 + p.z * 2.5 + i * 1.7), sin(_rag_t * 6.1 + p.x * 3.0 + i * 2.6)) * churn
			_pv[i] *= 0.93
		a -= (p - n * p.dot(n)) * (4.0 + 6.0 * smoothstep(0.3, 1.0, _rag_t)) # stays in shot
		_pv[i] += a * h * h
		var old := p
		_pt[i] = p + _pv[i]
		_pv[i] = old
	for k in 6:
		for l in _LINKS:
			var d: Vector3 = _pt[l[1]] - _pt[l[0]]
			var len := maxf(d.length(), 0.001)
			var want := clampf(len, l[3], l[2])
			var fix := d * ((len - want) / len) * 0.5
			_pt[l[0]] += fix
			_pt[l[1]] -= fix
	for i in 7:
		_pv[i] = ((_pt[i] - _pv[i]) as Vector3).limit_length(0.13)
	# The board tumbles until it settles, and the leash yanks it back.
	var bp := _board.position
	var bd := _depth(sim, bp, n)
	_bv += g * h
	if bd > -0.05:
		_bv += -g * h * clampf(1.0 + bd * 9.0, 0.0, 4.0)
		_bv *= 0.95
		_bw *= 0.95
	var tail: Vector3 = _board.transform * Vector3(0, 0.05, 0.80)
	var pull: Vector3 = _pt[6] - tail
	if pull.length() > 1.6:
		_bv += pull.normalized() * (pull.length() - 1.6) * 26.0 * h
	_board.position = bp + _bv * h
	if _bw.length() > 0.05:
		_board.basis = (Basis(_bw.normalized(), _bw.length() * h) * _board.basis).orthonormalized()


func _depth(sim: BoardSim, local: Vector3, n: Vector3) -> float:
	var wp := sim.pos + _rag_basis * local
	return (_rag_basis.inverse() * (sim.wave.point(wp.z, sim.wave.closest_q(wp, sim.q)) - wp)).dot(n)


## Back ankle to tail.
func _draw_leash(loose: bool) -> void:
	var a: Vector3 = _o[6] + Vector3(0, 0.04, 0)
	var b: Vector3 = _board.transform * Vector3(0, 0.07, 0.84)
	var slack := clampf(1.9 - a.distance_to(b), 0.0, 1.0) * (0.35 if loose else 0.13)
	_leash.clear_surfaces()
	_leash.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var side := (b - a).cross(Vector3(0.3, 1, 0.2)).normalized() * 0.010
	for i in 13:
		var k := i / 12.0
		var arc := sin(k * PI)
		var p := a.lerp(b, k) + Vector3(0.16 * arc * slack * 3.0, (0.10 if not loose else -slack) * arc, 0.0)
		_leash.surface_add_vertex(p + side)
		_leash.surface_add_vertex(p - side)
	_leash.surface_end()


## Blended targets -> bones. Order: hip, body up, chest facing, front hand, back hand, front foot,
## back foot, front knee, back knee, toes.
func _solve(o: Array, look: Vector3, prone: float, limp := 0.0) -> void:
	if _sk == null:
		return
	var body := _frame(o[1], o[2])
	# Hips stay squarer to the board than the chest does.
	var hips := _frame((o[1] as Vector3).lerp(Vector3.UP, 0.45 * (1.0 - prone) * (1.0 - limp)), o[2])
	var g := {}
	g["Hips"] = Transform3D(hips * _gr["Hips"].basis, o[0])
	var parent := "Hips"
	for i in 3:
		var n: String = ["Spine", "Spine1", "Spine2"][i]
		var b := Basis(hips.get_rotation_quaternion().slerp(body.get_rotation_quaternion(), (i + 1) / 3.0))
		g[n] = Transform3D(b * _gr[n].basis, g[parent] * _lr[n].origin)
		parent = n
	var hb := _frame(Vector3.UP.lerp(o[1], maxf(limp, 0.25 * (1.0 - prone))), look)
	g["Neck"] = Transform3D(Basis(body.get_rotation_quaternion().slerp(hb.get_rotation_quaternion(), 0.45)) * _gr["Neck"].basis, g["Spine2"] * _lr["Neck"].origin)
	g["Head"] = Transform3D(hb * _gr["Head"].basis, g["Neck"] * _lr["Head"].origin)
	for side in [["Right", 3, 5, 7], ["Left", 4, 6, 8]]:
		var sd: String = side[0]
		var sh := sd + "Shoulder"
		g[sh] = Transform3D(body * _gr[sh].basis, g["Spine2"] * _lr[sh].origin)
		var elbow: Vector3 = body * Vector3(-0.4 if sd == "Right" else 0.4, -1.0, -0.5)
		_chain(g, sh, sd + "Arm", sd + "ForeArm", sd + "Hand", o[side[1]], elbow, body)
		_chain(g, "Hips", sd + "UpLeg", sd + "Leg", sd + "Foot", o[side[2]], o[side[3]], hips)
		var toes := _frame(Vector3.UP.lerp(Vector3.DOWN, prone).lerp(o[1], limp) + Vector3(0, 0, 0.001), o[9])
		g[sd + "Foot"].basis = toes * _gr[sd + "Foot"].basis
	for n in _ORDER:
		var pn: String = _ORDER[n]
		var local: Transform3D = g[n] if pn == "" else g[pn].affine_inverse() * g[n]
		_sk.set_bone_pose_position(_id[n], local.origin)
		_sk.set_bone_pose_rotation(_id[n], local.basis.get_rotation_quaternion())
	if who == "chomp":
		_pose_tail(g, hips, prone, limp)


## Two-bone reach: hip-knee-ankle or shoulder-elbow-wrist.
func _chain(g: Dictionary, root: String, n1: String, n2: String, n3: String, target: Vector3, pole: Vector3, body: Basis) -> void:
	var a: Vector3 = g[root] * _lr[n1].origin
	var l1: float = _lr[n2].origin.length()
	var l2: float = _lr[n3].origin.length()
	var d := target - a
	var l := clampf(d.length(), 0.08, (l1 + l2) * 0.998)
	var dir := d.normalized()
	var x := (l1 * l1 - l2 * l2 + l * l) / (2.0 * l)
	var h := sqrt(maxf(0.0, l1 * l1 - x * x))
	var pp := pole - dir * pole.dot(dir)
	pp = pp.normalized() if pp.length() > 0.01 else dir.cross(Vector3.RIGHT).normalized()
	var mid := a + dir * x + pp * h
	var end := a + dir * l
	g[n1] = Transform3D(_aim(body * _gr[n1].basis, mid - a), a)
	g[n2] = Transform3D(_aim(body * _gr[n2].basis, end - mid), mid)
	g[n3] = Transform3D(_aim(body * _gr[n3].basis, end - mid), end)


static func _aim(b: Basis, dir: Vector3) -> Basis:
	var y := b.y.normalized()
	var d := dir.normalized()
	if y.dot(d) < -0.9995:
		return Basis(b.x.normalized(), PI) * b
	return Basis(Quaternion(y, d)) * b


## Model space is +Y up, facing +Z.
static func _frame(up: Vector3, face: Vector3) -> Basis:
	var u := up.normalized()
	var f := face - u * face.dot(u)
	f = f.normalized() if f.length() > 0.01 else u.cross(Vector3.RIGHT).normalized()
	return Basis(u.cross(f), u, f)


func _load_rig() -> void:
	var root: Node3D = load("res://assets/surfer.fbx").instantiate()
	add_child(root)
	for c in root.find_children("*", "AnimationPlayer", true, false):
		c.queue_free()
	_sk = root.find_children("*", "Skeleton3D", true, false)[0]
	# The file's own mannequin only lends us its skeleton.
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		mi.free()
	for n in _ORDER:
		_id[n] = _sk.find_bone("mixamorig_" + n)
		_gr[n] = _sk.get_bone_global_rest(_id[n])
		_lr[n] = _sk.get_bone_rest(_id[n])
	for i in TAIL.size():
		var b := _sk.add_bone("Tail%d" % i)
		_sk.set_bone_parent(b, _id["Hips"] if i == 0 else _tail_id[i - 1])
		var here := Transform3D(Basis.IDENTITY, TAIL[i])
		var up: Transform3D = _gr["Hips"] if i == 0 else Transform3D(Basis.IDENTITY, TAIL[i - 1])
		_sk.set_bone_rest(b, up.affine_inverse() * here)
		_tail_id.append(b)
	_sk.reset_bone_poses()
	_body = MeshInstance3D.new()
	_sk.add_child(_body)
	_body.skin = _sk.create_skin_from_rest_transforms()
	_body.skeleton = NodePath("..")
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/body.gdshader")
	_body_mat = mat
	mat.set_shader_parameter("hide_t", preload("res://assets/tex/hide.png"))
	mat.set_shader_parameter("skin_t", preload("res://assets/tex/skin.png"))
	_body.material_override = mat


## The tail trails off the back of the board, each joint lagging the one before it.
func _pose_tail(g: Dictionary, hips: Basis, prone: float, limp: float) -> void:
	var back := -hips.z
	back.y = 0.0
	var d := (back * (0.55 * (1.0 - prone)) + Vector3(0.10 * prone, 0.04, 0.95)).normalized().lerp(-hips.y, limp * 0.4)
	var at: Vector3 = g["Hips"] * ((_gr["Hips"] as Transform3D).affine_inverse() * TAIL[0])
	var prev: Transform3D = g["Hips"]
	var sway := 0.05 + 0.10 * absf(_lead) + 0.22 * limp
	for i in TAIL.size():
		d = d.rotated(Vector3.UP, sway * sin(_t * (2.3 + 5.0 * limp) - i * 0.75) + 0.16 * _lead)
		# Curls up a little at the end, and never through the deck.
		d.y += 0.05 * i * (1.0 - limp)
		var floor_y := 0.16 - 0.012 * i
		if limp < 0.5:
			d.y = maxf(d.y, (floor_y - at.y) / 0.18)
			d.y = minf(d.y, 0.9)
		d = d.normalized()
		_tail_dir[i] = _tail_dir[i].lerp(d, 1.0 - exp(-(15.0 - 2.2 * i) * _dt)).normalized()
		var now := Transform3D(Basis.looking_at(_tail_dir[i], hips.y if absf(hips.y.dot(_tail_dir[i])) < 0.97 else Vector3.UP), at)
		var local := prev.affine_inverse() * now
		_sk.set_bone_pose_position(_tail_id[i], local.origin)
		_sk.set_bone_pose_rotation(_tail_id[i], local.basis.get_rotation_quaternion())
		prev = now
		at += _tail_dir[i] * 0.18


func _fx(sim: BoardSim, p: Vector3, f: Vector3, up: Vector3, right: Vector3, dt: float) -> void:
	for c: CPUParticles3D in [_spray, _drops, _splash]:
		SprayView.settle(c)
	var riding := sim.mode == BoardSim.Mode.RIDE and sim.gap < 0.06
	var power := clampf((absf(sim.side_g) - 0.5) * 0.7, 0.0, 1.0) * clampf((sim.speed_water - 4.0) / 8.0, 0.0, 1.0)
	_spray.emitting = riding and power > 0.08
	_drops.emitting = _spray.emitting
	if _spray.emitting:
		# Spray is thrown off the outside of the turn, opposite the force holding the board.
		var out := -right * signf(sim.side_g)
		_spray.global_position = p - f * 0.45 + up * 0.04
		_spray.direction = (out * 0.9 + up * 0.75 - f * 0.25).normalized()
		_spray.initial_velocity_min = 3.0 + power * 3.0
		_spray.initial_velocity_max = 5.0 + power * 8.0
		_spray.scale_amount_max = 0.8 + power * 1.8
		_drops.global_position = _spray.global_position
		_drops.direction = _spray.direction
		_drops.initial_velocity_min = _spray.initial_velocity_min * 1.1
		_drops.initial_velocity_max = _spray.initial_velocity_max * 1.25

	_lay_wake(sim, p, f, dt)


## Leaves the wake on the water, so it gets drawn up the face with it. Paddling, sitting up and moving, or
## riding: anything that pushes the board through the water leaves one. In the air there is a gap.
func _lay_wake(sim: BoardSim, p: Vector3, f: Vector3, dt: float) -> void:
	# Put somewhere else (a new ride): don't draw a line across the wave to get there.
	var moved := _wake_n > 0 and p.distance_to(_wake_last) > 4.0
	_wake_last = p
	if _wake_wave != sim.wave or moved:
		_wake_wave = sim.wave
		_wake_n = 0
	_wake_prone = sim.mode == BoardSim.Mode.PRONE or sim.mode == BoardSim.Mode.WAIT
	# The water carries every point along. Half of them each frame is plenty.
	_wake_flip = 1 - _wake_flip
	for i in _wake_n:
		var a := _wa[i]
		a.z += dt
		if i % 2 == _wake_flip:
			var lo := sim.wave.point(a.x, a.y - 0.5)
			var hi := sim.wave.point(a.x, a.y + 0.5)
			a.y = clampf(a.y - sim.wave.flow_speed((lo.y + hi.y) * 0.5, 0.0) * _wake_carry(a.z) * dt * 2.0 / maxf(0.02, lo.distance_to(hi)), 0.0, Wave.NQ - 1.0)
		_wa[i] = a
	while _wake_n > 0 and _wa[_wake_n - 1].z > WAKE_LIFE:
		_wake_n -= 1
	var strength := 0.0
	var width := 0.16
	var white := 1.0
	var spread := 0.55
	var over := sim.speed_water
	var mode := sim.mode
	if mode == BoardSim.Mode.AIR and not sim._real_air and sim.gap < 0.45:
		# Skipping over chop still throws white water. Only a real jump leaves a gap.
		mode = BoardSim.Mode.RIDE
	match mode:
		BoardSim.Mode.RIDE:
			strength = smoothstep(1.5, 5.0, over)
			width = 0.17 + 0.20 * absf(sim.bank)
			# Narrow, because it stays on the face with you instead of washing away.
			spread = 0.26 + 0.20 * clampf(over / 12.0, 0.0, 1.0)
		BoardSim.Mode.PRONE:
			# Quieter: a V of ripples, with white only where the hands and feet churn.
			# Nothing while turning round on the spot.
			var way := sim.vel - Vector3(-sim.wave.flow_speed(p.y, 0.0), 0, 0)
			way.y = 0.0
			strength = smoothstep(0.6, 1.4, over) * smoothstep(0.55, 0.9, way.normalized().dot(f))
			white = 0.65 + 0.45 * smoothstep(0.45, 0.05, sim._stroke_t) + 0.3 * smoothstep(3.5, 6.0, over)
			width = 0.36
			spread = 0.45 + 0.30 * minf(over, 3.0)
		BoardSim.Mode.WAIT:
			strength = 0.7 * smoothstep(0.3, 1.0, sim.drift.length())
			white = 0.12
			width = 0.22
			spread = 0.55
	if showcase:
		strength = 0.0
	if strength > 0.0 or _wake_n > 0:
		# Row 0 rides at the tail; every few hundredths of a second it is let go and a new one starts.
		_wake_t += dt
		if _wake_n == 0 or _wake_t > 0.052:
			_wake_t = 0.0
			_wake_n = mini(_wake_n + 1, WAKE_ROWS)
			for i in range(_wake_n - 1, 0, -1):
				_wa[i] = _wa[i - 1]
				_wb[i] = _wb[i - 1]
		var tail := p - f * (0.72 if sim.mode != BoardSim.Mode.PRONE else 0.55)
		_wake_v += over * dt
		if strength <= 0.0 and _wake_n > 1:
			# Not touching, or not moving: keep the gap where the last mark was.
			_wb[0] = _wb[1]
		if strength > 0.0 or _wake_n > 1:
			_wa[0] = Vector4(tail.z, sim.wave.closest_q(tail, sim.q), 0.0, strength)
			_wb[0] = Vector4(width, _wake_v, white, spread)
	_wake_mi.visible = _wake_n > 2
	if not _wake_mi.visible:
		return
	# Unused rows fold up on the last real one.
	var ea := _wa[_wake_n - 1]
	ea.w = 0.0
	for i in range(_wake_n, WAKE_ROWS):
		_wa[i] = ea
		_wb[i] = _wb[_wake_n - 1]
	_wake_mat.set_shader_parameter("u_a", _wa)
	_wake_mat.set_shader_parameter("u_b", _wb)


## A mark laid by paddling drifts with the water all its life; one laid riding keeps to the line you took.
func _wake_carry(age: float) -> float:
	if _wake_prone:
		return 1.0
	return WAKE_CARRY + (1.0 - WAKE_CARRY) * exp(-age / WAKE_SETTLE)


func _wake_grid() -> ArrayMesh:
	var cols := 13
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in WAKE_ROWS:
		for c in cols:
			v.append(Vector3.ZERO)
			uv.append(Vector2(i, c * 2.0 / (cols - 1) - 1.0))
			if i < WAKE_ROWS - 1 and c < cols - 1:
				var k := i * cols + c
				idx.append_array(PackedInt32Array([k, k + 1, k + cols, k + 1, k + cols + 1, k + cols]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _particles(n: int, life: float, size: float, soft: bool) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.top_level = true
	c.local_coords = false
	c.amount = n
	c.lifetime = life
	c.spread = 26.0
	c.gravity = Vector3(-3.5, -9.8, 0)
	c.scale_amount_min = 0.4
	c.scale_amount_max = 1.4
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	c.emission_sphere_radius = 0.22
	var m := QuadMesh.new()
	m.size = Vector2(size, size) * 2.0
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	# Without this, sizes are ignored and unborn particles (size zero) draw as a black clump.
	mat.billboard_keep_scale = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if soft:
		SprayView.droplets(mat, c)
	else:
		mat.albedo_texture = _dot()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spray_mats.append(mat)
	m.material = mat
	c.mesh = m
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.34 if soft else 0.95))
	g.set_color(1, Color(1, 1, 1, 0.0))
	c.color_ramp = g
	c.layers = 0
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(c)
	return c


static func _dot() -> GradientTexture2D:
	var t := GradientTexture2D.new()
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	t.gradient = g
	return t


## Soft light from the beach side, on the surfer only, so he never goes grey against a low sun.
func _fill_light() -> void:
	# The sun is behind the wave, so the side you see needs a light of its own: sky and foam bouncing back
	# off the beach side, high and in front, so arms, brows and bellies throw real shadows. A spot, because a
	# second directional light upsets the sun on the mobile renderer.
	_key.spot_range = 9.0
	_key.spot_angle = 24.0
	_key.spot_attenuation = 0.0
	_key.spot_angle_attenuation = 0.4
	_key.light_color = Color(1.0, 0.95, 0.88)
	_key.light_energy = 1.7
	_key.light_specular = 0.7
	_key.light_cull_mask = 2
	_key.shadow_enabled = true
	_key.shadow_bias = 0.02
	_key.shadow_normal_bias = 0.8
	_key.shadow_blur = 1.6
	add_child(_key)
	_key.look_at_from_position(Vector3(-3.6, 4.3, -2.6), Vector3(0, 0.85, 0))
	for mi in find_children("*", "MeshInstance3D", true, false):
		if mi != _wake_mi:
			mi.layers = 3


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _board_mesh() -> ArrayMesh:
	# 6'0 shortboard: outline, rocker, foiled thickness. The shader does the finish.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 56
	var m := 14
	var rows := []
	for i in n + 1:
		var t := float(i) / n # 0 nose .. 1 tail
		var hw := 0.245 * pow(sin(PI * clampf(lerpf(0.0, 0.86, pow(t, 0.80)), 0.0, 1.0)), 0.72)
		if i == 0:
			hw = 0.004
		var rock := 0.13 * pow(1.0 - t, 3.0) + 0.05 * pow(t, 4.0)
		var th := 0.032 * sin(PI * clampf(t * 0.9 + 0.06, 0, 1)) + 0.006
		rows.append([Vector3(0, rock, lerpf(-0.95, 0.90, t)), hw, th])
	for i in n:
		for top in [1.0, -1.0]:
			for k in m:
				# Bunched toward the rails, where the curve is.
				var x0 := sin((float(k) / m - 0.5) * PI)
				var x1 := sin((float(k + 1) / m - 0.5) * PI)
				var pts := [[i, x0], [i + 1, x0], [i + 1, x1], [i, x1]]
				st.set_color(Color(1.0 if top > 0.0 else 0.0, 1, 0))
				var order := [0, 3, 2, 0, 2, 1] if top > 0.0 else [0, 2, 3, 0, 1, 2]
				for o in order:
					var r: Array = rows[pts[o][0]]
					st.set_uv(Vector2(pts[o][1] * r[1], float(pts[o][0]) / n))
					st.add_vertex(_bp(r, pts[o][1], top))
	for x in [-0.12, 0.0, 0.12]:
		var z := 0.62 if x != 0.0 else 0.78
		st.set_color(Color(0, 0, 0))
		st.set_uv(Vector2.ZERO)
		# Swept fin outline.
		var fin := [Vector3(x, 0.02, z - 0.075), Vector3(x * 1.05, -0.03, z - 0.045), Vector3(x * 1.11, -0.08, z + 0.005), Vector3(x * 1.15, -0.112, z + 0.075), Vector3(x * 1.10, -0.07, z + 0.050), Vector3(x * 1.04, -0.02, z + 0.040), Vector3(x, 0.02, z + 0.05)]
		for q in 5:
			for v in [fin[0], fin[q + 1], fin[q + 2]]:
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _bp(r: Array, x: float, top: float) -> Vector3:
	var c: Vector3 = r[0]
	return c + Vector3(r[1] * x, 0.03 + top * r[2] * (1.0 - x * x * 0.85), 0)

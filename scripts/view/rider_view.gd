class_name RiderView
extends Node3D
## Simple stand-in surfer posed from the physics: crouch, lean, load and weight all come from the sim.

var _board: MeshInstance3D
var _sk: Skeleton3D
var _id := {}
var _gr := {}
var _lr := {}
## How much of each pose is showing: sitting, lying, standing.
var _w := [1.0, 0.0, 0.0]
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
var _wake := ImmediateMesh.new()
var _wake_mi := MeshInstance3D.new()
var _trail: Array = [] # [pos, q, width, age]
var _trail_t := 0.0
var _wake_v := 0.0
var _spray_mats: Array[StandardMaterial3D] = []
var _roll := 0.0
var _paddle_phase := 0.0


func setup() -> void:
	_board = MeshInstance3D.new()
	_board.mesh = _board_mesh()
	var bm := _mat(Color.WHITE, 0.22)
	bm.vertex_color_use_as_albedo = true
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_board.material_override = bm
	add_child(_board)
	_load_body()

	_spray = _particles(170, 0.85, 0.20, true)
	_drops = _particles(260, 0.95, 0.022, false)
	_splash = _particles(130, 1.2, 0.34, true)
	_splash.one_shot = true
	_splash.explosiveness = 0.92
	_splash.emitting = false
	_wake_mi.mesh = _wake
	_wake_mi.top_level = true
	var wm := StandardMaterial3D.new()
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.vertex_color_use_as_albedo = true
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spray_mats.append(wm)
	wm.albedo_texture = _foam_tex()
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_wake_mi.material_override = wm
	add_child(_wake_mi)


func set_tint(c: Color) -> void:
	for m in _spray_mats:
		m.albedo_color = Color(Color(0.97, 0.99, 1.0).lerp(c, 0.35), 0.8)


func clear_wake() -> void:
	_trail.clear()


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
	global_transform = Transform3D(Basis(right, up, -f).rotated(f, _roll), p + up * 0.03)
	_pose(sim, dt)
	_fx(sim, p, f, up, right, dt)


func _pose(sim: BoardSim, dt: float) -> void:
	var stand := smoothstep(0.0, 1.0, sim.popup_t)
	var want := 2 if sim.mode in [BoardSim.Mode.RIDE, BoardSim.Mode.AIR, BoardSim.Mode.DONE, BoardSim.Mode.WIPEOUT] else 1
	if sim.mode == BoardSim.Mode.WAIT and sim.drift.length() < 1.1 and sim.tumble <= 0.0 and not sim.is_diving():
		want = 0
	for i in 3:
		var rate := 5.0 if want == 2 else 3.0
		_w[i] = move_toward(_w[i], 1.0 if i == want else 0.0, rate * dt)
	if want == 2 and stand < 1.0:
		_w = [0.0, 1.0 - stand, stand]
	var c := sim.crouch
	var w := sim.weight
	var turn := _roll

	# Standing: right foot forward, chest open to the beach, twisting into the turn.
	var tuck := maxf(w, 0.0)
	var hip := Vector3(0.12 * c, lerpf(0.94, 0.50, c), 0.05 - w * 0.13)
	var up2 := Vector3(-0.30 * c - 0.05, 1.0, -0.10 - 0.42 * tuck + 0.12 * maxf(-w, 0.0)).normalized()
	var face2 := Vector3(-1, 0, -0.35 - 0.3 * tuck - turn * 0.5).normalized()
	var chest := hip + up2 * 0.45
	var hf := chest + Vector3(-0.26 + 0.1 * tuck, -0.10 - 0.18 * c, -0.44 + 0.12 * tuck)
	var hb := chest + Vector3(0.12 - turn * 0.25, 0.08 - 0.22 * absf(turn) + 0.12 * (1.0 - c), 0.50)
	if turn < -0.35: # leaning left, toward the beach: trail a hand in the water
		hf = hf.lerp(Vector3(-0.72, 0.14, -0.30), smoothstep(0.35, 0.75, -turn))
	elif turn > 0.35:
		hb = hb.lerp(Vector3(0.62, 0.22, 0.34), smoothstep(0.35, 0.75, turn))
	if sim.mode == BoardSim.Mode.AIR and sim.mode_time > 0.12:
		hf = hf.lerp(Vector3(-0.22, 0.12, -0.12), minf(1.0, (sim.mode_time - 0.12) * 5.0)) # grab the rail
	if sim.in_tube:
		hb = Vector3(0.66, 0.62, 0.20) # hand along the wall
	if sim.mode == BoardSim.Mode.WIPEOUT:
		var k := sim.mode_time * 9.0
		hf = chest + Vector3(sin(k) * 0.45, 0.35, -0.3)
		hb = chest + Vector3(-sin(k * 1.2) * 0.45, 0.35, 0.3)
	var st := [hip, up2, face2, hf, hb, Vector3(0.05, 0.16, -0.40), Vector3(0.02, 0.16, 0.42), Vector3(-1, 0.3, -0.5), Vector3(-1, 0.3, 0.15), Vector3(-0.85, 0, -0.5)]

	# Lying down, arms digging in turn.
	var speed := 1.5
	if sim.mode == BoardSim.Mode.PRONE:
		speed = 4.0 + 6.0 * sim.paddle_power
	elif sim.drift.length() > 0.8:
		speed = 5.5
	_paddle_phase += dt * speed
	var f := _paddle_phase
	var pr := [Vector3(0, 0.19, 0.26), Vector3(0, 0.26, -1).normalized(), Vector3(0, -1, -0.26).normalized(),
		Vector3(0.36, 0.10 + 0.26 * sin(f), -0.50 - 0.42 * cos(f)), Vector3(-0.36, 0.10 - 0.26 * sin(f), -0.50 + 0.42 * cos(f)),
		Vector3(0.10, 0.16, 1.10), Vector3(-0.10, 0.16, 1.10), Vector3(0.3, -1, 0), Vector3(-0.3, -1, 0), Vector3(0, 0, 1)]

	# Sitting, legs either side, watching the horizon.
	var br := sin(Time.get_ticks_msec() * 0.0016) * 0.012
	var si := [Vector3(0, 0.20, 0.16), Vector3(0, 1, -0.10 + br).normalized(), Vector3(0, 0, -1),
		Vector3(0.24, 0.26, -0.24), Vector3(-0.24, 0.26, -0.24),
		Vector3(0.36, -0.48, -0.08), Vector3(-0.36, -0.48, -0.08), Vector3(0.4, 0.5, -1), Vector3(-0.4, 0.5, -1), Vector3(0, -0.4, -1)]
	var tot: float = maxf(0.001, _w[0] + _w[1] + _w[2])
	var o := []
	for i in st.size():
		o.append((si[i] * _w[0] + pr[i] * _w[1] + st[i] * _w[2]) / tot)
	var look: Vector3 = (Vector3(0, 0.02, -1) * (_w[0] + _w[1]) + Vector3(-0.25 - turn * 0.5, -0.08, -1) * _w[2]).normalized()
	_solve(o, look, _w[1] / tot)


## Blended targets -> bones. Order: hip, body up, chest facing, front hand, back hand, front foot,
## back foot, front knee, back knee, toes.
func _solve(o: Array, look: Vector3, prone: float) -> void:
	if _sk == null:
		return
	var body := _frame(o[1], o[2])
	# Hips stay squarer to the board than the chest does.
	var hips := _frame((o[1] as Vector3).lerp(Vector3.UP, 0.45 * (1.0 - prone)), o[2])
	var g := {}
	g["Hips"] = Transform3D(hips * _gr["Hips"].basis, o[0])
	var parent := "Hips"
	for i in 3:
		var n: String = ["Spine", "Spine1", "Spine2"][i]
		var b := Basis(hips.get_rotation_quaternion().slerp(body.get_rotation_quaternion(), (i + 1) / 3.0))
		g[n] = Transform3D(b * _gr[n].basis, g[parent] * _lr[n].origin)
		parent = n
	var hb := _frame(Vector3.UP.lerp(o[1], 0.25 * (1.0 - prone)), look)
	g["Neck"] = Transform3D(Basis(body.get_rotation_quaternion().slerp(hb.get_rotation_quaternion(), 0.45)) * _gr["Neck"].basis, g["Spine2"] * _lr["Neck"].origin)
	g["Head"] = Transform3D(hb * _gr["Head"].basis, g["Neck"] * _lr["Head"].origin)
	for side in [["Right", 3, 5, 7], ["Left", 4, 6, 8]]:
		var sd: String = side[0]
		var sh := sd + "Shoulder"
		g[sh] = Transform3D(body * _gr[sh].basis, g["Spine2"] * _lr[sh].origin)
		var elbow: Vector3 = body * Vector3(-0.4 if sd == "Right" else 0.4, -1.0, -0.5)
		_chain(g, sh, sd + "Arm", sd + "ForeArm", sd + "Hand", o[side[1]], elbow, body)
		_chain(g, "Hips", sd + "UpLeg", sd + "Leg", sd + "Foot", o[side[2]], o[side[3]], hips)
		var toes := _frame(Vector3.UP.lerp(Vector3.DOWN, prone) + Vector3(0, 0, 0.001), o[9])
		g[sd + "Foot"].basis = toes * _gr[sd + "Foot"].basis
	for n in _ORDER:
		var pn: String = _ORDER[n]
		var local: Transform3D = g[n] if pn == "" else g[pn].affine_inverse() * g[n]
		_sk.set_bone_pose_position(_id[n], local.origin)
		_sk.set_bone_pose_rotation(_id[n], local.basis.get_rotation_quaternion())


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


func _load_body() -> void:
	var root: Node3D = load("res://assets/surfer.fbx").instantiate()
	add_child(root)
	for c in root.find_children("*", "AnimationPlayer", true, false):
		c.queue_free()
	_sk = root.find_children("*", "Skeleton3D", true, false)[0]
	for n in _ORDER:
		_id[n] = _sk.find_bone("mixamorig_" + n)
		_gr[n] = _sk.get_bone_global_rest(_id[n])
		_lr[n] = _sk.get_bone_rest(_id[n])
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var arr := mi.mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cols := PackedColorArray()
		cols.resize(v.size())
		for i in v.size():
			cols[i] = _suit_color(v[i])
		arr[Mesh.ARRAY_COLOR] = cols
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		mi.mesh = m
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.vertex_color_is_srgb = true
		mat.roughness = 0.5
		mat.rim_enabled = true
		mat.rim = 0.35
		mi.material_override = mat
	var at := BoneAttachment3D.new()
	at.bone_name = "mixamorig_Head"
	_sk.add_child(at)
	var inv: Transform3D = _gr["Head"].affine_inverse()
	var hair := _mat(Color(0.86, 0.68, 0.34), 0.75)
	var clumps := [
		[Vector3(0, 1.788, -0.008), Vector3(0.106, 0.044, 0.112), 0.0], [Vector3(0.03, 1.776, 0.078), Vector3(0.088, 0.026, 0.044), 0.3],
		[Vector3(0, 1.725, -0.075), Vector3(0.100, 0.085, 0.052), 0.0], [Vector3(0.082, 1.725, -0.02), Vector3(0.026, 0.070, 0.062), 0.0],
		[Vector3(-0.082, 1.725, -0.02), Vector3(0.026, 0.070, 0.062), 0.0], [Vector3(0.0, 1.645, -0.088), Vector3(0.076, 0.055, 0.034), 0.0]]
	var sp := SphereMesh.new()
	sp.radius = 1.0
	sp.height = 2.0
	sp.radial_segments = 12
	sp.rings = 6
	for c in clumps:
		var mi := MeshInstance3D.new()
		mi.mesh = sp
		mi.material_override = hair
		mi.transform = inv * Transform3D(Basis(Vector3.RIGHT, c[2]) * Basis.from_scale(c[1]), c[0])
		at.add_child(mi)


## Black steamer with orange shoulders and a teal stripe; hands, feet and face bare.
static func _suit_color(v: Vector3) -> Color:
	var ax := absf(v.x)
	if v.y > 1.52 and ax < 0.2:
		return Color(0.80, 0.57, 0.42)
	if ax > 0.68 or v.y < 0.10:
		return Color(0.80, 0.57, 0.42)
	if v.y > 1.33 and ax < 0.40:
		return Color(0.95, 0.42, 0.14)
	if v.y > 1.295 and v.y <= 1.33 and ax < 0.22:
		return Color(0.10, 0.62, 0.62)
	return Color(0.055, 0.07, 0.10)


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

	# The wake is left on the water, so it gets drawn up the face with it.
	for t in _trail:
		var a := sim.wave.point(t[0].z, t[1] - 0.5)
		var b := sim.wave.point(t[0].z, t[1] + 0.5)
		t[1] = clampf(t[1] - sim.wave.flow_speed(t[0].y, 0.0) * dt / maxf(0.02, a.distance_to(b)), 0.0, Wave.NQ - 1.0)
		t[0] = sim.wave.point(t[0].z, t[1])
		t[3] += dt
	_trail_t += dt
	if riding and _trail_t > 0.045:
		_trail_t = 0.0
		var tail := p - f * 0.8
		_trail.push_front([sim.wave.point(tail.z, sim.q), sim.q, 0.10 + 0.16 * absf(sim.bank), 0.0, _wake_v])
		_wake_v += 0.09
		if _trail.size() > 30:
			_trail.pop_back()
	_wake.clear_surfaces()
	if _trail.size() > 3:
		_wake.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in _trail.size():
			var t: Array = _trail[i]
			var nx: Vector3 = _trail[mini(i + 1, _trail.size() - 1)][0] - _trail[maxi(i - 1, 0)][0]
			var side: Vector3 = nx.cross(up).normalized() * (t[2] * 0.7 + t[3] * 0.22)
			var al := clampf(1.0 - t[3] / 1.4, 0.0, 1.0) * clampf(t[3] * 14.0 + 0.3, 0.0, 1.0)
			_wake.surface_set_color(Color(1, 1, 1, al))
			_wake.surface_set_normal(up)
			_wake.surface_set_uv(Vector2(0.0, t[4]))
			_wake.surface_add_vertex(t[0] + up * 0.05 + side)
			_wake.surface_set_color(Color(1, 1, 1, al))
			_wake.surface_set_normal(up)
			_wake.surface_set_uv(Vector2(1.0, t[4]))
			_wake.surface_add_vertex(t[0] + up * 0.05 - side)
		_wake.surface_end()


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
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = SprayView._puff() if soft else _dot()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spray_mats.append(mat)
	m.material = mat
	c.mesh = m
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.55 if soft else 0.95))
	g.set_color(1, Color(1, 1, 1, 0.0))
	c.color_ramp = g
	c.transparency = 1.0
	add_child(c)
	return c


static func _foam_tex() -> ImageTexture:
	# Broken foam, solid along the middle and ragged at the edges.
	var f := FastNoiseLite.new()
	f.noise_type = FastNoiseLite.TYPE_CELLULAR
	f.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	f.frequency = 0.09
	var im := f.get_seamless_image(64, 128)
	var o := Image.create(64, 128, false, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 64:
			var e := absf(x / 31.5 - 1.0)
			var a := smoothstep(0.0, 0.35, im.get_pixel(x, y).r * 0.9 + 0.25 - e * 0.85)
			o.set_pixel(x, y, Color(1, 1, 1, a * 0.85))
	o.generate_mipmaps()
	return ImageTexture.create_from_image(o)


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


func _mat(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _board_mesh() -> ArrayMesh:
	# 6'0 shortboard: outline, rocker, foiled thickness.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 28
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
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		var c := Color(0.96, 0.96, 0.93)
		if i < 7:
			c = Color(0.95, 0.42, 0.16)
		if i >= 21 and i < 26:
			c = Color(0.12, 0.13, 0.15)
		for top in [1.0, -1.0]:
			for k in 4:
				var x0 := -1.0 + k * 0.5
				var x1 := x0 + 0.5
				var pts := [_bp(a, x0, top), _bp(b, x0, top), _bp(b, x1, top), _bp(a, x1, top)]
				st.set_color(c if top > 0.0 else Color(0.9, 0.9, 0.88))
				var order := [0, 3, 2, 0, 2, 1] if top > 0.0 else [0, 2, 3, 0, 1, 2]
				for o in order:
					st.add_vertex(pts[o])
	for x in [-0.12, 0.0, 0.12]:
		var z := 0.62 if x != 0.0 else 0.78
		st.set_color(Color(0.1, 0.1, 0.12))
		for v in [Vector3(x, 0.02, z - 0.07), Vector3(x, 0.02, z + 0.05), Vector3(x * 1.15, -0.11, z + 0.08)]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _bp(r: Array, x: float, top: float) -> Vector3:
	var c: Vector3 = r[0]
	return c + Vector3(r[1] * x, 0.03 + top * r[2] * (1.0 - x * x * 0.85), 0)

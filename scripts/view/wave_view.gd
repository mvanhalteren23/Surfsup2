class_name WaveView
extends MeshInstance3D
## Draws a Wave. One static grid; the shader places every vertex from the wave's own tables.

var _mat := ShaderMaterial.new()
## Other materials drawn on this water (the wake). They get the same shape and time.
var followers: Array[ShaderMaterial] = []
## Every material that uses shaders/water_fx.gdshaderinc. Same sun, haze, mist and clock for all.
var fx: Array[ShaderMaterial] = []


func setup(w: Wave) -> void:
	_mat.shader = preload("res://shaders/wave.gdshader")
	_mat.set_shader_parameter("water_t", preload("res://assets/tex/water.png"))
	_mat.set_shader_parameter("foam_t", preload("res://assets/tex/foam.png"))
	fx.append(_mat)
	mesh = _grid()
	material_override = _mat
	custom_aabb = AABB(Vector3(-900, -30, -600), Vector3(1800, 80, 1500))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_wave(w)


func set_wave(w: Wave) -> void:
	_share("surf_tab", ImageTexture.create_from_image(w.surface_image()))
	_share("jet_tab", ImageTexture.create_from_image(w.jet_image()))
	_share("reef_tab", ImageTexture.create_from_image(w.reef_image()))
	_share("u_height", w.height)
	_share("u_speed", w.speed)
	_share("u_shift", w.shift)
	_share("u_chop", w.chop)
	share_fx("fx_speed", w.speed)
	_mat.set_shader_parameter("u_wind", w.wind)


func _share(k: String, v: Variant) -> void:
	_mat.set_shader_parameter(k, v)
	for m in followers:
		m.set_shader_parameter(k, v)


func share_fx(k: String, v: Variant) -> void:
	for m in fx:
		m.set_shader_parameter(k, v)


## The picture of the surfer in the water, or null when it is not being drawn.
func set_mirror(t: Texture2D) -> void:
	_mat.set_shader_parameter("mirror_t", t)
	_mat.set_shader_parameter("u_mirror", 1.0 if t != null else 0.0)


## Where the board is, for its shadow and reflection on the water.
func set_board(p: Vector3, f: Vector3, n: Vector3, gap: float) -> void:
	_mat.set_shader_parameter("u_board", p)
	_mat.set_shader_parameter("u_board_f", f)
	_mat.set_shader_parameter("u_board_n", n)
	_mat.set_shader_parameter("u_board_gap", maxf(0.0, gap))


## Waves behind this one: Vector2(offset, height), nearest first.
func set_swells(s: PackedVector2Array) -> void:
	while s.size() < 4:
		s.append(Vector2(-4000, 0.01))
	_share("u_swells", s)


func set_colors(deep: Color, mid: Color, glow: Color) -> void:
	_mat.set_shader_parameter("deep", deep)
	_mat.set_shader_parameter("mid", mid)
	_mat.set_shader_parameter("glow", glow)


func set_rain(r: float, gale: float) -> void:
	_mat.set_shader_parameter("u_gale", gale)
	_mat.set_shader_parameter("u_rain", r)


## Direction to the sun, its colour x strength, and the light from the whole sky.
func set_light(dir: Vector3, sun: Color, amb: Color) -> void:
	_mat.set_shader_parameter("u_sun_dir", dir)
	_mat.set_shader_parameter("u_sun", Vector3(sun.r, sun.g, sun.b))
	share_fx("fx_sun_dir", dir)
	share_fx("fx_sun", Vector3(sun.r, sun.g, sun.b))
	_mat.set_shader_parameter("u_amb", Vector3(amb.r, amb.g, amb.b))


func sync(time: float, rider: Vector3) -> void:
	_share("u_time", time)
	share_fx("fx_time", time)
	# Snap to the grid so vertices don't crawl over the wave.
	_mat.set_shader_parameter("u_center_z", snappedf(rider.z, 0.5))
	var r := rider + Vector3.UP * 0.6
	_mat.set_shader_parameter("u_rider", r)
	var c := get_viewport().get_camera_3d()
	if c != null and not c.is_position_behind(r):
		_mat.set_shader_parameter("u_rider_uv", c.unproject_position(r) / get_viewport().get_visible_rect().size)


func _grid() -> ArrayMesh:
	# Fine near the rider, coarse far away.
	var zs := PackedFloat32Array()
	var z := -420.0
	while z < 620.0:
		zs.append(z)
		var d := absf(z - 8.0)
		z += 0.5 if d < 34.0 else (1.0 if d < 70.0 else (4.0 if d < 140.0 else 24.0))
	var cols := PackedFloat32Array()
	for c in range(-54, Wave.NQ + 8):
		cols.append(c)
	var jets := PackedFloat32Array()
	for j in Wave.NJ:
		jets.append(j)
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for kind in 2:
		var cc := cols if kind == 0 else jets
		var base := uv.size()
		var n := cc.size()
		for iz in zs.size():
			for ic in n:
				uv.append(Vector2(zs[iz], cc[ic]))
				uv2.append(Vector2(kind, 0))
				verts.append(Vector3.ZERO)
		for iz in zs.size() - 1:
			if kind == 1 and absf(zs[iz]) > 140.0:
				continue
			for ic in n - 1:
				var a := base + iz * n + ic
				idx.append_array(PackedInt32Array([a, a + 1, a + n, a + 1, a + n + 1, a + n]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_TEX_UV2] = uv2
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

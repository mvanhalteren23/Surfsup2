class_name WaveView
extends MeshInstance3D
## Draws a Wave. One static grid; the shader places every vertex from the wave's own tables.

var _mat := ShaderMaterial.new()


func setup(w: Wave) -> void:
	_mat.shader = preload("res://shaders/wave.gdshader")
	_mat.set_shader_parameter("noise_a", _noise(false))
	_mat.set_shader_parameter("noise_n", _noise(true))
	mesh = _grid()
	material_override = _mat
	custom_aabb = AABB(Vector3(-900, -30, -600), Vector3(1800, 80, 1500))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	set_wave(w)


func set_wave(w: Wave) -> void:
	_mat.set_shader_parameter("surf_tab", ImageTexture.create_from_image(w.surface_image()))
	_mat.set_shader_parameter("jet_tab", ImageTexture.create_from_image(w.jet_image()))
	_mat.set_shader_parameter("reef_tab", ImageTexture.create_from_image(w.reef_image()))
	_mat.set_shader_parameter("u_height", w.height)
	_mat.set_shader_parameter("u_speed", w.speed)
	_mat.set_shader_parameter("u_shift", w.shift)
	_mat.set_shader_parameter("u_chop", w.chop)
	_mat.set_shader_parameter("u_wind", w.wind)


## Waves behind this one: Vector2(offset, height), nearest first.
func set_swells(s: PackedVector2Array) -> void:
	while s.size() < 4:
		s.append(Vector2(-4000, 0.01))
	_mat.set_shader_parameter("u_swells", s)


func set_colors(deep: Color, mid: Color, glow: Color) -> void:
	_mat.set_shader_parameter("deep", deep)
	_mat.set_shader_parameter("mid", mid)
	_mat.set_shader_parameter("glow", glow)


func sync(time: float, rider: Vector3) -> void:
	_mat.set_shader_parameter("u_time", time)
	# Snap to the grid so vertices don't crawl over the wave.
	_mat.set_shader_parameter("u_center_z", snappedf(rider.z, 0.5))
	var r := rider + Vector3.UP * 0.6
	_mat.set_shader_parameter("u_rider", r)
	var c := get_viewport().get_camera_3d()
	if c != null and not c.is_position_behind(r):
		_mat.set_shader_parameter("u_rider_uv", c.unproject_position(r) / get_viewport().get_visible_rect().size)


func _noise(as_normal: bool) -> NoiseTexture2D:
	var f := FastNoiseLite.new()
	f.seed = 7 if as_normal else 3
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH if as_normal else FastNoiseLite.TYPE_CELLULAR
	f.frequency = 0.02 if as_normal else 0.035
	f.fractal_octaves = 3
	if not as_normal:
		f.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		f.cellular_jitter = 1.0
		f.domain_warp_enabled = true
		f.domain_warp_amplitude = 18.0
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.as_normal_map = as_normal
	t.bump_strength = 5.0
	t.invert = not as_normal
	t.noise = f
	return t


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

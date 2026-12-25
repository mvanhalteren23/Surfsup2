class_name ShoreView
extends Node3D
## Beach, palms, forest and mountains. The wave frame moves toward the beach, so the land slides in.

const START_X := 640.0
const Z0 := -1100.0
const Z1 := 1900.0
var _hill := FastNoiseLite.new()
var _peak := FastNoiseLite.new()
var land_mat := ShaderMaterial.new()


func setup() -> void:
	_hill.seed = 11
	_hill.frequency = 0.0032
	_hill.fractal_octaves = 5
	_peak.seed = 4
	_peak.frequency = 0.0017
	_peak.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_peak.fractal_octaves = 6
	_peak.fractal_gain = 0.48
	_land()
	_palms()


## Haze comes from the scene fog now.
func set_tint(_c: Color) -> void:
	pass


func sync(crest_x: float) -> void:
	position.x = maxf(START_X - crest_x, 110.0)


## Ground height, `x` metres back from the water.
func height(x: float, z: float) -> float:
	var h := -2.0 + 5.2 * smoothstep(-12.0, 46.0, x) + 1.6 * exp(-pow((x - 50.0) / 9.0, 2.0)) * (0.6 + _hill.get_noise_2d(0, z * 6.0))
	var near := smoothstep(62.0, 260.0, x)
	h += near * (16.0 + 46.0 * (0.5 + 0.5 * _hill.get_noise_2d(x, z)))
	var far := smoothstep(230.0, 820.0, x)
	h += far * 270.0 * pow(clampf(0.5 + 0.5 * _peak.get_noise_2d(x * 0.8, z), 0.0, 1.0), 1.6)
	return h


func _land() -> void:
	var xs := PackedFloat32Array()
	var x := -14.0
	while x < 980.0:
		xs.append(x)
		x += 5.0 if x < 70.0 else (11.0 if x < 300.0 else 17.0)
	var zs := PackedFloat32Array()
	var z := Z0
	while z <= Z1:
		zs.append(z)
		z += 15.0
	var n := xs.size()
	var v := PackedVector3Array()
	var nm := PackedVector3Array()
	var idx := PackedInt32Array()
	for iz in zs.size():
		for ix in n:
			var p := Vector2(xs[ix], zs[iz])
			v.append(Vector3(p.x, height(p.x, p.y), p.y))
			var e := 4.0
			nm.append(Vector3(height(p.x - e, p.y) - height(p.x + e, p.y), 2.0 * e, height(p.x, p.y - e) - height(p.x, p.y + e)).normalized())
			if ix < n - 1 and iz < zs.size() - 1:
				var a := iz * n + ix
				idx.append_array(PackedInt32Array([a, a + 1, a + n, a + 1, a + n + 1, a + n]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nm
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := land_mat
	mat.shader = preload("res://shaders/land.gdshader")
	mat.set_shader_parameter("noise_t", preload("res://assets/tex/foam.png"))
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _palms() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = preload("res://assets/tex/palm.png")
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.4
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mat.metallic_specular = 0.1
	for kind in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q in [Vector3(0, 0, 0.5), Vector3(0.5, 0, 0)]:
			for c in [[-1, 0], [1, 0], [1, 1], [-1, 0], [1, 1], [-1, 1]]:
				st.set_uv(Vector2((kind + 0.5 + 0.5 * c[0]) * 0.5, 1.0 - c[1]))
				st.set_normal(Vector3(-0.5, 0.8, 0.2).normalized())
				st.add_vertex(q * float(c[0]) + Vector3.UP * float(c[1]) * 2.0)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = st.commit()
		mm.instance_count = 170
		for i in mm.instance_count:
			var z := rng.randf_range(-700.0, 1500.0)
			z += 45.0 * sin(z * 0.021)
			var x := rng.randf_range(50.0, 92.0)
			var s := rng.randf_range(4.2, 7.4)
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf_range(-0.6, 0.6)).scaled(Vector3(s, s, s)), Vector3(x, height(x, z) - 0.4, z)))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

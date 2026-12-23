class_name ShoreView
extends Node3D
## Beach, headland and sky line. The wave frame moves toward the beach, so the land slides in.

const START_X := 640.0
var _mats := []


func setup() -> void:
	var f := FastNoiseLite.new()
	f.seed = 11
	f.frequency = 0.0035
	f.fractal_octaves = 3
	_ridge(f, 20.0, 0.0, 3.0, Color(0.80, 0.70, 0.52))
	_ridge(f, 60.0, 14.0, 16.0, Color(0.16, 0.27, 0.18))
	_ridge(f, 150.0, 48.0, 60.0, Color(0.15, 0.26, 0.24))
	_ridge(f, 330.0, 110.0, 150.0, Color(0.24, 0.35, 0.40))


## Distant land takes on the colour of the air.
func set_tint(c: Color) -> void:
	for m in _mats:
		m[0].albedo_color = Color.WHITE.lerp(c * 1.25, m[1])


func sync(crest_x: float) -> void:
	position.x = maxf(START_X - crest_x, 110.0)


func _ridge(f: FastNoiseLite, back: float, base: float, amp: float, c: Color) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 14.0
	var z := -900.0
	while z < 1500.0:
		var h0 := base + amp * absf(f.get_noise_2d(z, back * 9.0)) * 1.8
		var h1 := base + amp * absf(f.get_noise_2d(z + step, back * 9.0)) * 1.8
		var a := Vector3(back, -2, z)
		var b := Vector3(back, -2, z + step)
		var a1 := Vector3(back + 40.0, h0, z)
		var b1 := Vector3(back + 40.0, h1, z + step)
		st.set_color(c * (0.86 + 0.28 * absf(f.get_noise_2d(z * 3.0, back))))
		for v in [a, a1, b1, a, b1, b]:
			st.add_vertex(v)
		z += step
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	_mats.append([m, clampf(back / 420.0, 0.0, 0.7)])
	add_child(mi)

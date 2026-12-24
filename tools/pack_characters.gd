extends SceneTree
## Turns the sculpted bodies from tools/make_characters.py into Godot meshes in assets/.
func _initialize() -> void:
	var dir: String = OS.get_cmdline_user_args()[0]
	for id in ["kai", "dot", "chomp"]:
		var f := FileAccess.open("%s/%s.bin" % [dir, id], FileAccess.READ)
		var nv := f.get_32(); var nf := f.get_32()
		var a := []; a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = f.get_buffer(nv * 12).to_vector3_array()
		a[Mesh.ARRAY_NORMAL] = f.get_buffer(nv * 12).to_vector3_array()
		var c := f.get_buffer(nv * 12).to_vector3_array(); var cols := PackedColorArray(); cols.resize(nv)
		for i in nv: cols[i] = Color(c[i].x, c[i].y, c[i].z)
		a[Mesh.ARRAY_COLOR] = cols
		a[Mesh.ARRAY_BONES] = f.get_buffer(nv * 16).to_int32_array()
		a[Mesh.ARRAY_WEIGHTS] = f.get_buffer(nv * 16).to_float32_array()
		a[Mesh.ARRAY_INDEX] = f.get_buffer(nf * 12).to_int32_array()
		# The shader paints pores, feathers and scales on by rest position: UV = x, y; UV2 = z, material; CUSTOM0 = rest normal.
		var mt := f.get_buffer(nv * 4).to_float32_array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array(); var rn := PackedFloat32Array()
		uv.resize(nv); uv2.resize(nv); rn.resize(nv * 4); var ao := f.get_buffer(nv * 4).to_float32_array(); var cr := f.get_buffer(nv * 4).to_float32_array()
		for i in nv:
			var p: Vector3 = a[Mesh.ARRAY_VERTEX][i]; var q: Vector3 = a[Mesh.ARRAY_NORMAL][i]
			uv[i] = Vector2(p.x, p.y); uv2[i] = Vector2(p.z, mt[i]); rn[i * 4] = q.x; rn[i * 4 + 1] = q.y; rn[i * 4 + 2] = q.z; rn[i * 4 + 3] = cr[i]; cols[i].a = ao[i]
		a[Mesh.ARRAY_COLOR] = cols # with the baked shadowing in alpha; the fine creases are in CUSTOM0.w
		a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_TEX_UV2] = uv2; a[Mesh.ARRAY_CUSTOM0] = rn
		var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		print(id, " ", ResourceSaver.save(m, "res://assets/%s.res" % id, ResourceSaver.FLAG_COMPRESS))
	quit()

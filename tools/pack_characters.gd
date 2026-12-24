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
		var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		print(id, " ", ResourceSaver.save(m, "res://assets/%s.res" % id, ResourceSaver.FLAG_COMPRESS))
	quit()

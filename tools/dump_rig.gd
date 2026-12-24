extends SceneTree
## Writes the rest skeleton and the surfer mesh as JSON for tools/make_characters.py.
func _initialize() -> void:
	var r: Node = load("res://assets/surfer.fbx").instantiate()
	var sk: Skeleton3D = r.find_children("*", "Skeleton3D", true, false)[0]
	var o := {"bones": {}, "mesh": []}
	for i in sk.get_bone_count():
		var g := sk.get_bone_global_rest(i).origin
		o.bones[sk.get_bone_name(i)] = [i, sk.get_bone_parent(i), g.x, g.y, g.z]
	for m: MeshInstance3D in r.find_children("*", "MeshInstance3D", true, false):
		var a := m.mesh.surface_get_arrays(0)
		print(m.name, " verts ", a[0].size(), " xf ", m.transform, " surfaces ", m.mesh.get_surface_count(), " aabb ", m.mesh.get_aabb(), " skinbinds ", m.skin.get_bind_count(), " bones/vert ", a[Mesh.ARRAY_BONES].size() / a[0].size())
		var v := []
		for p in a[0]: v.append([p.x, p.y, p.z])
		o.mesh.append(v)
	FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE).store_string(JSON.stringify(o))
	quit()

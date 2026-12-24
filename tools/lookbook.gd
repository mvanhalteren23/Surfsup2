extends SceneTree
## Menu shot of each character, plus a turntable: ... --script tools/lookbook.gd -- <dir>
var g: Node
var n := 0
var out := "build/look"
var ids := ["kai", "dot", "chomp"]
var cam := Camera3D.new()
var strip: Image
func _initialize() -> void:
	if OS.get_cmdline_user_args().size() > 0: out = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out); g = load("res://main.tscn").instantiate(); root.add_child(g); root.add_child(cam); cam.fov = 30
func _process(_d: float) -> bool:
	n += 1
	if n < 30: return false
	var k := n - 30; var c := k / 60; var f := k % 60
	if c >= 3: quit(); return false
	if f == 0: g.hud.picks["who"] = ids[c]; g.hud.refresh_menu(); g.hud.picked.emit(); g.hud.visible = true; g.cam.make_current(); strip = Image.create(2400, 480, false, Image.FORMAT_RGB8)
	if f == 20: root.get_texture().get_image().save_png("%s/menu_%s.png" % [out, ids[c]]); g.hud.visible = false
	if f >= 24 and (f - 24) % 5 == 0 and (f - 24) / 5 < 6:
		var i := (f - 24) / 5; var a := i * TAU / 6 + 0.5
		var t: Vector3 = g.sim.pos + Vector3(0, 0.95, 0) if i != 0 else g.sim.pos + Vector3(0, 1.48, 0)
		cam.position = t + Vector3(sin(a) * 4.4, 0.35, cos(a) * 4.4) * (1.0 if i != 0 else 0.42); cam.look_at(t); cam.make_current()
	if f >= 27 and (f - 27) % 5 == 0 and (f - 27) / 5 < 6:
		var im := root.get_texture().get_image(); im = im.get_region(Rect2i(im.get_width() / 2 - 300, 0, 600, 720)); im.convert(Image.FORMAT_RGB8); im.resize(400, 480)
		strip.blit_rect(im, Rect2i(0, 0, 400, 480), Vector2i((f - 27) / 5 * 400, 0))
		if (f - 27) / 5 == 5: strip.save_png("%s/turn_%s.png" % [out, ids[c]])
	return false

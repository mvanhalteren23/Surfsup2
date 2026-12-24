extends "res://tools/touch_test.gd"
## Films the real game while two thumbs carve up and down. -- <out.png> [character]
var strip := Image.create(1920, 1440, false, Image.FORMAT_RGB8)
var k := 0
var wait := 0
func _process(_d: float) -> bool:
	n += 1
	if n < 25: return false
	if n == 25: g.set_process(false); if_who(); begin(); return false
	if wait > 0:
		wait -= 1
		if wait == 0:
			var im := root.get_texture().get_image(); im.convert(Image.FORMAT_RGB8); im.resize(640, 360)
			strip.blit_rect(im, Rect2i(0, 0, 640, 360), Vector2i((k % 3) * 640, (k / 3) * 360)); k += 1
			if k == 12: strip.save_png(OS.get_cmdline_user_args()[0]); quit()
		return false
	for i in 20:
		thumbs(t / 60.0)
		g.touch._process(1.0 / 60.0); g._process(1.0 / 60.0); t += 1
	wait = 3
	return false

func if_who() -> void:
	if OS.get_cmdline_user_args().size() > 1: g.hud.picks["who"] = OS.get_cmdline_user_args()[1]

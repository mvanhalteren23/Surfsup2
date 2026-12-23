extends SceneTree
## Plays the whole game with real touch events, the way a thumb does, and reports what the player sees.
var g: Node
var n := 0
var idx := 0
var t := 0
var lo := 9.0
var hi := -9.0
var ylo := 9999.0
var yhi := -9999.0
## [name, thumb direction on screen as a function of time]
var plays := [
	["thumb up / down every 1.0 s", func(s): return Vector2(0, -1) if fmod(s, 2.0) >= 1.0 else Vector2(0, 1)],
	["thumb up / down every 0.6 s", func(s): return Vector2(0, -1) if fmod(s, 1.2) >= 0.6 else Vector2(0, 1)],
	["gentle thumb, half way", func(s): return Vector2(0, -0.5) if fmod(s, 2.0) >= 1.0 else Vector2(0, 0.5)],
	["thumb right / left every 1.0 s", func(s): return Vector2(1, 0) if fmod(s, 2.0) >= 1.0 else Vector2(-1, 0)],
	["no touch at all", func(_s): return Vector2.ZERO],
	["hold up", func(_s): return Vector2(0, -1)],
	["hold down", func(_s): return Vector2(0, 1)],
	["hold left", func(_s): return Vector2(-1, 0)],
	["hold right", func(_s): return Vector2(1, 0)],
]
func _initialize() -> void:
	g = load("res://main.tscn").instantiate(); root.add_child(g)
func touch(on: bool, p: Vector2) -> void:
	var e := InputEventScreenTouch.new(); e.index = 0; e.pressed = on; e.position = p; root.push_input(e, true)
func begin() -> void:
	g.hud.show_menu(false); g.hud.picks = {"break": "REEF", "size": 1.0, "tide": 0.5, "wind": -0.6, "hour": 8.5}
	g.start_session(g.hud.picks); g.lineup.start("REEF", 1.0, 0.5, -0.6, 8.5, 5); g._sit_at_peak()
	var w: Wave = g.lineup.wave
	g.lineup.advance(w._reef(w.t_break, w.shift + 20.0) - 1.2 * 0.7 - w.time)
	g.sim.start_riding(w.shift + 20.0, 0.5, 8.0); g.cam.reset(); g._prev = g._snap()
	t = 0; lo = 9.0; hi = -9.0; ylo = 9999.0; yhi = -9999.0
	touch(true, Vector2(260, 460))
func _process(_d: float) -> bool:
	n += 1
	if n < 5: return false
	if n == 5: g.set_process(false); begin(); return false
	var s := t / 60.0
	var d: Vector2 = plays[idx][1].call(s)
	var e := InputEventScreenDrag.new(); e.index = 0; e.position = Vector2(260, 460) + d * 80.0; root.push_input(e, true)
	g.touch._process(1.0 / 60.0); g._process(1.0 / 60.0); t += 1
	if g.sim.mode in [BoardSim.Mode.RIDE, BoardSim.Mode.AIR] and s > 0.8:
		lo = minf(lo, g.sim.height_frac()); hi = maxf(hi, g.sim.height_frac())
		var y: float = g.cam.unproject_position(g.sim.pos).y; ylo = minf(ylo, y); yhi = maxf(yhi, y)
	if g.sim.mode >= BoardSim.Mode.WIPEOUT or s > 25.0:
		print("%-32s face used %3.0f%%  moves %3.0f px on screen  %s after %.1f s" % [plays[idx][0], (hi - lo) * 100, yhi - ylo, g.sim.wipe_reason if g.sim.wipe_reason != "" else ("still riding" if s > 25.0 else "rode out"), s])
		touch(false, Vector2(260, 460)); idx += 1
		if idx >= plays.size(): quit(); return false
		begin()
	return false

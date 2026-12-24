class_name Sounds
extends Node
## Loops that follow the ride (speed, tube, air, how close the break is) plus one-shots.

const LOOPS := ["ocean", "rush", "tube", "wind", "break", "rain", "gale"]
var weather := "clear"
## [seconds until heard, loudness]
var _rumbles: Array = []
var muted := false
var _loops := {}
var _pool: Array[AudioStreamPlayer] = []
var _i := 0
var _cache := {}


func _ready() -> void:
	for n in LOOPS:
		var s: AudioStreamOggVorbis = load("res://assets/sfx/%s.ogg" % n)
		s.loop = true
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_db = -60.0
		add_child(p)
		p.play()
		_loops[n] = p
	for i in 8:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)


func shot(n: String, vol := 1.0, pitch := 1.0) -> void:
	if muted or vol < 0.02:
		return
	if n in ["paddle", "carve"]:
		n += str(randi() % 3)
	if not _cache.has(n):
		_cache[n] = load("res://assets/sfx/%s.ogg" % n)
	var p := _pool[_i]
	_i = (_i + 1) % _pool.size()
	p.stream = _cache[n]
	p.volume_db = linear_to_db(vol)
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.play()


func sync(sim: BoardSim, dt: float, paused: bool) -> void:
	var riding := sim.mode == BoardSim.Mode.RIDE
	var sp := clampf((sim.speed_water - 3.0) / 13.0, 0.0, 1.0)
	var h := sim.wave.height_at(sim.pos.z)
	# How close the falling lip and whitewater are.
	var roar := smoothstep(-3.5, 0.8, sim.tau) * clampf(1.2 - absf(sim.pos.x) / (h * 6.0), 0.0, 1.0)
	if sim.mode == BoardSim.Mode.WAIT:
		roar *= 0.7
	_level("ocean", 0.55 - 0.25 * sp, 1.0, dt, paused)
	_level("rush", (0.10 + 0.55 * sp + 0.25 * clampf(absf(sim.side_g) * 0.4, 0, 1)) if riding else 0.0, 0.75 + 0.6 * sp, dt, paused)
	_level("tube", 0.95 if sim.in_tube else 0.0, 1.0, dt, paused)
	_level("wind", 0.55 if sim.mode == BoardSim.Mode.AIR else 0.15 * sp * float(riding), 0.9 + 0.4 * sp, dt, paused)
	_level("rain", {"rain": 0.42, "storm": 0.55}.get(weather, 0.0) * (0.45 if sim.in_tube else 1.0), 1.0, dt, paused)
	_level("gale", (0.32 + 0.55 * sim.wave.gust_now()) if weather == "storm" else 0.0, 0.9 + 0.35 * sim.wave.gust_now(), dt, paused)
	for i in range(_rumbles.size() - 1, -1, -1):
		_rumbles[i][0] -= dt
		if _rumbles[i][0] <= 0.0:
			if not paused:
				shot("thunder%d" % (randi() % 2), 0.45 + 0.5 * _rumbles[i][1], 0.85 + 0.2 * _rumbles[i][1])
			_rumbles.remove_at(i)
	_level("break", roar * (0.45 if sim.in_tube else 0.7), 0.9 + 0.15 * minf(1.0, 3.6 / h), dt, paused)


func thunder(delay: float, power: float) -> void:
	_rumbles.append([delay, power])


func _level(n: String, v: float, pitch: float, dt: float, paused: bool) -> void:
	var p: AudioStreamPlayer = _loops[n]
	var want := 0.0 if muted or paused else v
	p.volume_db = linear_to_db(maxf(0.001, lerpf(db_to_linear(p.volume_db), want, 1.0 - exp(-7.0 * dt))))
	p.pitch_scale = lerpf(p.pitch_scale, pitch, 1.0 - exp(-5.0 * dt))

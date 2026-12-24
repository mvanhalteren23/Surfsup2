class_name Lineup
extends RefCounted
## The ocean over a whole session: sets, lulls, and slowly changing tide and wind.
## World axes: x toward the beach from the reef marker, z down the line. Everything comes from `day_seed`.

var day_seed := 1
var break_id := "REEF"
var size := 1.0
var tide := 0.4
var wind := -0.3
var hour := 7.0
var time := 0.0
## Upcoming waves, soonest first: {t, size, shift, n, of}. waves[0] is the one the view and sim use.
var waves: Array = []
var wave := Wave.new()

## The daily challenge: the same wave over and over, tide and wind held still.
var daily := {}

var _rng := RandomNumberGenerator.new()
var _next_t := 0.0
var _rising := true
var _tide0 := 0.4
var _wind0 := -0.3


func start(p_break: String, p_size: float, p_tide: float, p_wind: float, p_hour: float, p_seed: int) -> void:
	if p_break != Daily.ID:
		daily = {}
	break_id = p_break
	size = p_size
	_tide0 = p_tide
	_wind0 = p_wind
	hour = p_hour
	day_seed = p_seed
	_rng.seed = p_seed
	_rising = _rng.randf() < 0.5
	time = 0.0
	waves.clear()
	_next_t = 11.0
	_drift()
	while waves.size() < 5:
		_add_set()
	_use(waves[0])


func start_daily(d: Dictionary) -> void:
	daily = d
	Wave.daily_spec = {"height": d["height"], "sections": d["sections"]}
	start(Daily.ID, 1.0, d["tide"], d["wind"], d["hour"], d["day"])


## A set: three to five waves, usually building to the biggest one near the end, then a lull.
func _add_set() -> void:
	if not daily.is_empty():
		waves.append({"t": _next_t, "size": 1.0, "shift": 0.0, "n": 1, "of": 1})
		_next_t += 15.0
		return
	var n := _rng.randi_range(3, 5)
	var big := _rng.randi_range(1, n - 1)
	for i in n:
		waves.append({
			"t": _next_t,
			"size": size * (_rng.randf_range(1.08, 1.24) if i == big else _rng.randf_range(0.80, 1.02)),
			"shift": _rng.randf_range(-8.0, 26.0),
			"n": i + 1,
			"of": n,
		})
		_next_t += _rng.randf_range(11.0, 14.0)
	_next_t += _rng.randf_range(4.0, 9.0)


func _drift() -> void:
	if not daily.is_empty():
		tide = _tide0
		wind = _wind0
		return
	# A tide every ten minutes or so of play, and wind that slowly comes round.
	var t := time / 600.0
	tide = clampf(0.5 + 0.5 * sin(asin(clampf(_tide0 * 2.0 - 1.0, -1.0, 1.0)) + (t if _rising else -t) * PI), 0.0, 1.0)
	wind = clampf(_wind0 + 0.25 * sin(time * 0.006 + day_seed), -1.0, 1.0)


func _use(w: Dictionary) -> void:
	wave = Wave.new()
	wave.shift = w["shift"]
	wave.load_break(break_id, w["size"], tide, wind)
	wave.time = time - float(w["t"])
	wave.gusts = float(daily.get("gusts", 0.0))


func current() -> Dictionary:
	return waves[0]


## World x of the crest right now.
func crest_x() -> float:
	return wave.break_x() + wave.speed * wave.time


func advance(dt: float) -> void:
	time += dt
	wave.time += dt
	_drift()


## Drop the wave that has gone by and move on to the next.
func next_wave() -> void:
	waves.pop_front()
	while waves.size() < 6:
		_add_set()
	_use(waves[0])


## Skip ahead so the next wave is `secs` away. Used after a ride, instead of a long paddle back out.
func skip_to_next(secs: float) -> void:
	next_wave()
	var jump: float = float(waves[0]["t"]) - secs - time
	if jump > 0.0:
		advance(jump)
		_use(waves[0])


## Waves behind the current one, in its frame.
func swells() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(1, mini(5, waves.size())):
		var d: float = -(float(waves[i]["t"]) - float(waves[0]["t"])) * wave.speed
		out.append(Vector2(d, float(waves[i]["size"]) * float(Wave.spec(break_id)["height"]) * 0.74))
	return out


## The best place to sit for the current wave.
func takeoff_spot() -> Vector2:
	var z: float = wave.shift + 8.0
	return Vector2(wave.takeoff_x(z), z)


## Seconds until the current wave reaches world x.
func eta(x: float) -> float:
	return (x - crest_x()) / wave.speed


static func feet(p_break: String, s: float) -> int:
	return roundi(float(Wave.spec(p_break)["height"]) * s * 3.28)


func tide_name() -> String:
	var dirn := "rising" if _rising else "falling"
	return ("Low" if tide < 0.33 else ("Mid" if tide < 0.67 else "High")) + " tide, " + dirn


func wind_name() -> String:
	if wind < -0.55: return "Strong offshore"
	if wind < -0.12: return "Light offshore"
	if wind < 0.15: return "Glassy"
	return "Onshore" if wind < 0.6 else "Strong onshore"

class_name RideScore
extends RefCounted
## Points for one ride. Fed the sim's own events, so the same ride always scores the same.
## Doing the same thing over and over is worth less each time; mixing it up keeps it fresh.

var points := 0.0
var parts := {"ride": 0.0, "turns": 0.0, "tubes": 0.0, "airs": 0.0, "bonus": 0.0}
var finished := false
## Rough weather pays more.
var mult := 1.0
var _dist := 0.0
var _seen := {}


func _fresh(kind: String) -> float:
	var n: int = _seen.get(kind, 0)
	_seen[kind] = n + 1
	return maxf(0.25, pow(0.82, n))


func _add(part: String, p: float) -> int:
	p *= mult
	parts[part] += p
	points += p
	return roundi(p)


## Returns what this event was worth.
func feed(e: Array) -> int:
	match e[0]:
		"turn":
			# [arc in radians, hardest side load in g, how high on the face]
			var kind := "cutback" if e[1] > 2.5 else ("bottom" if e[3] < 0.35 else ("top" if e[3] > 0.68 else "carve"))
			return _add("turns", (40.0 + 45.0 * minf(e[2], 3.0) + (40.0 if kind == "top" or kind == "cutback" else 0.0)) * _fresh(kind))
		"tube":
			return _add("tubes", (120.0 + 260.0 * minf(e[1], 8.0)) * _fresh("tube"))
		"air":
			var spins := int(round(e[2] / 180.0))
			return _add("airs", (70.0 + 90.0 * minf(e[1], 2.0) + 150.0 * spins) * (1.0 if e[3] else 0.4) * _fresh("air%d" % spins))
		"peak":
			return _add("airs", (30.0 + 50.0 * minf(e[1], 6.0)) * _fresh("peak"))
		"finish":
			if e[1] in ["kicked_out", "channel"]:
				finished = true
				return _add("bonus", 300.0)
	return 0


func sync_distance(d: float) -> void:
	if d > _dist:
		_add("ride", (d - _dist) * 2.0)
		_dist = d


func total() -> int:
	return roundi(points)

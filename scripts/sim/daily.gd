class_name Daily
extends RefCounted
## One wave a day, made from the date alone: everybody who opens the game on the same date gets the same
## reef, swell, tide, wind, light and goals. No server needed.

const ID := "DAILY"
## 23 December 2026 is wave number 1.
const FIRST_DAY := 20810

## style: [height range m, peel speed range m/s, hollowness range, sections, goal kinds, what it's like]
const STYLES := {
	"barrel": [Vector2(5.0, 6.2), Vector2(6.0, 6.7), Vector2(0.80, 1.0), Vector2i(4, 5), ["tube", "distance", "turns"], "Hollow and clean. Wait for it, then hide"],
	"racetrack": [Vector2(4.6, 5.8), Vector2(6.9, 7.5), Vector2(0.45, 0.65), Vector2i(3, 5), ["speed", "distance", "airs"], "It won't wait for you. Pump and go"],
	"wall": [Vector2(4.6, 6.0), Vector2(5.7, 6.4), Vector2(0.25, 0.42), Vector2i(3, 5), ["turns", "airs", "distance"], "Long open face, made for big turns"],
	"playground": [Vector2(4.4, 5.8), Vector2(5.8, 6.9), Vector2(0.20, 0.95), Vector2i(5, 7), ["tube", "airs", "turns", "speed"], "Changes every fifty metres. Stay awake"],
	"cruiser": [Vector2(3.6, 4.5), Vector2(5.0, 5.6), Vector2(0.10, 0.25), Vector2i(2, 4), ["turns", "distance", "finish"], "Soft and friendly. Style counts"],
	"heavy": [Vector2(6.6, 7.6), Vector2(6.5, 7.1), Vector2(0.60, 0.90), Vector2i(3, 5), ["speed", "distance", "finish"], "As big as it gets. Just make it"],
}
const FIRST := ["Glass", "Salt", "Thunder", "Kelp", "Ghost", "Copper", "Raven", "Driftwood", "Granite", "Lantern", "Foghorn", "Cedar", "Otter", "Anchor", "Pepper", "Moon", "Whale", "Rust", "Silver", "Storm", "Barnacle", "Ember", "Osprey", "Marble"]
const LAST := {
	"barrel": ["Cathedral", "Keyhole", "Tunnel", "Vault"],
	"racetrack": ["Express", "Runway", "Slingshot", "Sprint"],
	"wall": ["Canvas", "Wall", "Ledge", "Ribbon"],
	"playground": ["Jumble", "Playground", "Riddle", "Sampler"],
	"cruiser": ["Porch", "Lullaby", "Stroll", "Hammock"],
	"heavy": ["Giant", "Hammer", "Mountain", "Bully"],
}


## kind: [chance in 100, name, what to expect, score multiplier]
const WEATHER := {
	"storm": [20, "STORM", "Bigger, rougher, and the gusts shove you. Points x1.3", 1.3],
	"rain": [12, "Rain", "Grey and wet. Points x1.1", 1.1],
	"fog": [10, "Fog", "You won't see the next section coming. Points x1.1", 1.1],
	"clear": [58, "", "", 1.0],
}


static func weather(day: int) -> String:
	var r := RandomNumberGenerator.new()
	r.seed = day * 6101 + 90001
	for i in 3:
		r.randi()
	var roll := r.randi_range(0, 99)
	for k in WEATHER:
		roll -= int(WEATHER[k][0])
		if roll < 0:
			return k
	return "clear"


## Days since 1970 on this phone's calendar. A new wave comes at local midnight.
static func today() -> int:
	var d := Time.get_date_dict_from_system()
	return int(Time.get_unix_time_from_datetime_dict({"year": d.year, "month": d.month, "day": d.day, "hour": 0, "minute": 0, "second": 0}) / 86400.0)


static func number(day: int) -> int:
	return day - FIRST_DAY + 1


static func make(day: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = day * 7919 + 104729
	for i in 4:
		r.randi()
	# Saturdays are always big (1 January 1970 was a Thursday). Never the same style two days running.
	var style := _style(day)
	var s: Array = STYLES[style]
	var height := r.randf_range(s[0].x, s[0].y)
	var tide := r.randf_range(0.30, 0.70)
	var wind: float = [-0.65, -0.4, -0.25, -0.05, 0.25][r.randi_range(0, 4)]
	if style in ["barrel", "heavy"]:
		wind = minf(wind, -0.2)
	var hour: float = [6.4, 7.4, 8.8, 10.5, 12.5, 15.0, 16.8, 18.0, 18.7][r.randi_range(0, 8)]
	# The reef: a run of sections, each its own speed, size and shape.
	var n := r.randi_range(s[3].x, s[3].y)
	var pace := sqrt(height / 5.4)
	var sections := []
	var z := 0.0
	for i in n:
		z += r.randf_range(38.0, 70.0) + (20.0 if n < 4 else 0.0)
		var hol := r.randf_range(s[2].x, s[2].y)
		if style == "playground":
			hol = r.randf_range(0.75, 0.98) if i % 2 == 1 else r.randf_range(0.18, 0.42)
		if i == 0:
			# Everyone gets a fair chance to stand up.
			hol = minf(hol, 0.50)
		var peel := r.randf_range(s[1].x, s[1].y) * pace * (0.94 if i == 0 else 1.0)
		sections.append([snappedf(z, 1.0), snappedf(peel, 0.01), snappedf(r.randf_range(0.93, 1.08), 0.01), snappedf(hol, 0.01)])
	var length: float = sections[-1][0]
	var out := {
		"day": day, "number": number(day), "style": style, "blurb": s[5],
		"name": "%s %s" % [FIRST[r.randi_range(0, FIRST.size() - 1)], LAST[style][r.randi_range(0, 3)]],
		"height": snappedf(height, 0.01), "sections": sections, "length": length,
		"tide": tide, "wind": wind, "hour": hour,
	}
	var sky := weather(day)
	out["weather"] = sky
	out["mult"] = WEATHER[sky][3]
	out["gusts"] = 0.0
	if sky == "storm":
		out["height"] = snappedf(minf(height * 1.12, maxf(height, 6.9)), 0.01)
		out["gusts"] = 0.8
		# A gale: up the face where it needs to stay hollow, onto it everywhere else.
		out["wind"] = -0.9 if style in ["barrel", "playground", "heavy"] else 0.42
	elif sky == "fog":
		out["wind"] = -0.05
	# Two goals that suit the wave, then a score to chase.
	var kinds: Array = s[4].duplicate()
	var goals := []
	for i in 2:
		var k: String = kinds.pop_at(r.randi_range(0, kinds.size() - 1))
		goals.append(_goal(k, out, i))
	goals.append({"kind": "score", "need": snappedf(_par(out), 50.0)})
	out["goals"] = goals
	return out


static func _style(day: int) -> String:
	if (day + 4) % 7 == 6:
		return "heavy"
	var pool := ["barrel", "wall", "playground", "racetrack", "cruiser"]
	# A shuffled run of five, reshuffled every five days, so the week never repeats itself.
	var r := RandomNumberGenerator.new()
	r.seed = (day / 5) * 31337 + 7
	for i in range(4, 0, -1):
		var j := r.randi_range(0, i)
		var t: String = pool[i]
		pool[i] = pool[j]
		pool[j] = t
	return pool[day % 5]


## What a casual rider manages on each style, from tools/daily_check.gd: score on 250 m, turns per 100 m, airs.
const TYPICAL := {
	"barrel": [2850.0, 3.2, 3.0], "racetrack": [3400.0, 4.9, 8.0], "wall": [3500.0, 5.7, 7.0],
	"playground": [3150.0, 4.2, 7.0], "cruiser": [2900.0, 9.0, 0.0], "heavy": [2800.0, 3.7, 5.0],
}


## tier 0 is a warm-up, tier 1 takes a good ride.
static func _goal(kind: String, w: Dictionary, tier: int) -> Dictionary:
	var length: float = w["length"]
	var usual: Array = TYPICAL[w["style"]]
	match kind:
		"tube":
			return {"kind": kind, "need": 0.5 if tier == 0 else 1.0}
		"turns":
			return {"kind": kind, "need": float(maxi(3, roundi(length * 0.01 * usual[1] * (0.85 if tier == 0 else 1.1))))}
		"airs":
			return {"kind": kind, "need": float(maxi(1, roundi(usual[2] * (0.35 if tier == 0 else 0.9))))}
		"speed":
			return {"kind": kind, "need": float(roundi((63.0 if tier == 0 else 69.0) * sqrt(float(w["height"]) / 5.4)))}
		"distance":
			return {"kind": kind, "need": snappedf(length * (0.70 if tier == 0 else 0.92), 5.0)}
		_:
			return {"kind": "finish", "need": 1.0}


static func _par(w: Dictionary) -> float:
	return float(TYPICAL[w["style"]][0]) * pow(float(w["length"]) / 250.0, 0.75) * 1.18


static func goal_text(g: Dictionary) -> String:
	var n: float = g["need"]
	match g["kind"]:
		"tube": return "Stay in the tube for %s" % ("half a second" if n < 0.9 else "a full second")
		"turns": return "Do %d turns in one ride" % n
		"airs": return "Land %d clean air%s" % [n, "" if n == 1.0 else "s"]
		"speed": return "Reach %d km/h" % n
		"distance": return "Ride %d metres" % n
		"score": return "Score %d points" % n
	return "Ride it all the way to the end"


static func met(g: Dictionary, sim: BoardSim, score: RideScore) -> bool:
	var n: float = g["need"]
	match g["kind"]:
		"tube": return sim.tube_best >= n
		"turns": return sim.turns >= n
		"airs": return sim.clean_airs >= n
		"speed": return sim.top_speed * 3.6 >= n
		"distance": return sim.distance >= n
		"score": return score.total() >= n
	return score.finished


## Days in a row with at least one goal, counting today only once it's earned.
static func streak(log: Dictionary, day: int) -> int:
	var d := day if _earned(log, day) else day - 1
	var n := 0
	while _earned(log, d):
		n += 1
		d -= 1
	return n


static func _earned(log: Dictionary, day: int) -> bool:
	return log.has(day) and int(log[day].get("goals", 0)) != 0


static func stars(mask: int) -> int:
	return (mask & 1) + ((mask >> 1) & 1) + ((mask >> 2) & 1)


static func share_text(w: Dictionary, rec: Dictionary, run: int) -> String:
	var n := stars(int(rec.get("goals", 0)))
	return "Dawn Patrol #%d: %s\n%s  %d points\n%d ft faces, %d day streak" % [w["number"], w["name"], "★".repeat(n) + "☆".repeat(3 - n), int(rec.get("best", 0)), roundi(float(w["height"]) * 3.28), run]

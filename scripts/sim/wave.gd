class_name Wave
extends RefCounted
## The one and only wave model. Physics samples these tables on the CPU and the water shader samples
## the very same tables as textures, so what you see is always what you ride.
##
## Everything lives in the WAVE FRAME: x = 0 is the crest, +x is toward the beach, +z is down the line
## (the way the wave peels), y = 0 is the trough. The wave runs at `speed` toward the beach, so in this
## frame still water streams toward the wave, up the face and over the back.
##
## A slice of the wave at z goes through a life: swell -> steepens -> lip throws -> tube -> whitewater.
## tau is where it is in that life, in units of sqrt(H/g). tau = 0 is the moment the lip starts to throw.
## When each slice breaks comes from the reef: `t_break[z]`.

const G := 9.81
const TAU_MIN := -10.0
const TAU_MAX := 14.0
const NT := 97
const TAU_STEP := (TAU_MAX - TAU_MIN) / float(NT - 1)
## Points on the rideable surface: back of the wave -> crest -> face -> trough -> flats.
const NQ := 72
const Q_CREST := 22
const Q_TROUGH := 54
## Points on the thrown lip (outside then inside), drawn and collided but not ridden.
const NJ := 20
const BACK := 12.0
const FLAT := 14.0
## Lip launch speed in units of sqrt(gH) for a soft and a hollow wave.
const JET := [0.55, 1.02]
const TAU_LAND := 1.41

const REEF_N := 640
const REEF_Z0 := -120.0
const REEF_DZ := 1.0

var height := 2.3
var speed := 7.2
var time := 0.0
var name := ""
var ride_length := 220.0

## Moves the whole break along the line: every wave peaks somewhere slightly different.
var shift := 0.0
## Surface bumps from the wind (m).
var chop := 0.0
var wind := 0.0

static var _tab: Array[PackedFloat32Array] = []
static var _jet: Array[PackedFloat32Array] = []
var t_break := PackedFloat32Array()
var h_reef := PackedFloat32Array()
var hollow := PackedFloat32Array()


func _init() -> void:
	if not _tab.is_empty():
		return
	for k in 2:
		_tab.append(_bake_surface(float(k)))
		_jet.append(_bake_jet(float(k)))


# ---------- reef: when, how big and how hollow the wave breaks along the line ----------

## `sections`: array of [z_end, peel_speed, height_scale, hollowness]. Values blend between sections.
func build_reef(p_height: float, sections: Array, p_name: String) -> void:
	name = p_name
	height = p_height
	# Fast enough that the crest water has not overtaken the wave (c^2 > 2 g H), as in a real wave.
	speed = sqrt(2.0 * G * height * 1.18)
	ride_length = float(sections[-1][0])
	t_break.resize(REEF_N)
	h_reef.resize(REEF_N)
	hollow.resize(REEF_N)
	var peel := PackedFloat32Array()
	peel.resize(REEF_N)
	for i in REEF_N:
		var z := REEF_Z0 + i * REEF_DZ
		var a := _section_at(sections, z)
		peel[i] = a.x
		h_reef[i] = a.y
		hollow[i] = a.z
		if z < 0.0:
			h_reef[i] = lerpf(h_reef[i], 0.55, smoothstep(-20.0, -90.0, z))
		# Past the end of the reef is deep channel: the wave fattens and fades.
		var fade := smoothstep(ride_length - 25.0, ride_length + 40.0, z)
		h_reef[i] *= lerpf(1.0, 0.45, fade)
		hollow[i] *= 1.0 - fade
	var i0 := int(-REEF_Z0 / REEF_DZ)
	t_break[i0] = 0.0
	for i in range(i0 + 1, REEF_N):
		var z := REEF_Z0 + i * REEF_DZ
		t_break[i] = t_break[i - 1] + REEF_DZ / peel[i] + 0.35 * smoothstep(ride_length, ride_length + 30.0, z)
	for i in range(i0 - 1, -1, -1):
		t_break[i] = t_break[i + 1] + REEF_DZ / 11.0


func _section_at(sections: Array, z: float) -> Vector3:
	var cur := Vector3(sections[0][1], sections[0][2], sections[0][3])
	var start := 0.0
	for i in range(1, sections.size()):
		start = float(sections[i - 1][0])
		var nxt := Vector3(sections[i][1], sections[i][2], sections[i][3])
		cur = cur.lerp(nxt, smoothstep(start - 9.0, start + 9.0, z))
	return cur


func _reef(arr: PackedFloat32Array, z: float) -> float:
	var f := clampf((z - shift - REEF_Z0) / REEF_DZ, 0.0, REEF_N - 1.001)
	var i := int(f)
	return lerpf(arr[i], arr[i + 1], f - i)


func height_at(z: float) -> float:
	return height * _reef(h_reef, z)


func hollow_at(z: float) -> float:
	return _reef(hollow, z)


func tau_at(z: float) -> float:
	return (time - _reef(t_break, z)) / sqrt(height_at(z) / G)


## Local speed the break is running down the line (m/s).
func peel_at(z: float) -> float:
	return 2.0 / maxf(0.02, _reef(t_break, z + 1.0) - _reef(t_break, z - 1.0))


## z of the point where the lip is just starting to throw.
func break_z() -> float:
	var lo := shift
	var hi := REEF_Z0 + REEF_N - 2.0
	for i in 14:
		var mid := (lo + hi) * 0.5
		if _reef(t_break, mid) < time:
			lo = mid
		else:
			hi = mid
	return lo


## 0 = clean water, 1 = full whitewater.
static func foam_from_tau(tau: float) -> float:
	return smoothstep(TAU_LAND + 0.9, TAU_LAND + 2.5, tau)


# ---------- sampling ----------

func _fetch(tab: PackedFloat32Array, cols: int, tau: float, col: float) -> Vector2:
	var tf := clampf((tau - TAU_MIN) / TAU_STEP, 0.0, NT - 1.001)
	var qf := clampf(col, 0.0, cols - 1.001)
	var ti := int(tf)
	var qi := int(qf)
	var ft := tf - ti
	var fq := qf - qi
	var a := (ti * cols + qi) * 2
	var b := a + cols * 2
	var w00 := (1.0 - ft) * (1.0 - fq)
	var w01 := (1.0 - ft) * fq
	var w10 := ft * (1.0 - fq)
	var w11 := ft * fq
	return Vector2(
		tab[a] * w00 + tab[a + 2] * w01 + tab[b] * w10 + tab[b + 2] * w11,
		tab[a + 1] * w00 + tab[a + 3] * w01 + tab[b + 1] * w10 + tab[b + 3] * w11
	)


func point(z: float, q: float) -> Vector3:
	var h := height_at(z)
	var tau := tau_at(z)
	var p := _fetch(_tab[0], NQ, tau, q).lerp(_fetch(_tab[1], NQ, tau, q), hollow_at(z)) * h
	return Vector3(p.x, p.y + chop_at(p.x, p.y, z), z)


## Wind chop, carried along with the water. The shader has the same three lines.
func chop_at(x: float, y: float, z: float) -> float:
	if chop <= 0.001:
		return 0.0
	var a := x - y * 1.15 + speed * time
	return chop * (0.6 * sin(z * 0.83 + a * 0.55) + 0.4 * sin(a * 1.15 - z * 0.47 + 1.3))


## Point on the thrown lip, j in 0..NJ-1 from the crest to the tip.
func jet_point(z: float, j: float) -> Vector2:
	var tau := tau_at(z)
	return _fetch(_jet[0], NJ, tau, j).lerp(_fetch(_jet[1], NJ, tau, j), hollow_at(z)) * height_at(z)


## Slides q along the slice until the surface point is square-on to `pos`.
func closest_q(pos: Vector3, q: float) -> float:
	var h := height_at(pos.z)
	var tau := tau_at(pos.z)
	var hol := hollow_at(pos.z)
	var r := Vector2(pos.x, pos.y) / h
	for i in 4:
		var a := _fetch(_tab[0], NQ, tau, q - 0.5).lerp(_fetch(_tab[1], NQ, tau, q - 0.5), hol)
		var b := _fetch(_tab[0], NQ, tau, q + 0.5).lerp(_fetch(_tab[1], NQ, tau, q + 0.5), hol)
		var d := b - a
		var dq := (r - (a + b) * 0.5).dot(d) / maxf(d.length_squared(), 1e-6)
		q = clampf(q + clampf(dq, -3.0, 3.0), 0.5, NQ - 1.5)
		if absf(dq) < 0.02:
			break
	return q


## Robust global search, for landings and placement.
func find_q(pos: Vector3) -> float:
	var best := 0.0
	var bd := INF
	for i in range(0, NQ, 2):
		var d := point(pos.z, i).distance_squared_to(pos)
		if d < bd:
			bd = d
			best = i
	return closest_q(pos, best)


## Wave-frame velocity of the water at the surface. From Bernoulli along the streamline: still water
## arrives at the wave's own speed, slows as it climbs the face and is nearly stopped at the crest.
func flow_speed(y: float, foam: float) -> float:
	var u2 := speed * speed - 2.0 * G * maxf(y, 0.0)
	return sqrt(maxf(u2, 0.06 * speed * speed)) * (1.0 - 0.75 * foam)


## True when `pos` is behind the falling curtain: the lip reaches out over and past it.
func in_tube(pos: Vector3) -> bool:
	var tau := tau_at(pos.z)
	if tau < 0.35 or tau > TAU_LAND + 1.5 or hollow_at(pos.z) < 0.25:
		return false
	var tip := jet_point(pos.z, NJ - 1)
	return tip.x > pos.x + 0.15 and tip.y < pos.y + 0.42 * height_at(pos.z)


# ---------- baking the life of a slice ----------

static func _lip_time(tau: float) -> float:
	return clampf(tau, 0.0, TAU_LAND)


func _bake_surface(hol: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(NT * NQ * 2)
	for ti in NT:
		var tau := TAU_MIN + ti * TAU_STEP
		var pts := _slice(tau, hol)
		for q in NQ:
			out[(ti * NQ + q) * 2] = pts[q].x
			out[(ti * NQ + q) * 2 + 1] = pts[q].y
	return out


func _slice(tau: float, hol: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(NQ)
	# Shoaling: the swell stands up as it feels the reef, then loses height once it has broken.
	var h := lerpf(0.74, 1.0, smoothstep(-9.0, -1.2, tau))
	var steep := smoothstep(-5.5, 0.2, tau)
	var pitch := smoothstep(-2.6, 0.1, tau)
	var bore := smoothstep(TAU_LAND + 0.7, TAU_LAND + 2.9, tau)
	h *= lerpf(1.0, lerpf(0.62, 0.40, smoothstep(4.0, 14.0, tau)), bore)
	var len_swell := lerpf(5.0, 2.3, steep)
	var len_pitch := lerpf(2.1, 1.55, hol) + 0.25 * smoothstep(0.0, TAU_LAND, tau)
	var curve := lerpf(1.55, 2.25, hol)
	for q in NQ:
		var p := Vector2.ZERO
		if q <= Q_CREST:
			var b := 1.0 - float(q) / Q_CREST
			var x := -BACK * b * b
			var w := lerpf(2.4, 1.5, steep)
			p = Vector2(x, h / (1.0 + pow(absf(x) / w, 2.2)) * (1.0 - smoothstep(0.8, 1.0, b)))
		elif q <= Q_TROUGH:
			var u := float(q - Q_CREST) / (Q_TROUGH - Q_CREST) # 0 crest .. 1 trough
			var hump := Vector2(len_swell * u, pow(0.5 + 0.5 * cos(PI * u), 1.15) * h)
			# Pitched face: near vertical at the top, a smooth bowl at the bottom.
			var ue := u * u * (3.0 - 2.0 * u) * 0.35 + u * 0.65
			var wall := Vector2(len_pitch * pow(ue, curve), pow(1.0 - ue, 1.35) * h)
			p = hump.lerp(wall, pitch)
			var foam := Vector2(1.9 * u, h * (1.0 - smoothstep(0.25, 1.0, u)))
			p = p.lerp(foam, bore)
		else:
			var f := float(q - Q_TROUGH) / (NQ - 1 - Q_TROUGH)
			var x0 := lerpf(lerpf(len_swell, len_pitch, pitch), 1.9, bore)
			p = Vector2(x0 + (FLAT - x0) * (0.25 * f + 0.75 * f * f), 0.0)
		pts[q] = p
	# Round off the joins so the board never hits a kink. The crest stays sharper once it pitches.
	for pass_i in 5:
		var prev := pts.duplicate()
		for q in range(1, NQ - 1):
			var k := 0.5
			if absi(q - Q_CREST) <= 1:
				k = lerpf(0.5, 0.12, pitch)
			pts[q] = prev[q].lerp((prev[q - 1] + prev[q + 1]) * 0.5, k)
	return pts


func _bake_jet(hol: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(NT * NJ * 2)
	for ti in NT:
		var tau := TAU_MIN + ti * TAU_STEP
		var crest := _slice(tau, hol)[Q_CREST]
		var age := _lip_time(tau)
		var gone := smoothstep(TAU_LAND + 0.9, TAU_LAND + 2.4, tau)
		var vj := lerpf(JET[0], JET[1], hol)
		for j in NJ:
			# Water thrown forward falls freely: the lip is a real ballistic arc.
			var a := age * float(j) / (NJ - 1)
			var p := crest + Vector2(vj * a, -0.5 * a * a * crest.y)
			p = p.lerp(Vector2(1.0, 0.25), gone)
			out[(ti * NJ + j) * 2] = p.x
			out[(ti * NJ + j) * 2 + 1] = maxf(p.y, 0.0)
	return out


# ---------- the same tables as textures for the shader ----------

func surface_image() -> Image:
	return _table_image(_tab, NQ)


func jet_image() -> Image:
	return _table_image(_jet, NJ)


func _table_image(tabs: Array[PackedFloat32Array], cols: int) -> Image:
	var data := tabs[0].duplicate()
	data.append_array(tabs[1])
	return Image.create_from_data(cols, NT * 2, false, Image.FORMAT_RGF, data.to_byte_array())


func reef_image() -> Image:
	var data := PackedFloat32Array()
	data.resize(REEF_N * 4)
	for i in REEF_N:
		data[i * 4] = t_break[i]
		data[i * 4 + 1] = h_reef[i]
		data[i * 4 + 2] = hollow[i]
	return Image.create_from_data(REEF_N, 1, false, Image.FORMAT_RGBAF, data.to_byte_array())


# ---------- breaks ----------

const BREAKS := {
	"REEF": {
		"height": 5.76,
		"sections": [[50.0, 6.0, 1.0, 0.45], [90.0, 6.8, 1.04, 0.95], [130.0, 6.4, 1.05, 0.45], [185.0, 8.2, 1.08, 1.0], [270.0, 6.4, 0.95, 0.40], [350.0, 7.8, 1.0, 0.85]],
	},
	"MELLOW": {
		"height": 4.32,
		"sections": [[100.0, 5.2, 1.0, 0.15], [230.0, 6.2, 1.0, 0.30], [350.0, 5.6, 0.95, 0.15]],
	},
}


## Storm gusts, 0 = none. They come and go with the wave's own clock, so every try gets the same ones.
var gusts := 0.0


func gust_now() -> float:
	if gusts <= 0.0:
		return 0.0
	return gusts * smoothstep(0.25, 0.8, sin(time * 1.25) * 0.6 + sin(time * 0.47 + 1.3) * 0.6)


## Today's challenge wave, in the same form as BREAKS. Set by Lineup.start_daily().
static var daily_spec := {}


static func spec(id: String) -> Dictionary:
	return daily_spec if id == Daily.ID else BREAKS[id]


## tide: 0 low .. 1 high. Low water makes it break harder, hollower and faster.
## wind: -1 strong offshore (clean, holds the lip up) .. +1 strong onshore (bumpy, crumbles).
func load_break(id: String, size_scale: float = 1.0, tide: float = 0.5, p_wind: float = -0.3) -> void:
	var b := spec(id)
	var secs := []
	for s in b["sections"]:
		secs.append([s[0], s[1] * (1.0 + (0.5 - tide) * 0.18), s[2],
			clampf(s[3] + (0.5 - tide) * 0.5 - (p_wind + 0.3) * 0.22, 0.0, 1.0)])
	build_reef(float(b["height"]) * size_scale, secs, id)
	wind = p_wind
	chop = 0.012 + 0.13 * maxf(p_wind, 0.0)


## World distance the crest sits from the reef's marker when the break starts. Bigger waves feel the
## bottom sooner, so they break further out.
func break_x() -> float:
	return -(height - float(spec(name)["height"])) * 6.0


## Where to sit (metres in front of the marker, + = toward the beach) for this wave to arrive at `z`
## steep enough to catch but not yet breaking.
func takeoff_x(z: float) -> float:
	var h := height_at(z)
	return break_x() + speed * (_reef(t_break, z) - 4.6 * sqrt(h / G)) + h * 1.9

class_name Atmosphere
extends Node3D
## Sky, sun and water colour for the time of day, and the weather on top of it.

const LOOKS := {
	# hour: top, horizon, under the sun, sun, cloud lit, cloud shade, sun height, energy, sky light, deep, mid, glow, haze
	6.0: [Color(0.17, 0.31, 0.56), Color(0.66, 0.66, 0.74), Color(1.0, 0.66, 0.42), Color(1.0, 0.68, 0.42), Color(1.0, 0.76, 0.60), Color(0.44, 0.45, 0.52), 0.15, 1.6, Color(0.50, 0.55, 0.63), Color(0.012, 0.13, 0.21), Color(0.03, 0.30, 0.36), Color(0.52, 0.90, 0.96), Color(0.72, 0.66, 0.68)],
	8.0: [Color(0.13, 0.35, 0.68), Color(0.68, 0.79, 0.88), Color(0.97, 0.86, 0.70), Color(1.0, 0.90, 0.76), Color(1.0, 0.95, 0.88), Color(0.50, 0.57, 0.68), 0.40, 2.0, Color(0.58, 0.68, 0.80), Color(0.008, 0.15, 0.24), Color(0.015, 0.34, 0.41), Color(0.60, 0.98, 0.90), Color(0.70, 0.78, 0.84)],
	12.0: [Color(0.07, 0.27, 0.64), Color(0.62, 0.78, 0.92), Color(0.80, 0.89, 0.96), Color(1.0, 0.97, 0.91), Color(1.0, 1.0, 0.99), Color(0.54, 0.62, 0.74), 0.95, 2.3, Color(0.64, 0.78, 0.92), Color(0.005, 0.17, 0.29), Color(0.01, 0.40, 0.48), Color(0.56, 1.0, 0.96), Color(0.66, 0.79, 0.90)],
	17.0: [Color(0.16, 0.33, 0.61), Color(0.70, 0.72, 0.76), Color(1.0, 0.80, 0.55), Color(1.0, 0.82, 0.58), Color(1.0, 0.84, 0.66), Color(0.50, 0.53, 0.60), 0.26, 1.8, Color(0.54, 0.58, 0.66), Color(0.010, 0.14, 0.21), Color(0.025, 0.31, 0.36), Color(0.50, 0.93, 0.98), Color(0.78, 0.72, 0.68)],
	19.0: [Color(0.13, 0.22, 0.46), Color(0.58, 0.54, 0.64), Color(1.0, 0.60, 0.34), Color(1.0, 0.62, 0.36), Color(1.0, 0.66, 0.48), Color(0.38, 0.38, 0.52), 0.10, 1.7, Color(0.46, 0.48, 0.62), Color(0.016, 0.11, 0.21), Color(0.04, 0.24, 0.34), Color(0.62, 0.88, 0.92), Color(0.66, 0.56, 0.58)],
}

## weather: grey it all goes toward, how much, sun left, sky light left, cloud lid, haze, rain, lightning a minute
const SKIES := {
	"clear": [Color(0.6, 0.65, 0.7), 0.0, 1.0, 1.0, 0.0, 0.00055, 0.0, 0.0],
	"rain": [Color(0.50, 0.55, 0.60), 0.72, 0.28, 0.80, 0.92, 0.0030, 0.6, 0.0],
	"fog": [Color(0.72, 0.75, 0.78), 0.80, 0.30, 0.92, 0.85, 0.0190, 0.0, 0.0],
	"storm": [Color(0.27, 0.31, 0.36), 0.86, 0.13, 0.56, 1.0, 0.0044, 1.0, 9.0],
}
const EXPOSURE := 1.12

## 0..1, for the water and the ear.
var rain := 0.0
var mist := 0.0
var strike_delay := 0.0
var strike_power := 0.0
var _weather := "clear"
var _flash := 0.0
var _next_strike := 4.0
var _bolt := MeshInstance3D.new()
var _bolt_mesh := ImmediateMesh.new()
var _rain := MeshInstance3D.new()
var _rain_mat := ShaderMaterial.new()
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _sky := ShaderMaterial.new()
var _env := Environment.new()
var _sun := DirectionalLight3D.new()
var fog_color := Color.WHITE
## Colour of the light from the whole sky.
var sky_light := Color.WHITE
var foam_color := Color.WHITE


func setup() -> void:
	_sky.shader = preload("res://shaders/sky.gdshader")
	_sky.set_shader_parameter("billow", preload("res://assets/tex/foam.png"))
	_sky.set_shader_parameter("clouds", preload("res://assets/tex/clouds.png"))
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.9
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX
	_env.tonemap_exposure = EXPOSURE
	_env.adjustment_enabled = true
	_env.adjustment_saturation = 1.12
	_env.adjustment_contrast = 1.04
	# Bright water blooms a little, like it does through a lens.
	_env.glow_enabled = true
	_env.glow_intensity = 0.35
	_env.glow_bloom = 0.0
	_env.glow_hdr_threshold = 1.0
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	# Only the surfer and board cast one, so it stays cheap.
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = 28.0
	_sun.shadow_bias = 0.03
	_sun.shadow_normal_bias = 0.6
	# Soft edges, like a sun with some size to it.
	_sun.shadow_blur = 2.0
	add_child(_sun)
	_build_rain()
	_bolt.mesh = _bolt_mesh
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(2.6, 2.8, 3.4)
	bm.disable_fog = true
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolt.material_override = bm
	_bolt.visible = false
	add_child(_bolt)


func set_hour(hour: float, wave_view: WaveView, weather := "clear") -> void:
	_weather = weather
	var wx: Array = SKIES[weather]
	var ks := LOOKS.keys()
	var a: float = ks[0]
	var b: float = ks[-1]
	for i in ks.size() - 1:
		if hour >= ks[i] and hour <= ks[i + 1]:
			a = ks[i]
			b = ks[i + 1]
	var k := clampf((hour - a) / maxf(0.01, b - a), 0.0, 1.0)
	var v := []
	for i in LOOKS[a].size():
		v.append(lerp(LOOKS[a][i], LOOKS[b][i], k))
	# Weather drains the colour out and pulls a lid over.
	var grey: Color = wx[0]
	var gk: float = wx[1]
	for i in [0, 1, 2, 4, 5, 12]:
		var lum := (v[i] as Color).get_luminance()
		var tone: float = [0.80, 1.18, 1.30, 0.0, 1.55, 0.72, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.16][i]
		v[i] = (v[i] as Color).lerp(Color(grey.r, grey.g, grey.b) * tone * lerpf(1.0, lum / 0.65, 0.35), gk)
	v[3] = (v[3] as Color).lerp(Color(0.85, 0.90, 1.0), gk)
	v[7] *= wx[2]
	v[8] = (v[8] as Color).lerp(Color(grey.r, grey.g, grey.b) * 1.5, gk * 0.8) * lerpf(1.0, float(wx[3]), 1.0)
	for i in [9, 10, 11]:
		var c: Color = v[i]
		v[i] = c.lerp(Color(c.get_luminance() * 0.80, c.get_luminance() * 1.02, c.get_luminance()) * (0.62 if weather == "storm" else 0.85), gk * (0.86 if weather == "storm" else 0.60))
	_sky.set_shader_parameter("overcast", wx[4])
	rain = wx[6]
	_rain.visible = rain > 0.0
	_rain_mat.set_shader_parameter("amount", rain)
	_rain_mat.set_shader_parameter("wind", Vector3(-7.0, -21.0, 5.0) if weather == "storm" else Vector3(-1.5, -17.0, 1.0))
	_flash = 0.0
	_next_strike = 5.0
	_env.tonemap_exposure = EXPOSURE
	_env.glow_intensity = 0.35 if gk < 0.1 else 0.22
	for p in [["top", 0], ["horizon", 1], ["warm", 2], ["sun_col", 3], ["cloud_lit", 4], ["cloud_dark", 5]]:
		_sky.set_shader_parameter(p[0], v[p[1]])
	_sky.set_shader_parameter("sun_low", smoothstep(0.45, 0.08, v[6]))
	# The sun sits out past the wave and down the line, so it shines through the face at you.
	var to_sun := Vector3(-0.62, v[6], 0.78).normalized()
	_sun.look_at_from_position(to_sun * 100.0, Vector3.ZERO)
	_sun.light_color = v[3]
	_sun.light_energy = v[7]
	wave_view.set_colors(v[9], v[10], v[11])
	wave_view.set_light(to_sun, v[3].srgb_to_linear() * v[7], v[8].srgb_to_linear())
	# What white water looks like in this light.
	foam_color = (v[8] as Color).lerp(v[3], 0.45).lerp(Color.WHITE, 0.45)
	fog_color = v[12]
	sky_light = v[8]
	_env.fog_light_color = v[12]
	_env.fog_density = wx[5]
	# Low mist: thick at first light and at dusk, burnt off by noon, whipped up by rain and storms.
	var early := smoothstep(0.42, 0.12, v[6])
	mist = {"clear": 0.0010 + 0.0095 * early, "rain": 0.0060, "fog": 0.0150, "storm": 0.0085}[weather]
	_sky.set_shader_parameter("mist", clampf(mist * 75.0, 0.0, 0.9))
	_sky.set_shader_parameter("haze_col", v[12])
	wave_view.share_fx("fx_noise", preload("res://assets/tex/foam.png"))
	wave_view.share_fx("fx_haze", v[12])
	wave_view.share_fx("fx_haze_d", wx[5])
	wave_view.share_fx("fx_mist", mist)
	_env.fog_sky_affect = 0.75 if weather == "fog" else 0.0


## Runs the rain and lightning. True on the frame a bolt strikes.
func sync(dt: float, cam: Camera3D) -> bool:
	_clock += dt
	_rain_mat.set_shader_parameter("clock", _clock)
	var struck := false
	var rate: float = SKIES[_weather][7]
	if rate > 0.0:
		_next_strike -= dt
		if _next_strike <= 0.0:
			_next_strike = 60.0 / rate * _rng.randf_range(0.4, 1.7)
			strike_power = _rng.randf_range(0.45, 1.0)
			strike_delay = lerpf(2.6, 0.5, strike_power)
			_flash = 1.0
			_draw_bolt(cam)
			struck = true
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt * 2.6)
		# Two quick beats, like the real thing. Exposure, because relighting the sky costs frames.
		var beat := maxf(smoothstep(0.80, 1.0, _flash), 0.75 * smoothstep(0.42, 0.60, _flash) * smoothstep(0.74, 0.62, _flash))
		_env.tonemap_exposure = EXPOSURE * (1.0 + 1.1 * strike_power * beat)
		_bolt.visible = _flash > 0.45
	elif _bolt.visible:
		_bolt.visible = false
	return struck


func _draw_bolt(cam: Camera3D) -> void:
	_bolt_mesh.clear_surfaces()
	var f := -cam.global_basis.z
	f.y = 0.0
	f = f.normalized().rotated(Vector3.UP, _rng.randf_range(-0.55, 0.55))
	var side := f.cross(Vector3.UP).normalized()
	var base := cam.global_position + f * lerpf(1300.0, 750.0, strike_power)
	base.y = 0.0
	_bolt_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	_branch(base + Vector3.UP * 430.0 + side * _rng.randf_range(-90, 90), base, side, 3.2, 3)
	_bolt_mesh.surface_end()


func _branch(a: Vector3, b: Vector3, side: Vector3, width: float, depth: int) -> void:
	var n := 14
	var last := a
	for i in range(1, n + 1):
		var t := float(i) / n
		var p := a.lerp(b, t)
		if i < n:
			p += side * _rng.randf_range(-1, 1) * a.distance_to(b) * 0.045 + Vector3.UP * _rng.randf_range(-8, 8)
		var w := width * (1.0 - 0.55 * t)
		for v in [last - side * w, last + side * w, p + side * w, last - side * w, p + side * w, p - side * w]:
			_bolt_mesh.surface_add_vertex(v)
		if depth > 1 and _rng.randf() < 0.22:
			_branch(p, p + (b - a) * _rng.randf_range(0.18, 0.40) + side * _rng.randf_range(-130, 130), side, w * 0.5, depth - 1)
		last = p


## Streaks that live on the graphics chip: a box of rain that travels with the camera.
func _build_rain() -> void:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var cu := PackedColorArray()
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 1100:
		var s := Color(r.randf(), r.randf(), r.randf(), r.randf())
		for c in [Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 0), Vector2(1, 1), Vector2(-1, 1)]:
			v.append(Vector3.ZERO)
			uv.append(c)
			cu.append(s)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = cu
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_rain.mesh = m
	_rain_mat.shader = preload("res://shaders/rain.gdshader")
	_rain.material_override = _rain_mat
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.extra_cull_margin = 16000.0
	_rain.visible = false
	add_child(_rain)

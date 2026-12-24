class_name Atmosphere
extends Node3D
## Sky, sun and water colour for the time of day.

const LOOKS := {
	# hour: top, horizon, under the sun, sun, cloud lit, cloud shade, sun height, energy, sky light, deep, mid, glow, haze
	6.0: [Color(0.17, 0.31, 0.56), Color(0.66, 0.66, 0.74), Color(1.0, 0.66, 0.42), Color(1.0, 0.68, 0.42), Color(1.0, 0.76, 0.60), Color(0.44, 0.45, 0.52), 0.15, 1.6, Color(0.50, 0.55, 0.63), Color(0.012, 0.13, 0.21), Color(0.03, 0.30, 0.36), Color(0.52, 0.90, 0.96), Color(0.72, 0.66, 0.68)],
	8.0: [Color(0.13, 0.35, 0.68), Color(0.68, 0.79, 0.88), Color(0.97, 0.86, 0.70), Color(1.0, 0.90, 0.76), Color(1.0, 0.95, 0.88), Color(0.50, 0.57, 0.68), 0.40, 2.0, Color(0.58, 0.68, 0.80), Color(0.008, 0.15, 0.24), Color(0.015, 0.34, 0.41), Color(0.60, 0.98, 0.90), Color(0.70, 0.78, 0.84)],
	12.0: [Color(0.07, 0.27, 0.64), Color(0.62, 0.78, 0.92), Color(0.80, 0.89, 0.96), Color(1.0, 0.97, 0.91), Color(1.0, 1.0, 0.99), Color(0.54, 0.62, 0.74), 0.95, 2.3, Color(0.64, 0.78, 0.92), Color(0.005, 0.17, 0.29), Color(0.01, 0.40, 0.48), Color(0.56, 1.0, 0.96), Color(0.66, 0.79, 0.90)],
	17.0: [Color(0.16, 0.33, 0.61), Color(0.70, 0.72, 0.76), Color(1.0, 0.80, 0.55), Color(1.0, 0.82, 0.58), Color(1.0, 0.84, 0.66), Color(0.50, 0.53, 0.60), 0.26, 1.8, Color(0.54, 0.58, 0.66), Color(0.010, 0.14, 0.21), Color(0.025, 0.31, 0.36), Color(0.50, 0.93, 0.98), Color(0.78, 0.72, 0.68)],
	19.0: [Color(0.13, 0.22, 0.46), Color(0.58, 0.54, 0.64), Color(1.0, 0.60, 0.34), Color(1.0, 0.62, 0.36), Color(1.0, 0.66, 0.48), Color(0.38, 0.38, 0.52), 0.10, 1.7, Color(0.46, 0.48, 0.62), Color(0.016, 0.11, 0.21), Color(0.04, 0.24, 0.34), Color(0.62, 0.88, 0.92), Color(0.66, 0.56, 0.58)],
}

var _sky := ShaderMaterial.new()
var _env := Environment.new()
var _sun := DirectionalLight3D.new()
var fog_color := Color.WHITE
var foam_color := Color.WHITE


func setup() -> void:
	_sky.shader = preload("res://shaders/sky.gdshader")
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
	_env.tonemap_exposure = 1.12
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
	_sun.shadow_blur = 1.4
	add_child(_sun)


func set_hour(hour: float, wave_view: WaveView) -> void:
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
	_env.fog_light_color = v[12]
	_env.fog_density = 0.00055

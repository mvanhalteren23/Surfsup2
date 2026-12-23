class_name Atmosphere
extends Node3D
## Sky, sun and water colour for the time of day.

const LOOKS := {
	# hour: top, horizon, sun, cloud lit, cloud dark, sun height, energy, deep, mid, glow, fog
	6.0: [Color(0.18, 0.30, 0.54), Color(0.98, 0.66, 0.46), Color(1.0, 0.72, 0.46), Color(1.0, 0.76, 0.62), Color(0.46, 0.42, 0.56), 0.16, 1.15, Color(0.015, 0.085, 0.14), Color(0.03, 0.22, 0.28), Color(0.28, 0.62, 0.52), Color(0.86, 0.68, 0.58)],
	8.0: [Color(0.14, 0.38, 0.68), Color(0.93, 0.84, 0.70), Color(1.0, 0.90, 0.74), Color(1.0, 0.95, 0.88), Color(0.58, 0.62, 0.72), 0.42, 1.35, Color(0.008, 0.10, 0.16), Color(0.015, 0.27, 0.32), Color(0.16, 0.68, 0.58), Color(0.82, 0.82, 0.78)],
	12.0: [Color(0.06, 0.30, 0.68), Color(0.68, 0.83, 0.93), Color(1.0, 0.98, 0.92), Color(1.0, 1.0, 1.0), Color(0.66, 0.72, 0.80), 0.95, 1.5, Color(0.004, 0.13, 0.21), Color(0.01, 0.34, 0.40), Color(0.14, 0.78, 0.68), Color(0.74, 0.85, 0.92)],
	17.0: [Color(0.16, 0.32, 0.60), Color(1.0, 0.74, 0.44), Color(1.0, 0.78, 0.46), Color(1.0, 0.84, 0.64), Color(0.54, 0.46, 0.54), 0.28, 1.35, Color(0.012, 0.09, 0.14), Color(0.03, 0.25, 0.27), Color(0.36, 0.68, 0.44), Color(0.92, 0.74, 0.54)],
	19.0: [Color(0.13, 0.16, 0.38), Color(0.98, 0.46, 0.34), Color(1.0, 0.52, 0.32), Color(1.0, 0.56, 0.46), Color(0.34, 0.26, 0.42), 0.09, 1.1, Color(0.02, 0.055, 0.12), Color(0.05, 0.15, 0.23), Color(0.46, 0.48, 0.42), Color(0.80, 0.48, 0.44)],
}

var _sky := ShaderMaterial.new()
var _env := Environment.new()
var _sun := DirectionalLight3D.new()
var fog_color := Color.WHITE


func setup() -> void:
	_sky.shader = preload("res://shaders/sky.gdshader")
	var f := FastNoiseLite.new()
	f.seed = 5
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	f.frequency = 0.008
	f.fractal_octaves = 5
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = f
	_sky.set_shader_parameter("noise", t)
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_env.ambient_light_energy = 0.95
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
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
	for p in [["top", 0], ["horizon", 1], ["sun_col", 2], ["cloud_lit", 3], ["cloud_dark", 4]]:
		_sky.set_shader_parameter(p[0], v[p[1]])
	# The sun sits out past the wave and down the line, so it shines through the face at you.
	var from := Vector3(-0.62, v[5], 0.78).normalized() * 100.0
	_sun.look_at_from_position(from, Vector3.ZERO)
	_sun.light_color = v[2]
	_sun.light_energy = v[6]
	wave_view.set_colors(v[7], v[8], v[9])
	fog_color = v[10]
	_env.fog_light_color = v[10]
	_env.fog_density = 0.0006

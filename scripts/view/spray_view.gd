class_name SprayView
extends Node3D
## Mist and whitewater around the breaking part of the wave.

var _boil: CPUParticles3D
var _lip: CPUParticles3D
var _plume: CPUParticles3D
var _mats: Array[StandardMaterial3D] = []


func setup() -> void:
	_boil = _make(110, 1.3, 1.5, 0.34)
	_boil.direction = Vector3(0.35, 1, 0)
	_boil.spread = 32.0
	_boil.gravity = Vector3(0, -5.5, 0)
	_lip = _make(120, 0.8, 0.42, 0.62)
	_lip.direction = Vector3(0.6, 0.8, 0)
	_lip.spread = 35.0
	_lip.gravity = Vector3(0, -9.8, 0)
	_plume = _make(90, 1.5, 0.62, 0.30)
	_plume.direction = Vector3(-1, 0.5, 0)
	_plume.spread = 14.0


func set_tint(c: Color) -> void:
	for m in _mats:
		m.albedo_color = Color(0.97, 0.99, 1.0).lerp(c, 0.35)


func sync(w: Wave, bz: float) -> void:
	for c: CPUParticles3D in [_boil, _lip, _plume]:
		settle(c)
	var h := w.height_at(bz)
	var live := w.time > -1.0 and bz < w.ride_length + w.shift
	# Whitewater where the lip has already landed.
	_boil.emitting = live
	_boil.position = Vector3(h * 1.1, h * 0.30, bz - h * 3.4)
	_boil.emission_box_extents = Vector3(h * 0.65, h * 0.22, h * 2.3)
	_boil.initial_velocity_min = h * 0.35
	_boil.initial_velocity_max = h * 1.0
	_boil.scale_amount_min = h * 0.12
	_boil.scale_amount_max = h * 0.34
	# Splash-up where it's landing right now.
	_lip.emitting = live and w.hollow_at(bz) > 0.2
	_lip.position = Vector3(h * 1.35, h * 0.10, bz - h * 1.55)
	_lip.emission_box_extents = Vector3(h * 0.18, h * 0.05, h * 0.5)
	_lip.initial_velocity_min = h * 0.7
	_lip.initial_velocity_max = h * 1.7
	# Offshore wind blows a veil off the crest.
	var off := clampf(-w.wind, 0.0, 1.0)
	_plume.emitting = live and off > 0.1
	_plume.position = Vector3(-h * 0.05, h * 1.0, bz + h * 0.4)
	_plume.emission_box_extents = Vector3(h * 0.06, h * 0.04, h * 2.6)
	_plume.initial_velocity_min = 3.0 + off * 4.0
	_plume.initial_velocity_max = 5.0 + off * 9.0
	_plume.gravity = Vector3(-6.0 * off, -2.2, 0)


func _make(n: int, life: float, size: float, alpha: float) -> CPUParticles3D:
	var c := CPUParticles3D.new()
	c.amount = n
	c.lifetime = life
	c.local_coords = false
	c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	c.scale_amount_min = 0.5
	c.scale_amount_max = 1.5
	c.angle_max = 360.0
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.18, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, alpha), Color(1, 1, 1, 0)])
	c.color_ramp = g
	var cv := Curve.new()
	cv.add_point(Vector2(0, 0.45))
	cv.add_point(Vector2(1, 1.0))
	c.scale_amount_curve = cv
	var m := QuadMesh.new()
	m.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	# Without this, sizes are ignored and unborn particles (size zero) draw as a black clump.
	mat.billboard_keep_scale = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _puff()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mats.append(mat)
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 0.8
	mat.distance_fade_max_distance = 4.5
	m.material = mat
	c.mesh = m
	c.custom_aabb = AABB(Vector3(-40, -10, -40), Vector3(80, 40, 80))
	c.layers = 0
	add_child(c)
	return c


## Particles draw as a black clump for a frame or two whenever they start from nothing. Keep them unseen
## until they have real positions and colours, and again after every pause long enough for all to die.
static func settle(c: CPUParticles3D) -> void:
	var now := Engine.get_process_frames()
	if not c.emitting:
		if not c.has_meta("off"):
			c.set_meta("off", Time.get_ticks_msec())
		elif Time.get_ticks_msec() - int(c.get_meta("off")) > c.lifetime * 900.0:
			c.layers = 0
			c.remove_meta("since")
		return
	c.remove_meta("off")
	if c.layers != 0:
		return
	if not c.has_meta("since"):
		c.set_meta("since", now)
	if now - int(c.get_meta("since")) > 3:
		c.layers = 1 # (GeometryInstance transparency does nothing on the mobile renderer)


static func _puff() -> ImageTexture:
	var f := FastNoiseLite.new()
	f.frequency = 0.05
	f.fractal_octaves = 4
	var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var r := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var a := clampf((1.0 - r) * 1.5 + f.get_noise_2d(x, y) * 0.9 * (1.0 - r * 0.5), 0.0, 1.0) * smoothstep(1.0, 0.65, r)
			im.set_pixel(x, y, Color(1, 1, 1, a))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

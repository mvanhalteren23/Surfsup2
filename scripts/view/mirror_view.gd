class_name MirrorView
extends SubViewport
## Planar reflection of the surfer and board. A second camera stands mirrored below the water under the board
## and draws only them, small; wave.gdshader lays the picture on the surface around the board. The sky and
## the rest are already in the water's ordinary reflections, so drawing the whole scene twice would be waste.

## Render layer of things that show up in it.
const LAYER := 1 << 3
const HEIGHT := 224
var allowed := true
var _cam := Camera3D.new()
var _env := Environment.new()
var _on := false


func setup(rider: RiderView) -> void:
	transparent_bg = true
	use_hdr_2d = true
	msaa_3d = Viewport.MSAA_DISABLED
	positional_shadow_atlas_size = 0
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	size = Vector2i(480, HEIGHT)
	_env.background_mode = Environment.BG_CLEAR_COLOR
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_cam.environment = _env
	_cam.cull_mask = LAYER
	add_child(_cam)
	rider._body.layers |= LAYER
	rider._board.layers |= LAYER


func sync(from: Camera3D, sim: BoardSim, p: Vector3, n: Vector3, water: WaveView, air: Atmosphere) -> void:
	var near := from.global_position.distance_to(p) < 24.0
	var want := allowed and near and sim.mode != BoardSim.Mode.WIPEOUT and sim.mode != BoardSim.Mode.DONE and sim.gap < 1.2 and sim.tumble <= 0.0
	if want != _on:
		_on = want
		render_target_update_mode = SubViewport.UPDATE_ALWAYS if want else SubViewport.UPDATE_DISABLED
		water.set_mirror(get_texture() if want else null)
	if not want:
		return
	var vs := from.get_viewport().get_visible_rect().size
	var w := int(HEIGHT * vs.x / maxf(vs.y, 1.0))
	if absi(size.x - w) > 1:
		size = Vector2i(w, HEIGHT)
	n = n.normalized()
	# Mirror through the water under the board. A camera can't be inside out, so the picture comes out
	# flipped left to right and the shader flips it back.
	var on := p - n * maxf(0.0, sim.gap)
	var b := from.global_basis.orthonormalized()
	var at := from.global_position - n * 2.0 * (from.global_position - on).dot(n)
	var up := b.y - n * 2.0 * b.y.dot(n)
	var back := b.z - n * 2.0 * b.z.dot(n)
	_cam.global_transform = Transform3D(Basis(up.cross(back), up, back), at)
	_cam.fov = from.fov
	_cam.near = from.near
	_cam.far = 60.0
	_cam.h_offset = -from.h_offset
	_cam.v_offset = from.v_offset
	_env.ambient_light_color = air.sky_light
	_env.ambient_light_energy = 0.9

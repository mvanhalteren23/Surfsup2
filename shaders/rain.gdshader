shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// COLOR = a random seed per streak, UV = across and along it.
uniform float clock = 0.0;
uniform float amount = 1.0;
uniform vec3 wind = vec3(-5.0, -20.0, 3.0);
const vec3 BOX = vec3(26.0, 15.0, 26.0);
varying float v_a;

void vertex() {
	vec3 vel = wind * mix(0.85, 1.15, COLOR.a);
	vec3 p = COLOR.rgb * BOX + vel * clock;
	// Wrap round the camera, so it is always raining here.
	p = mod(p - CAMERA_POSITION_WORLD, BOX) - BOX * 0.5;
	float d = length(p);
	vec3 dir = normalize(vel);
	vec3 side = normalize(cross(dir, p + vec3(1e-3)));
	p += dir * (UV.y - 0.5) * length(vel) * 0.028 + side * UV.x * (0.0035 + d * 0.0006);
	VERTEX = p + CAMERA_POSITION_WORLD;
	v_a = smoothstep(1.6, 4.0, d) * smoothstep(13.0, 8.0, d) * step(COLOR.a, amount);
}

void fragment() {
	ALBEDO = vec3(0.80, 0.86, 0.92);
	ALPHA = v_a * 0.30 * sin(UV.y * PI) * (1.0 - UV.x * UV.x);
}

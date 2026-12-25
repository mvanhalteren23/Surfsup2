shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://shaders/wave_shape.gdshaderinc"
#include "res://shaders/water_fx.gdshaderinc"
// The board's wake, laid on the wave by the graphics chip: churned white behind the tail that breaks into
// lace, and a V of small waves running out to both sides. UV.x = row (0 at the board), UV.y = -1..1 across.
const int ROWS = 72;
// Along the wave, up the wave, age in seconds, strength.
uniform vec4 u_a[72];
// Width at the tail, metres travelled, how much of it is white, spread in m/s.
uniform vec4 u_b[72];
uniform float u_life = 3.6;
uniform sampler2D foam_t : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 dark : source_color = vec3(0.01, 0.12, 0.16);
varying vec4 v_w;
varying float v_half;
varying vec3 v_p;

vec3 at(float z, float q) {
	float t; float h;
	return surf(z, q, 0.0, t, h);
}

void vertex() {
	int i = int(UV.x + 0.5);
	vec4 a = u_a[i];
	vec4 b = u_b[i];
	vec3 c = at(a.x, a.y);
	vec4 a0 = u_a[max(i - 1, 0)];
	vec4 a1 = u_a[min(i + 1, ROWS - 1)];
	vec3 along = at(a1.x, a1.y) - at(a0.x, a0.y);
	vec3 tq = at(a.x, a.y + 0.5) - at(a.x, a.y - 0.5);
	vec3 tz = at(a.x + 0.4, a.y) - at(a.x - 0.4, a.y);
	vec3 n = normalize(cross(tz, tq));
	n *= sign(n.y + 0.3 * n.x + 1e-4);
	vec3 side = cross(along, n);
	side = length(side) > 1e-4 ? normalize(side) : vec3(0.0, 0.0, 1.0);
	float hw = b.x + b.w * a.z;
	float o = UV.y * hw;
	// Step sideways over the water, not through it.
	float lq = max(length(tq), 0.02);
	vec3 p = at(a.x + side.z * o, a.y + dot(vec3(side.xy, 0.0), tq / lq) * o / lq);
	vec3 cam = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	p += n * 0.03 + normalize(cam - p) * 0.14;
	VERTEX = p;
	v_p = p;
	v_w = vec4(a.z / u_life, a.w, b.y, b.z);
	v_half = hw;
}

void fragment() {
	float age = clamp(v_w.x, 0.0, 1.0);
	float x = abs(UV.y);
	float m = x * v_half;
	vec2 fuv = vec2(UV.y * v_half, v_w.z);
	vec4 f1 = texture(foam_t, fuv / vec2(5.0, 6.5));
	vec4 f2 = texture(foam_t, fuv.yx / 1.9 + 0.37);
	float lace = f1.r * 0.65 + f2.r * 0.35;
	float live = v_w.y * smoothstep(1.0, 0.55, age) * smoothstep(1.0, 0.94, x);
	// White water: solid at the tail, opening down the middle, gone before the ripples are.
	float core = mix(0.95, 0.52, smoothstep(0.0, 0.25, age));
	float edge = exp(-pow((x - core * 0.72) / 0.20, 2.0));
	float cov = v_w.w * live * mix(smoothstep(core, core * 0.55, x) * 1.08, edge * 0.50 + 0.12 * smoothstep(core, 0.1, x), smoothstep(0.0, 0.22, age));
	cov *= smoothstep(0.85, 0.35, age);
	float foam = smoothstep(1.0 - cov - 0.10, 1.0 - cov + 0.15, lace) * smoothstep(0.0, 0.08, cov);
	// The V: a crest down each arm with a dark trough inside it, and short waves across between them.
	float arm = (x - 0.80 + (f1.g - 0.5) * 0.10) / mix(0.05, 0.10, f2.g);
	float crest = exp(-arm * arm);
	float trough = exp(-pow((x - 0.62) / 0.10, 2.0));
	float ripple = sin(v_w.z * 5.2 - m * 2.6 + f1.g * 2.0) * smoothstep(0.80, 0.55, x) * smoothstep(0.06, 0.25, age);
	float grow = smoothstep(0.0, 0.10, age) * live;
	float light = clamp(crest * mix(0.25, 0.75, f1.r) + max(ripple, 0.0) * 0.30, 0.0, 1.0) * grow * mix(0.65, 1.0, f2.g);
	float shade = clamp(trough * 0.34 + max(-ripple, 0.0) * 0.20, 0.0, 1.0) * grow;
	float ra = max(light, shade);
	vec3 rc = mix(dark, tint * 0.92, light / max(light + shade, 1e-3));
	ALPHA = clamp(foam * 0.95 + ra * (1.0 - foam), 0.0, 1.0);
	ALBEDO = mix(rc, tint * mix(0.74, 1.06, f2.g), foam / max(foam + ra * (1.0 - foam), 1e-3));
	// Lumps in the white water catch the light.
	ALBEDO *= 1.0 + (f2.b - 0.5) * 0.55 * foam;
	FOG = fx_air(CAMERA_POSITION_WORLD, v_p, 0.6);
}

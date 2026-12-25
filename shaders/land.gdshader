shader_type spatial;
render_mode specular_disabled;
#include "res://shaders/water_fx.gdshaderinc"
// Sand, scrub, forest and rock, chosen by height and slope.
uniform sampler2D noise_t : filter_linear_mipmap, repeat_enable;
varying vec3 w;
varying vec3 wn;
varying vec3 ww;
void vertex() { w = VERTEX; wn = NORMAL; ww = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = w.zx;
	float a = texture(noise_t, p / 210.0).g;
	float b = texture(noise_t, p / 47.0).g;
	float c = texture(noise_t, vec2(p.x, p.y + w.y * 1.6) / 13.0).g;
	float slope = 1.0 - wn.y;
	vec3 sand = mix(vec3(0.62, 0.51, 0.36), vec3(0.74, 0.64, 0.47), b);
	sand *= mix(0.55, 1.0, smoothstep(0.1, 1.3, w.y + b * 0.5));
	vec3 scrub = mix(vec3(0.17, 0.19, 0.08), vec3(0.32, 0.30, 0.15), c);
	vec3 wood = mix(vec3(0.018, 0.040, 0.016), vec3(0.090, 0.130, 0.050), c * 0.65 + b * 0.35);
	vec3 rock = mix(vec3(0.16, 0.14, 0.12), vec3(0.40, 0.36, 0.31), c * 0.6 + a * 0.4);
	vec3 col = mix(sand, scrub, smoothstep(3.6, 5.2, w.y + (b - 0.5) * 3.0));
	col = mix(col, wood, smoothstep(7.0, 12.0, w.y + (a - 0.5) * 12.0));
	col = mix(col, rock, smoothstep(0.36, 0.52, slope + (c - 0.5) * 0.22) * smoothstep(9.0, 18.0, w.y));
	ALBEDO = col;
	ROUGHNESS = 1.0;
	// Hollows between crowns, gullies and dunes get less sky.
	AO = mix(0.55, 1.0, smoothstep(0.15, 0.75, c * 0.6 + a * 0.4));
	FOG = fx_air(CAMERA_POSITION_WORLD, ww, 0.6);
	// Crowns of trees stand proud of the hill.
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((c - 0.5) * 0.9, 0.0, (b - 0.5) * 0.9, 0.0)).xyz * smoothstep(7.0, 12.0, w.y));
	// Wind ripples in the sand, cracks in the rock.
	vec4 d = texture(noise_t, p / 9.0) - 0.5;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(d.a * 0.45, 0.0, d.b * 0.45, 0.0)).xyz * (1.0 - smoothstep(60.0, 400.0, length(VERTEX))));
}

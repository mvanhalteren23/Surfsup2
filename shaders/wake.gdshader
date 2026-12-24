shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// The board's track: a churned white line that opens up and breaks into lace as it ages (COLOR.r).
uniform sampler2D foam_t : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);

void fragment() {
	float age = COLOR.r;
	float x = abs(UV.x * 2.0 - 1.0);
	vec4 f1 = texture(foam_t, vec2(UV.x * 0.10, UV.y * 0.42));
	vec4 f2 = texture(foam_t, vec2(UV.x * 0.22 + 0.4, UV.y * 0.9));
	float lace = f1.r * 0.6 + f2.r * 0.4;
	// Water piles up along both edges; the middle clears first.
	float ridge = exp(-pow((x - 0.62) / 0.26, 2.0));
	float cov = mix(1.05, 0.22 + 0.42 * ridge, smoothstep(0.0, 0.55, age)) * (1.0 - smoothstep(0.55, 1.0, x)) * COLOR.a;
	ALPHA = smoothstep(1.0 - cov - 0.10, 1.0 - cov + 0.16, lace) * smoothstep(0.0, 0.1, cov) * 0.92;
	ALBEDO = tint * mix(0.72, 1.05, f2.g);
}

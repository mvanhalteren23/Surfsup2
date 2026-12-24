shader_type spatial;
render_mode cull_disabled;
// Glassed foam: resin shine, wooden stringer, sprayed nose and rails, wax, grooved pad.
// UV = metres across, 0 nose .. 1 tail. COLOR.r 1 = deck, 0 = bottom; COLOR.g 1 = board, 0 = fins.
uniform vec3 nose : source_color = vec3(0.9, 0.4, 0.15);
uniform vec3 pad : source_color = vec3(0.12);
uniform sampler2D noise_t : filter_linear_mipmap, repeat_enable;

void fragment() {
	float x = UV.x;
	float t = UV.y;
	vec4 g = texture(noise_t, vec2(x, t * 1.85) * 2.2);
	vec4 g2 = texture(noise_t, vec2(x, t * 1.85) * 9.0);
	vec3 c = vec3(0.86, 0.84, 0.77) * mix(0.95, 1.03, g.b);
	float hw = 0.245 * pow(max(sin(PI * mix(0.0, 0.86, pow(clamp(t, 0.001, 1.0), 0.80))), 0.0), 0.72);
	float rail = hw - abs(x);
	// Spray job: fades along the nose, a pinline round the rail.
	float fade = smoothstep(0.40, 0.20, t + abs(x) * 0.9);
	c = mix(c, nose, fade * 0.95);
	float pin = smoothstep(0.0025, 0.0010, abs(rail - 0.030)) * smoothstep(0.05, 0.12, t) * smoothstep(0.99, 0.95, t);
	c = mix(c, nose * 0.55, pin * 0.85);
	c = mix(c, vec3(0.30, 0.18, 0.09), smoothstep(0.0024, 0.0014, abs(x)) * 0.8);
	float r = 0.10;
	float deck = step(0.5, COLOR.r);
	// Wax: milky, bumpy, worn thin under the feet.
	float wax = deck * smoothstep(0.24, 0.34, t) * smoothstep(0.74, 0.70, t) * smoothstep(0.02, 0.06, rail) * mix(0.35, 1.0, g.b);
	c = mix(c, vec3(0.88, 0.87, 0.80), wax * 0.40);
	r = mix(r, 0.55, wax);
	vec3 n = normalize(NORMAL);
	float on_pad = deck * step(0.755, t) * step(t, 0.945) * step(0.035, rail + step(0.80, t) * 0.012) * step(0.004, abs(abs(x) - 0.075));
	float groove = sin((x + t * 1.85) * 420.0) * sin((x - t * 1.85) * 420.0);
	c = mix(c, pad * mix(0.55, 1.1, smoothstep(-0.3, 0.3, groove)), on_pad);
	r = mix(r, 0.85, on_pad);
	n = normalize(n + (vec3(g2.r, g2.g, 0.5) - 0.5) * wax * 0.35);
	c = mix(vec3(0.035, 0.04, 0.05), c, COLOR.g);
	NORMAL = n;
	ALBEDO = c;
	ROUGHNESS = mix(0.18, r, COLOR.g);
	SPECULAR = 0.55;
}

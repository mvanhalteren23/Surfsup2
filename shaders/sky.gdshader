shader_type sky;
// Clear-air gradient by formula, clouds from a ray-marched map (tools/make_textures.py).
uniform vec3 top : source_color = vec3(0.16, 0.38, 0.66);
uniform vec3 horizon : source_color = vec3(0.80, 0.86, 0.90);
// The horizon under the sun.
uniform vec3 warm : source_color = vec3(1.0, 0.80, 0.58);
uniform vec3 sun_col : source_color = vec3(1.0, 0.88, 0.70);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.92, 0.84);
uniform vec3 cloud_dark : source_color = vec3(0.55, 0.58, 0.68);
uniform vec3 ground : source_color = vec3(0.02, 0.10, 0.14);
uniform float sun_low = 0.0;
uniform sampler2D clouds : filter_linear, repeat_enable;

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = max(d.y, 0.0);
	float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
	// How much this bit of horizon looks toward the sun.
	float toward = pow(0.5 + 0.5 * dot(normalize(d.xz + 1e-5), normalize(LIGHT0_DIRECTION.xz + 1e-5)), mix(5.0, 2.0, sun_low));
	vec3 hz = mix(horizon, warm, toward * mix(0.55, 1.0, sun_low));
	float k = 1.0 - exp(-up * mix(4.6, 3.4, sun_low));
	vec3 col = mix(hz, top, k);
	col += sun_col * (pow(s, 6.0) * 0.10 + pow(s, 60.0) * 0.22 + pow(s, 700.0) * 0.9);
	vec3 disc = sun_col * smoothstep(0.99985, 0.99994, s) * 14.0;
	if (d.y > 0.0) {
		float el = asin(clamp(d.y, 0.0, 1.0));
		vec2 uv = vec2(atan(d.x, d.z) / TAU, 1.0 - sqrt(clamp((el - 0.012) / 1.45, 0.0, 1.0)));
		vec4 c = textureLod(clouds, uv, 0.0);
		// High ice cloud, then the cumulus in front of it, both sinking into haze at the horizon.
		float wisp = c.a * 0.42 * smoothstep(0.03, 0.25, up);
		col = mix(col, cloud_lit * (0.86 + 0.5 * pow(s, 8.0)), wisp);
		vec3 cc = cloud_lit * min(c.g * 1.25, 1.35) + cloud_dark * (0.32 + 0.62 * c.b);
		cc += sun_col * pow(s, 10.0) * (1.0 - c.r) * 0.6;
		float haze = exp(-up * 9.0);
		cc = mix(cc, hz, haze * 0.82);
		float solid = c.r * smoothstep(0.004, 0.05, up);
		col = mix(col, cc, solid);
		disc *= (1.0 - solid) * (1.0 - wisp * 0.6);
		col += disc;
	} else {
		// Only reflections ever look down here.
		col = mix(hz * 0.8, ground, smoothstep(0.0, -0.10, d.y));
	}
	COLOR = col;
}

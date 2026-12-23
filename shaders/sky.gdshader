shader_type sky;
uniform vec3 top : source_color = vec3(0.16, 0.38, 0.66);
uniform vec3 horizon : source_color = vec3(0.95, 0.78, 0.60);
uniform vec3 sun_col : source_color = vec3(1.0, 0.88, 0.70);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.92, 0.84);
uniform vec3 cloud_dark : source_color = vec3(0.55, 0.58, 0.68);
uniform vec3 ground : source_color = vec3(0.08, 0.22, 0.28);
uniform float cover = 0.48;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = max(d.y, 0.0);
	vec3 col = mix(horizon, top, pow(smoothstep(0.0, 0.75, up), 0.62));
	float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
	col += sun_col * (pow(s, 900.0) * 6.0 + pow(s, 24.0) * 0.28 + pow(s, 5.0) * 0.14);
	if (d.y > 0.0) {
		// Flat cloud sheets that thin out overhead and stack up near the horizon.
		vec2 uv = d.xz / (d.y + 0.11);
		float n = texture(noise, uv * 0.055).r * 0.62 + texture(noise, uv * vec2(0.19, 0.14) + 0.4).r * 0.28 + texture(noise, uv * 0.55).r * 0.10;
		float c = smoothstep(1.0 - cover, 1.0 - cover + 0.26, n) * smoothstep(0.015, 0.12, d.y);
		float thick = smoothstep(1.0 - cover + 0.05, 1.0 - cover + 0.42, n);
		vec3 cc = mix(cloud_lit, cloud_dark, thick * 0.8) + sun_col * pow(s, 6.0) * (1.0 - thick) * 0.5;
		col = mix(col, cc, c * 0.86);
	} else {
		col = mix(horizon, ground, smoothstep(0.0, -0.12, d.y));
	}
	COLOR = col;
}

shader_type spatial;
// Wet skin, feathers, hide, cloth, hair. Detail is painted by rest position (UV, UV2.x), so it sticks to
// the body in every pose. UV2.y says what a part is made of, see tools/make_characters.py.
uniform sampler2D hide_t : filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_t : filter_linear_mipmap, repeat_enable;
uniform float wet = 1.0;
varying vec3 rp;
varying vec3 rn;
varying flat float m_id;

void vertex() {
	rp = vec3(UV, UV2.x);
	rn = CUSTOM0.xyz;
	m_id = UV2.y;
}

// Bends the normal by a slope painted on (uv), whatever pose the surface is in.
vec3 bump(vec3 p, vec2 uv, vec3 n, vec2 s) {
	vec3 dx = dFdx(p); vec3 dy = dFdy(p);
	vec2 ux = dFdx(uv); vec2 uy = dFdy(uv);
	vec3 a = cross(dy, n); vec3 b = cross(n, dx);
	vec3 t = a * ux.x + b * uy.x;
	vec3 v = a * ux.y + b * uy.y;
	float k = inversesqrt(max(max(dot(t, t), dot(v, v)), 1e-20));
	return (t * s.x + v * s.y) * k;
}

void fragment() {
	int id = int(m_id + 0.5);
	vec3 w = pow(abs(normalize(rn)), vec3(5.0));
	w /= w.x + w.y + w.z;
	// Front, side and top; "down" on the body is always the way feathers lie.
	float sc = id == 1 ? 1.9 : (id == 2 ? 2.7 : (id == 3 ? 9.0 : 5.0));
	vec2 u1 = vec2(rp.x, -rp.y) * sc;
	vec2 u2 = vec2(rp.z, -rp.y) * sc;
	vec2 u3 = vec2(-rp.z, abs(rp.x)) * sc;
	vec3 n = normalize(NORMAL);
	vec3 col = COLOR.rgb;
	float rough = 0.5;
	float spec = 0.45;
	vec3 b = vec3(0.0);
	float dist = length(VERTEX);
	float fade = exp(-dist * 0.05);
	if (id == 1 || id == 2) {
		vec4 a1 = texture(hide_t, u1); vec4 a2 = texture(hide_t, u2); vec4 a3 = texture(hide_t, u3);
		vec2 s1 = id == 1 ? a1.rg : a1.ba; vec2 s2 = id == 1 ? a2.rg : a2.ba; vec2 s3 = id == 1 ? a3.rg : a3.ba;
		b = bump(VERTEX, u1, n, s1 * 2.0 - 1.0) * w.z + bump(VERTEX, u2, n, s2 * 2.0 - 1.0) * w.x + bump(VERTEX, u3, n, s3 * 2.0 - 1.0) * w.y;
		if (id == 1) {
			b *= 1.5;
			float edge = (s1.y * w.z + s2.y * w.x + s3.y * w.y) * 2.0 - 1.0;
			col *= 1.0 + clamp(edge, -0.35, 0.35) * 1.3;
			rough = 0.62; spec = 0.35;
		} else {
			float crack = texture(skin_t, u1).a * w.z + texture(skin_t, u2).a * w.x + texture(skin_t, u3).a * w.y;
			float blot = texture(skin_t, u1 * 0.23).b * w.z + texture(skin_t, u2 * 0.23).b * w.x + texture(skin_t, u3 * 0.23).b * w.y;
			col *= mix(0.42, 1.08, crack) * mix(0.78, 1.18, blot);
			b *= 1.25;
			rough = mix(0.62, 0.30, crack * wet); spec = 0.5;
		}
	} else if (id == 0 || id == 3) {
		vec4 a1 = texture(skin_t, u1); vec4 a2 = texture(skin_t, u2); vec4 a3 = texture(skin_t, u3);
		vec4 av = a1 * w.z + a2 * w.x + a3 * w.y;
		float blot = texture(skin_t, u1 * 0.21).b * w.z + texture(skin_t, u2 * 0.21).b * w.x + texture(skin_t, u3 * 0.21).b * w.y;
		b = bump(VERTEX, u1, n, a1.rg * 2.0 - 1.0) * w.z + bump(VERTEX, u2, n, a2.rg * 2.0 - 1.0) * w.x + bump(VERTEX, u3, n, a3.rg * 2.0 - 1.0) * w.y;
		if (id == 0) {
			b *= 0.28;
			col *= mix(vec3(0.90, 0.86, 0.85), vec3(1.07, 1.05, 1.04), blot);
			// Runs of water: some patches shine, some have dried.
			rough = mix(0.52, 0.24, smoothstep(0.35, 0.75, blot) * wet);
			spec = 0.42;
			BACKLIGHT = vec3(0.11, 0.040, 0.025);
		} else {
			b *= 0.35;
			col *= mix(0.72, 1.0, blot);
			rough = 0.62; spec = 0.4;
		}
	} else if (id == 4) {
		float an = atan(rp.x, -rp.z + 0.02) * 90.0 + 5.0 * sin(rp.y * 33.0);
		b = normalize(dFdx(VERTEX)) * cos(an) * 0.22 * fade;
		col *= 0.86 + 0.20 * sin(an) * fade;
		rough = 0.40; spec = 0.5;
		BACKLIGHT = col * 0.35;
	} else if (id == 5) {
		rough = 0.05; spec = 0.6;
	} else {
		rough = 0.42; spec = 0.45;
	}
	NORMAL = normalize(n - b * mix(0.45, 1.0, fade));
	ALBEDO = pow(col, vec3(2.2));
	ROUGHNESS = rough;
	SPECULAR = spec;
	RIM = 0.18;
	RIM_TINT = 0.5;
}

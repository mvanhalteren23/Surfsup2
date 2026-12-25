shader_type spatial;
#include "res://shaders/water_fx.gdshaderinc"
// Wet skin, feathers, hide, cloth, hair. Detail is painted by rest position (UV, UV2.x), so it sticks to
// the body in every pose. UV2.y says what a part is made of, see tools/make_characters.py.
uniform sampler2D hide_t : filter_linear_mipmap, repeat_enable;
uniform sampler2D skin_t : filter_linear_mipmap, repeat_enable;
uniform float wet = 1.0;
varying vec3 rp;
varying vec3 rn;
varying flat float m_id;
varying float crease;

void vertex() {
	rp = vec3(UV, UV2.x);
	rn = CUSTOM0.xyz;
	m_id = UV2.y;
	crease = CUSTOM0.w;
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

// Water sitting on wet skin: beads of different sizes, some run. Returns a slope, and how much is bead.
vec3 beads(vec2 p) {
	vec2 g = p * 62.0;
	vec2 id = floor(g);
	vec2 h = fract(sin(vec2(dot(id, vec2(127.1, 311.7)), dot(id, vec2(269.5, 183.3)))) * 43758.5);
	vec2 d = fract(g) - 0.5 - (h - 0.5) * 0.45;
	d.y *= mix(1.0, 0.45, step(0.8, h.y));
	float r = mix(0.10, 0.30, h.x * h.x);
	float in_it = smoothstep(r, r * 0.75, length(d)) * step(0.52, h.y);
	return vec3(d / r * in_it, in_it);
}

void fragment() {
	float ao = COLOR.a;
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
			b *= 0.26;
			col *= mix(vec3(0.90, 0.86, 0.85), vec3(1.07, 1.05, 1.04), blot);
			// Runs of water: some patches shine, some have dried.
			rough = mix(0.52, 0.24, smoothstep(0.35, 0.75, blot) * wet);
			spec = 0.42;
			// Shadow on skin is red, not grey: light leaks through it.
			col *= mix(vec3(0.60, 0.40, 0.34), vec3(1.0), smoothstep(0.25, 0.95, crease));
			float fine = exp(-dist * 0.22);
			// Freckles where the sun gets to it.
			float fk = texture(skin_t, u1 * 0.9 + 0.3).r * w.z + texture(skin_t, u3 * 0.9 + 0.6).r * w.y + 0.5 * w.x;
			col *= 1.0 - 0.22 * smoothstep(0.60, 0.72, fk) * fine * step(1.15, rp.y);
			vec2 bp = w.z > w.x && w.z > w.y ? rp.xy : (w.x > w.y ? rp.zy : rp.zx);
			vec3 bd = beads(bp) * wet * smoothstep(9.0, 4.0, dist);
			b += bump(VERTEX, bp, n, bd.xy) * 0.55;
			rough = mix(rough, 0.06, bd.z);
			spec = mix(spec, 0.7, bd.z);
			BACKLIGHT = vec3(0.13, 0.042, 0.024) * ao;
		} else {
			b *= 0.55;
			// Soaked cloth: darker, with a shine on top of the folds.
			col *= mix(0.88, 0.96, blot) * mix(0.70, 1.03, smoothstep(0.20, 0.90, crease));
			rough = mix(0.66, 0.40, blot * crease); spec = 0.45;
		}
	} else if (id == 4) {
		float an = atan(rp.x, -rp.z + 0.02) * 90.0 + 5.0 * sin(rp.y * 33.0);
		b = normalize(dFdx(VERTEX)) * cos(an) * 0.22 * fade;
		// Clumped wet strands, dark at the roots and between the locks.
		float an2 = atan(rp.x, -rp.z + 0.02) * 31.0 + 3.0 * sin(rp.y * 21.0 + 1.0);
		b += normalize(dFdx(VERTEX)) * cos(an2) * 0.20 * fade;
		col *= (0.90 + 0.10 * sin(an) * fade + 0.07 * sin(an2) + 0.05 * sin(an * 2.7 + 1.0) * fade) * mix(0.30, 1.08, smoothstep(0.30, 0.95, crease));
		rough = 0.40; spec = 0.5;
		BACKLIGHT = col * 0.35;
	} else if (id == 5) {
		rough = 0.05; spec = 0.6;
		col *= mix(0.45, 1.0, smoothstep(0.3, 0.8, crease));
	} else {
		rough = 0.34; spec = 0.5;
		col *= mix(0.55, 1.0, smoothstep(0.4, 0.95, crease));
	}
	NORMAL = normalize(n - b * mix(0.45, 1.0, fade));
	if (id == 1 || id == 2) col *= mix(0.50, 1.04, smoothstep(0.35, 0.95, crease));
	// Light that bounces inside a hollow picks up the body's own colour.
	vec3 lin = pow(max(col, vec3(0.0)), vec3(2.2));
	ALBEDO = lin * mix(pow(vec3(max(ao, 0.02)), vec3(1.15) - 0.55 * col), vec3(1.0), 0.12);
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = rough;
	SPECULAR = spec;
	RIM = 0.26 * ao;
	RIM_TINT = 0.5;
	// Edge light off the sea and sun, and the net of light the water throws up onto you.
	vec3 wn_ = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 wp_ = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float edge_ = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	float to_sun_ = 0.25 + 0.75 * smoothstep(-0.3, 0.7, dot(wn_, fx_sun_dir));
	EMISSION = fx_sun * edge_ * to_sun_ * 0.11 * ao;
	float under_ = smoothstep(0.35, -0.7, wn_.y);
	if (under_ > 0.02) EMISSION += ALBEDO * fx_sun * vec3(0.75, 1.0, 0.95) * under_ * fx_caustic(vec2(wp_.x + wp_.y + fx_speed * fx_time, wp_.z) / 2.6, fx_time * 0.9 + 4.0) * 0.45;
	FOG = fx_air(CAMERA_POSITION_WORLD, wp_, 0.6);
}

shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// Draws the wave from the same tables the physics rides on (see scripts/sim/wave.gd).

uniform sampler2D surf_tab : filter_nearest, repeat_disable;
uniform sampler2D jet_tab : filter_nearest, repeat_disable;
uniform sampler2D reef_tab : filter_nearest, repeat_disable;
uniform sampler2D noise_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_n : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float u_time;
uniform float u_height;
uniform float u_speed;
uniform float u_center_z;
uniform float u_shift;
uniform float u_chop;
uniform float u_wind;
// Waves still on their way: x = where, y = how tall.
uniform vec2 u_swells[4];
uniform vec3 u_rider;
uniform vec2 u_rider_uv = vec2(0.5);
uniform vec3 deep : source_color = vec3(0.008, 0.10, 0.15);
uniform vec3 mid : source_color = vec3(0.015, 0.26, 0.30);
uniform vec3 glow : source_color = vec3(0.16, 0.66, 0.56);
uniform vec3 foam_col : source_color = vec3(0.93, 0.97, 0.98);

const float TAU_MIN = -10.0;
const float TAU_STEP = 0.25;
const int NT = 97;
const int NQ = 72;
const int NJ = 20;
const float REEF_Z0 = -120.0;
const int REEF_N = 640;

varying float v_tau;
varying float v_col;
varying float v_kind;
varying vec3 v_p;
varying float v_h;

vec3 reef(float z) {
	float f = clamp(z - u_shift - REEF_Z0, 0.0, float(REEF_N) - 1.001);
	int i = int(f);
	return mix(texelFetch(reef_tab, ivec2(i, 0), 0).rgb, texelFetch(reef_tab, ivec2(i + 1, 0), 0).rgb, f - float(i));
}

vec2 tab(sampler2D t, int cols, float tau, float col, float hol) {
	float tf = clamp((tau - TAU_MIN) / TAU_STEP, 0.0, float(NT) - 1.001);
	float qf = clamp(col, 0.0, float(cols) - 1.001);
	int ti = int(tf);
	int qi = int(qf);
	float ft = tf - float(ti);
	float fq = qf - float(qi);
	vec2 a = mix(mix(texelFetch(t, ivec2(qi, ti), 0).rg, texelFetch(t, ivec2(qi + 1, ti), 0).rg, fq),
		mix(texelFetch(t, ivec2(qi, ti + 1), 0).rg, texelFetch(t, ivec2(qi + 1, ti + 1), 0).rg, fq), ft);
	vec2 b = mix(mix(texelFetch(t, ivec2(qi, ti + NT), 0).rg, texelFetch(t, ivec2(qi + 1, ti + NT), 0).rg, fq),
		mix(texelFetch(t, ivec2(qi, ti + 1 + NT), 0).rg, texelFetch(t, ivec2(qi + 1, ti + 1 + NT), 0).rg, fq), ft);
	return mix(a, b, hol);
}

vec3 surf(float z, float col, float kind, out float tau, out float h) {
	vec3 r = reef(z);
	h = r.y * u_height;
	tau = (u_time - r.x) / sqrt(h / 9.81);
	vec2 p;
	if (kind > 0.5) {
		p = tab(jet_tab, NJ, tau, col, r.z) * h;
	} else {
		p = tab(surf_tab, NQ, tau, clamp(col, 0.0, float(NQ - 1)), r.z) * h;
		// Beyond the table: open ocean behind, flat inside toward the beach.
		if (col < 0.0) {
			p.x += col * 11.0;
			for (int i = 0; i < 4; i++) {
				float d = (p.x - u_swells[i].x) / (u_swells[i].y * 3.6 + 1.0);
				p.y += u_swells[i].y * exp(-d * d) * (0.9 + 0.1 * sin(z * 0.03 + float(i)));
			}
			if (col < -46.0) p.x -= (col + 46.0) * (col + 46.0) * 12.0;
		}
		if (col > float(NQ - 1)) { float e = col - float(NQ - 1); p.x += e * e * 9.0; }
		float ca = p.x - p.y * 1.15 + u_speed * u_time;
		p.y += u_chop * (0.6 * sin(z * 0.83 + ca * 0.55) + 0.4 * sin(ca * 1.15 - z * 0.47 + 1.3));
	}
	return vec3(p, z);
}

void vertex() {
	float z = u_center_z + UV.x;
	float col = UV.y;
	v_kind = UV2.x;
	float tau; float h; float t2; float h2;
	vec3 p = surf(z, col, v_kind, tau, h);
	vec3 pz = surf(z + 0.4, col, v_kind, t2, h2) - surf(z - 0.4, col, v_kind, t2, h2);
	float e = 0.5;
	vec3 pq = surf(z, col + e, v_kind, t2, h2) - surf(z, col - e, v_kind, t2, h2);
	vec3 n = cross(pz, pq);
	n = length(n) > 1e-5 ? normalize(n) : vec3(0.0, 1.0, 0.0);
	// Whitewater is lumpy and tall.
	float foam = smoothstep(2.2, 3.8, tau) * smoothstep(5.5 * h, 1.2 * h, p.x) * smoothstep(-2.5 * h, -0.3 * h, p.x);
	float a = p.x - p.y;
	float lump = texture(noise_a, vec2(z * 0.09, a * 0.09 + u_time * 0.35)).r + 0.5 * texture(noise_a, vec2(z * 0.23, a * 0.21 - u_time * 0.5)).r;
	if (v_kind < 0.5) p += n * foam * (lump - 0.45) * 0.75 * h * 0.5;
	VERTEX = p;
	NORMAL = n;
	v_tau = tau;
	v_col = col;
	v_p = p;
	v_h = h;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING && v_kind > 0.5) n = -n;
	// a = distance along the water's path. Adding speed * time makes the texture ride with the water,
	// so you see it draw up the face the way real water does.
	float a = v_p.x - v_p.y * 1.15 + u_speed * u_time;
	vec2 w = vec2(v_p.z, a);
	float hy = clamp(v_p.y / v_h, 0.0, 1.2);
	float dist = length(VERTEX);
	float near = exp(-dist * 0.018);

	vec3 nm = texture(noise_n, w * vec2(0.075, 0.05)).xyz * 2.0 - 1.0;
	vec3 nm2 = texture(noise_n, w * vec2(0.24, 0.13) + 0.3).xyz * 2.0 - 1.0;
	vec3 ripple = (VIEW_MATRIX * vec4(nm.x * 0.6 + nm2.x * 0.5, 0.0, nm.y * 0.6 + nm2.y * 0.5, 0.0)).xyz;
	n = normalize(n + ripple * mix(0.05, 0.24, near) * (1.0 + 0.9 * max(u_wind, 0.0)));

	float n1 = texture(noise_a, w * vec2(0.055, 0.03)).r;
	float n2 = texture(noise_a, w * vec2(0.21, 0.10)).r;
	float n3 = texture(noise_a, w * vec2(0.62, 0.34)).r;
	float cells = n2 * 0.6 + n3 * 0.4;

	// Light comes through the thin top of a steep wave.
	float steep = smoothstep(-5.0, -0.3, v_tau) * (1.0 - smoothstep(2.4, 3.6, v_tau));
	float in_wave = smoothstep(-0.8 * v_h, 0.1, v_p.x) * (1.0 - smoothstep(2.0 * v_h, 4.0 * v_h, v_p.x));
	float thin = smoothstep(0.30, 1.0, hy) * steep * in_wave;
	if (v_kind > 0.5) thin = 0.85;
	vec3 col = mix(deep, mid, clamp(0.20 + hy * 0.75 + (n1 - 0.5) * 0.35, 0.0, 1.0));
	col = mix(col, glow, thin * 0.62);

	// Foam: streaks drawn up the face, a white lip, then the broken wave.
	float f = 0.0;
	float streak = texture(noise_a, vec2(v_p.z * 0.17, a * 0.024)).r;
	f += smoothstep(0.50, 0.98, streak * 0.62 + n2 * 0.38) * 0.30 * steep * in_wave * smoothstep(0.05, 0.4, hy);
	if (v_kind > 0.5) {
		float j = v_col / float(NJ - 1);
		float edge = smoothstep(0.45, 1.0, j);
		f = max(f, smoothstep(0.60 - edge * 0.38, 0.86 - edge * 0.30, cells));
	} else {
		float lip = smoothstep(-0.9, 0.1, v_tau) * smoothstep(0.90, 1.0, hy) * in_wave;
		f = max(f, lip * smoothstep(0.35, 0.6, cells + 0.12));
		float broke = smoothstep(2.0, 3.2, v_tau);
		float reach = smoothstep(4.6 * v_h, 1.6 * v_h, v_p.x + (n1 - 0.5) * 3.0);
		float behind = smoothstep(-13.0 * v_h, -1.0 * v_h, v_p.x);
		f = max(f, broke * reach * smoothstep(0.62 - 0.50 * behind, 0.80 - 0.42 * behind, cells + 0.10));
		// Splash zone where the lip lands.
		float hit = smoothstep(0.9, 1.4, v_tau) * exp(-pow((v_p.x / v_h - 1.45) * 1.5, 2.0));
		f = max(f, hit * smoothstep(0.30, 0.55, cells + 0.1));
	}
	f = clamp(f, 0.0, 1.0);

	// Never let the curtain or foam hide the rider: dissolve water between the camera and the board.
	float rider_d = length((VIEW_MATRIX * vec4(u_rider, 1.0)).xyz);
	if (v_kind > 0.5 || v_tau > 1.0) {
		float cut = smoothstep(1.7, 0.7, dist) + smoothstep(rider_d * 0.9, rider_d * 0.6, dist) * step(0.35, abs(1.0 - smoothstep(0.0, 0.16, length(SCREEN_UV - u_rider_uv))));
		if (cut > 0.02 && n3 * 0.5 + fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5) * 0.5 < cut) discard;
	}

	float fres = pow(1.0 - clamp(dot(n, normalize(VIEW)), 0.0, 1.0), 4.0);
	NORMAL = n;
	ALBEDO = mix(col, foam_col, f);
	ROUGHNESS = mix(0.10, 0.85, f);
	SPECULAR = mix(0.55, 0.2, f);
	EMISSION = glow * thin * (1.0 - f) * 0.16 + col * 0.10 + foam_col * f * 0.10 + vec3(0.55, 0.68, 0.74) * fres * (1.0 - f) * 0.20;
}

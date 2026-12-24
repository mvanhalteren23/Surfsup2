shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
#include "res://shaders/wave_shape.gdshaderinc"
// Draws the wave from the same tables the physics rides on (see scripts/sim/wave.gd).

// Baked by tools/make_textures.py. water: slopes + height. foam: lace, lumps, slopes of the lumps.
uniform sampler2D water_t : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D foam_t : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float u_rain = 0.0;
// Whitecaps torn off by a gale.
uniform float u_gale = 0.0;
uniform vec3 u_sun_dir = vec3(-0.6, 0.4, 0.7);
uniform vec3 u_sun = vec3(1.0);
uniform vec3 u_amb = vec3(0.5);
uniform float u_center_z;
uniform float u_wind;
uniform vec3 u_rider;
uniform vec2 u_rider_uv = vec2(0.5);
// deep: what the open water scatters back. glow: the light that comes through a thin wave.
uniform vec3 deep : source_color = vec3(0.008, 0.10, 0.15);
uniform vec3 mid : source_color = vec3(0.015, 0.26, 0.30);
uniform vec3 glow : source_color = vec3(0.16, 0.66, 0.56);

varying float v_tau;
varying float v_col;
varying float v_kind;
varying vec3 v_p;
varying float v_h;
varying vec3 v_ta;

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
	float lump = textureLod(foam_t, vec2(z * 0.045, a * 0.045 + u_time * 0.10), 3.0).g + 0.55 * textureLod(foam_t, vec2(z * 0.13, a * 0.12 - u_time * 0.21), 3.0).g;
	if (v_kind < 0.5) p += n * foam * (lump - 0.55) * 0.42 * h;
	v_ta = length(pq) > 1e-5 ? normalize(pq) : vec3(1.0, 0.0, 0.0);
	VERTEX = p;
	NORMAL = n;
	v_tau = tau;
	v_col = col;
	v_p = p;
	v_h = h;
}

vec2 sl(vec2 t) { return (t - 0.5) * 2.0; }

void fragment() {
	vec3 nw = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (!FRONT_FACING && v_kind > 0.5) nw = -nw;
	// a = distance along the water's path. Adding speed * time makes the texture ride with the water,
	// so you see it draw up the face the way real water does.
	float a = v_p.x - v_p.y * 1.15 + u_speed * u_time;
	float hy = clamp(v_p.y / v_h, 0.0, 1.2);
	float dist = length(VERTEX);
	float near = exp(-dist * 0.03);
	float far = smoothstep(50.0, 220.0, dist);
	float jet = step(0.5, v_kind);
	float j = v_col / float(NJ - 1);
	float steep = smoothstep(-5.0, -0.3, v_tau) * (1.0 - smoothstep(2.4, 3.6, v_tau));
	float in_wave = max(jet, smoothstep(-0.8 * v_h, 0.1, v_p.x) * (1.0 - smoothstep(2.0 * v_h, 4.0 * v_h, v_p.x)));
	float face = steep * in_wave;

	// --- Surface: big soft undulation, wind ripple, fine sparkle. The face pulls it all long and glassy.
	float pull = mix(1.0, 0.42, face);
	vec2 q = vec2(a * pull, v_p.z);
	vec4 w1 = texture(water_t, q / 27.0);
	vec4 w2 = texture(water_t, q.yx / vec2(9.0, 7.5) + vec2(0.31, u_time * 0.021));
	vec4 w3 = texture(water_t, q / 2.3 + vec2(u_time * 0.05, 0.17));
	vec2 s = sl(w1.rg) * 0.17 + sl(w2.gr) * 0.12 + sl(w3.rg) * 0.13 * near;
	s *= mix(1.0, 0.62, face) * (1.0 + 1.1 * max(u_wind, 0.0)) * mix(1.0, 0.45, far);

	if (u_rain > 0.01 && dist < 60.0) {
		// Drops: rings that jump to a new spot several times a second, and a rough, dull skin.
		float beat = floor(u_time * 9.0);
		vec2 cell = q * 3.2 + vec2(beat * 0.37, beat * 0.71);
		vec2 c = fract(cell) - 0.5;
		float pick = fract(sin(dot(floor(cell), vec2(41.3, 289.1)) + beat) * 43758.5);
		float ring = sin((length(c) - fract(u_time * 9.0) * 0.45) * 42.0) * smoothstep(0.45, 0.1, length(c)) * step(0.55, pick);
		s += normalize(c + 1e-4) * ring * 0.55 * u_rain * exp(-dist * 0.06);
	}

	// --- Where the foam is (0..1), before breaking it into lace.
	float cov = 0.0;
	float wob = w1.b - 0.5;
	if (v_kind > 0.5) {
		// The lip leaves as clear water and tears itself white on the way down.
		cov = mix(0.22, 1.08, pow(clamp(j * 1.15, 0.0, 1.0), 1.15)) + wob * 0.35;
	} else {
		// Old foam drawn up the face, and patches on the flat from the waves before.
		cov = 0.17 * face * smoothstep(0.02, 0.35, hy) * smoothstep(1.02, 0.75, hy);
		cov += 0.30 * smoothstep(0.5 * v_h, 3.0 * v_h, v_p.x) * smoothstep(-6.0, 1.0, v_tau) * smoothstep(-0.1, 0.35, wob);
		cov = max(cov, u_gale * 0.62 * smoothstep(0.02, 0.34, wob + (w2.b - 0.5) * 0.35) * (1.0 - 0.6 * face));
		cov = max(cov, smoothstep(-1.1, 0.2, v_tau) * smoothstep(0.90, 1.0, hy) * in_wave * (0.75 + wob));
		float broke = smoothstep(2.0, 3.2, v_tau);
		float reach = smoothstep(4.8 * v_h, 1.9 * v_h, v_p.x + wob * 9.0);
		// Behind the wave the white dissolves slowly.
		float behind = smoothstep(-15.0 * v_h, -0.6 * v_h, v_p.x);
		cov = max(cov, broke * reach * mix(0.26, 1.08, behind * behind));
		cov = max(cov, smoothstep(0.9, 1.4, v_tau) * exp(-pow((v_p.x / v_h - 1.45) * 1.5, 2.0)) * 1.05);
	}
	cov = clamp(cov, 0.0, 1.1);
	vec2 fq = mix(vec2(v_p.z / 8.0, a / 8.0), vec2(v_p.z / 7.0, a / 11.5), clamp(face + jet, 0.0, 1.0));
	vec4 f1 = texture(foam_t, fq);
	vec4 f2 = texture(foam_t, fq.yx * 2.7 + 0.37);
	float lace = f1.r * 0.80 + f2.r * 0.20;
	float f = smoothstep(1.0 - cov - 0.09, 1.0 - cov + 0.13, lace) * smoothstep(0.0, 0.06, cov);
	f = mix(f, clamp(cov, 0.0, 1.0), far * 0.85);
	float thick = smoothstep(0.55, 1.0, cov) * f;
	float puff = f1.g * 0.6 + f2.g * 0.4;

	// Never let the curtain or foam hide the rider: dissolve water between the camera and the board.
	float hash = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5);
	if (v_kind > 0.5 || v_tau > 1.0) {
		float rider_d = length((VIEW_MATRIX * vec4(u_rider, 1.0)).xyz);
		float cut = mix(smoothstep(0.9, 0.4, dist), smoothstep(1.7, 0.7, dist), jet) + smoothstep(rider_d * 0.9, rider_d * 0.6, dist) * (1.0 - smoothstep(0.03, 0.17, length((SCREEN_UV - u_rider_uv) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0))));
		if (cut > 0.02 && f1.r * 0.45 + hash * 0.55 < cut) discard;
	}
	// The edge of the lip is ragged, not cut with scissors.
	if (v_kind > 0.5 && lace < smoothstep(0.72, 1.0, j) * 0.8) discard;

	// --- Light. Water swallows red first, so how thick the wave is decides its colour.
	vec2 fs = (sl(f1.ba) + sl(f2.ab) * 0.7) * mix(0.25, 1.0, thick);
	vec2 sn = mix(s, fs * 0.45, f);
	vec3 n = normalize(nw - (vec3(0.0, 0.0, 1.0) * sn.y + v_ta * sn.x) * sign(dot(nw, nw) + 1.0));
	vec3 view_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float through = mix(7.0, 0.45, smoothstep(0.25, 1.02, hy)) * v_h / 5.0;
	through = mix(through, 0.35 + 0.5 * (1.0 - j), jet) + (w1.b - 0.5) * 0.9 + sn.x * 1.2;
	through = max(through, 0.15);
	vec3 pass = exp(-vec3(0.62, 0.150, 0.165) * through);
	float back = 0.35 + 0.95 * pow(clamp(dot(-view_w, normalize(u_sun_dir)), 0.0, 1.0), 2.0);
	vec3 lit = glow * pass * (u_sun * back * 0.75 + u_amb * 0.35) * face * exp(-through * 0.20);
	float facing = clamp(dot(n, view_w), 0.0, 1.0);
	vec3 body = mix(deep, mid, clamp(0.10 + 0.55 * hy * face + wob * 0.35, 0.0, 1.0)) * (u_amb * 0.75 + u_sun * 0.18);
	// Air stirred into the water turns it milky before it turns white.
	vec3 milk = mix(mid, vec3(0.55, 0.80, 0.78), 0.45) * (u_amb * 0.5 + u_sun * 0.22);
	vec3 water = (body + lit) * mix(0.75, 1.0, facing);
	water = mix(water, milk, clamp(cov * 1.1 - 0.10, 0.0, 0.62) * (0.45 + 0.55 * f2.g));

	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(vec3(0.012, 0.03, 0.035), vec3(0.84, 0.95, 0.93) * mix(1.0, mix(0.55, 1.04, puff), thick), f);
	ROUGHNESS = mix(mix(0.05, 0.24, 1.0 - exp(-dist * 0.012)), 0.92, f);
	SPECULAR = mix(0.36, 0.15, f);
	// Sun behind thin foam and spray lights it from inside.
	vec3 pale = mix(vec3(dot(u_sun, vec3(0.3, 0.6, 0.1))) * vec3(0.98, 1.04, 0.94), u_sun, 0.30);
	vec3 inner = pale * back * mix(0.17, 0.17 * puff + 0.07, thick);
	EMISSION = water * (1.0 - f) + vec3(0.92, 0.97, 1.0) * inner * f;
}

shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
#include "res://shaders/wave_shape.gdshaderinc"
#include "res://shaders/water_fx.gdshaderinc"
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
// Where the board is, which way it points, and how far it is off the water: for its shadow and reflection.
uniform vec3 u_board;
uniform vec3 u_board_f = vec3(0.0, 0.0, 1.0);
uniform vec3 u_board_n = vec3(0.0, 1.0, 0.0);
uniform float u_board_gap = 0.0;
// The surfer and board seen in the water under them (see MirrorView). u_mirror 0 = off.
uniform sampler2D mirror_t : filter_linear, repeat_disable, hint_default_transparent;
uniform float u_mirror = 0.0;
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
varying float v_hol;
// Light in the water that came straight from the sun, so shadows can take it away again.
varying vec3 v_sunlit;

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
	v_hol = reef(z).z;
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
	// Procedural ripples on top, close up only: they ride with the water and never repeat.
	if (dist < 22.0) {
		vec2 pq = q * vec2(5.2, 4.3) + vec2(u_time * 0.55, -u_time * 0.31);
		vec3 n1 = fx_noised(pq);
		vec3 n2 = dist < 13.0 ? fx_noised(pq * mat2(vec2(1.62, 1.18), vec2(-1.18, 1.62)) + u_time * 0.8) * smoothstep(13.0, 9.0, dist) : vec3(0.0);
		s += (n1.yz * 0.055 + n2.yz * 0.032) * smoothstep(22.0, 9.0, dist) * mix(1.0, 0.7, face);
	}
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
	float facing = clamp(dot(n, view_w), 0.0, 1.0);
	// Light scatters inside the wave before it gets out: ripples that lean to the sun pass more of it, and
	// the thin crest carries a glow of its own that is strongest edge-on.
	float lean = 0.80 + 0.45 * clamp(0.5 - 0.5 * dot(n, u_sun_dir) + sn.x * 0.8, 0.0, 1.0);
	float rim = pow(1.0 - facing, 3.0) * smoothstep(0.55, 1.0, hy) * face;
	vec3 lit_s = glow * pass * u_sun * back * (0.70 * lean + 0.40 * rim) * face * exp(-through * 0.20);
	vec3 lit_a = glow * pass * u_amb * 0.35 * face * exp(-through * 0.20);
	// Dark where the sky can't reach: under the lip, and right under the board.
	float roof = v_hol * smoothstep(0.25, 1.3, v_tau) * (1.0 - smoothstep(3.0, 4.2, v_tau)) * smoothstep(2.0 * v_h, 0.6 * v_h, v_p.x) * smoothstep(-0.6 * v_h, 0.1 * v_h, v_p.x);
	float occ = 1.0 - 0.34 * max(roof * smoothstep(1.05, 0.5, hy), jet * v_hol * 0.5);
	vec3 rel = v_p - u_board;
	float along = clamp(dot(rel, u_board_f), -0.75, 0.75);
	float off = length(rel - u_board_f * along);
	occ *= 1.0 - 0.62 * exp(-off * off / (0.10 + u_board_gap * u_board_gap)) * exp(-u_board_gap * 2.5);
	vec3 tone = mix(deep, mid, clamp(0.10 + 0.55 * hy * face + wob * 0.35, 0.0, 1.0));
	// Air stirred into the water turns it milky before it turns white.
	vec3 milk = mix(mid, vec3(0.55, 0.80, 0.78), 0.45);
	float milky = clamp(cov * 1.1 - 0.10, 0.0, 0.62) * (0.45 + 0.55 * f2.g);
	float dim = mix(0.75, 1.0, facing);
	vec3 water_a = mix((tone * u_amb * 0.75 + lit_a) * dim, milk * u_amb * 0.5, milky);
	vec3 water_s = mix((tone * u_sun * 0.18 + lit_s) * dim, milk * u_sun * 0.22, milky);
	// Caustics: the net of light on the reef below, seen where you look down into the flat water, and
	// thrown up off the surface onto the inside of the tube.
	float down = smoothstep(0.30, 0.75, facing) * (1.0 - face) * smoothstep(0.4 * v_h, 1.6 * v_h, v_p.x) * (1.0 - jet);
	float inside = max(roof * face, jet * v_hol * (FRONT_FACING ? 0.4 : 1.0));
	float net_a = max(down * 0.55, inside) * (1.0 - f) * smoothstep(60.0, 18.0, dist);
	if (net_a > 0.02) {
		vec2 cp = (jet > 0.5 ? vec2(v_col * 0.33, v_p.z) : q) + s * 1.6;
		float net = fx_caustic(cp / 5.5, u_time * 0.55 + 9.0);
		water_s += mix(mid, vec3(0.50, 0.90, 0.84), 0.6) * u_sun * net * net_a * 0.42;
	}

	// The surfer mirrored in the water. The mirror camera stands below the surface looking up, so its
	// picture is flipped left to right; ripples smear it.
	vec4 mir = vec4(0.0);
	float touch_w = u_mirror * smoothstep(1.3, 0.3, abs(dot(rel, u_board_n))) * smoothstep(9.0, 3.0, length(rel)) * (1.0 - f);
	if (touch_w > 0.01 && v_kind < 0.5) {
		vec3 bent = (VIEW_MATRIX * vec4(n - u_board_n, 0.0)).xyz;
		mir = texture(mirror_t, vec2(1.0 - SCREEN_UV.x, SCREEN_UV.y) + vec2(-bent.x, -bent.y) * 0.10) * touch_w;
	}
	float fres = 0.02 + 0.98 * pow(1.0 - facing, 5.0);
	float mirror_k = clamp(fres * 1.6 + 0.10, 0.0, 0.75);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = mix(vec3(0.012, 0.03, 0.035), vec3(0.84, 0.95, 0.93) * mix(1.0, mix(0.55, 1.04, puff), thick), f);
	ROUGHNESS = mix(mix(0.05, 0.24, 1.0 - exp(-dist * 0.012)), 0.92, f);
	SPECULAR = mix(0.36, 0.15, f) * (1.0 - 0.8 * mir.a);
	AO = occ;
	// Sun behind thin foam and spray lights it from inside.
	vec3 pale = mix(vec3(dot(u_sun, vec3(0.3, 0.6, 0.1))) * vec3(0.98, 1.04, 0.94), u_sun, 0.30);
	vec3 inner = pale * back * mix(0.17, 0.17 * puff + 0.07, thick);
	v_sunlit = water_s * (1.0 - f) * (1.0 - mir.a * mirror_k) * mix(1.0, occ, 0.6) + vec3(0.92, 0.97, 1.0) * inner * f;
	EMISSION = water_a * (1.0 - f) * occ * (1.0 - mir.a * mirror_k) + mir.rgb * mirror_k;
	FOG = fx_air(CAMERA_POSITION_WORLD, v_p, 0.45 + 0.12 * hash);
}

// The usual sun on a surface, plus the sunlight scattered inside the water. A shadow takes away both.
void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
		DIFFUSE_LIGHT += nl * ATTENUATION * LIGHT_COLOR / PI;
		vec3 hv = normalize(LIGHT + VIEW);
		float nh = clamp(dot(NORMAL, hv), 0.0, 1.0);
		float nv = max(dot(NORMAL, VIEW), 1e-3);
		float r2 = max(ROUGHNESS * ROUGHNESS, 0.002);
		float dd = nh * r2;
		float kk = r2 / (1.0 - nh * nh + dd * dd);
		float vis = 0.5 / max(mix(2.0 * nl * nv, nl + nv, r2), 1e-3);
		float fr = 0.021 + 0.979 * pow(1.0 - clamp(dot(LIGHT, hv), 0.0, 1.0), 5.0);
		SPECULAR_LIGHT += nl * kk * kk / PI * vis * fr * ATTENUATION * LIGHT_COLOR * SPECULAR_AMOUNT;
		// Scattered light creeps into a shadow, so it is soft and never black.
		SPECULAR_LIGHT += v_sunlit * mix(0.34, 1.0, ATTENUATION);
	}
}

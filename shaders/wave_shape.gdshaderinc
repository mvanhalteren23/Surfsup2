// Where the water is. Shared by everything drawn on the wave, so it all sits on the same surface.
uniform sampler2D surf_tab : filter_nearest, repeat_disable;
uniform sampler2D jet_tab : filter_nearest, repeat_disable;
uniform sampler2D reef_tab : filter_nearest, repeat_disable;
uniform float u_time;
uniform float u_height;
uniform float u_speed;
uniform float u_shift;
uniform float u_chop;
// Waves still on their way: x = where, y = how tall.
uniform vec2 u_swells[4];

const float TAU_MIN = -10.0;
const float TAU_STEP = 0.25;
const int NT = 97;
const int NQ = 72;
const int NJ = 20;
const float REEF_Z0 = -120.0;
const int REEF_N = 640;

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


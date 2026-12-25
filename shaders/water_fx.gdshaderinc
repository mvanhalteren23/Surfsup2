// Light and air shared by the water, the land, the board and the bodies.
// WaveView.share_fx() hands these to every material in WaveView.fx.
uniform sampler2D fx_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 fx_sun_dir = vec3(-0.6, 0.4, 0.7);
uniform vec3 fx_sun = vec3(1.0);
uniform vec3 fx_haze : source_color = vec3(0.7, 0.78, 0.84);
// Even haze per metre, and how thick the low mist lies on the water.
uniform float fx_haze_d = 0.00055;
uniform float fx_mist = 0.0;
uniform float fx_time = 0.0;
// How fast the wave (and everything measured from it) runs over the still water.
uniform float fx_speed = 8.0;

float fx_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Procedural noise: value in x, slope in yz. No picture behind it, so it never repeats or blurs up close.
vec3 fx_noised(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	vec2 du = 30.0 * f * f * (f * (f - 2.0) + 1.0);
	float a = fx_hash(i);
	float b = fx_hash(i + vec2(1.0, 0.0));
	float c = fx_hash(i + vec2(0.0, 1.0));
	float d = fx_hash(i + vec2(1.0, 1.0));
	float k = a - b - c + d;
	return vec3(a + (b - a) * u.x + (c - a) * u.y + k * u.x * u.y, du * vec2(b - a + k * u.y, c - a + k * u.x));
}

// Sunlight focused by ripples into a moving net. 0 .. about 1.
float fx_caustic(vec2 p, float t) {
	vec2 uv = mod(p * TAU, TAU) - 250.0;
	vec2 i = uv;
	float c = 1.0;
	for (int n = 0; n < 3; n++) {
		float s = t * (1.0 - 3.5 / float(n + 1));
		i = uv + vec2(cos(s - i.x) + sin(s + i.y), sin(s - i.y) + cos(s + i.x));
		c += 1.0 / length(vec2(uv.x / (sin(i.x + s) * 200.0), uv.y / (cos(i.y + s) * 200.0)));
	}
	c = 1.17 - pow(c / 3.0, 1.4);
	return clamp(pow(abs(c), 8.0), 0.0, 1.0);
}

// Air between the camera and `p`: even haze, plus mist that lies low on the sea in drifting banks and
// lights up toward the sun. Walks the line of sight in three steps; close by, where there is hardly any, it
// doesn't bother with banks. rgb = its colour, a = how much of it.
vec4 fx_air(vec3 cam, vec3 p, float dither) {
	vec3 ray = p - cam;
	float len = length(ray);
	vec3 dir = ray / max(len, 1e-3);
	float mist = 0.0;
	if (fx_mist > 0.0001) {
		float reach = min(len, 260.0);
		if (len < 22.0) {
			mist = exp(-max(cam.y + p.y, 0.0) * 0.085) * 0.45 * len * fx_mist;
		} else {
			for (int i = 0; i < 3; i++) {
				vec3 q = cam + dir * reach * (float(i) + dither) * 0.3333;
				float bank = textureLod(fx_noise, vec2(q.x + fx_speed * fx_time, q.z + fx_time * 1.7) / 120.0 + q.y * 0.004, 4.5).g;
				mist += exp(-max(q.y, 0.0) * 0.17) * mix(0.45, 1.6 * smoothstep(0.42, 0.80, bank), smoothstep(22.0, 60.0, len));
			}
			mist *= reach * 0.3333 * fx_mist;
		}
	}
	float a = 1.0 - exp(-len * fx_haze_d - mist);
	float s = max(dot(dir, fx_sun_dir), 0.0);
	return vec4(fx_haze * (0.92 + 0.08 * s) + fx_sun * (0.05 * s * s + 0.20 * pow(s, 14.0)), a);
}

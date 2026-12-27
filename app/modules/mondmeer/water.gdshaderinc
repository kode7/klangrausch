// The shape of the sea. In here y points from the listener to where the waves come from.
const int WAVES = 26;
const int TRACES = 14;
const float REEF = 5.0;  // metres ahead: here they break
uniform vec4 waves[WAVES];  // metres to go, height, seconds to go, a number of its own
uniform int many = 0;
uniform vec4 traces[TRACES];  // x, z, age, strength
uniform float from = 0.0;
uniform float swell = 0.3;
uniform vec2 gone_by = vec2(0.0);  // how far the glider has flown
uniform float heading = 0.0;

struct Sea {
	float h;
	vec2 slope;
	float crest;  // where a wave is about to break
	float foam;
};

vec2 to_sea(vec2 p) { float c = cos(from), s = sin(from); return vec2(p.x * c + p.y * s, p.x * s - p.y * c); }
vec2 to_world(vec2 q) { float c = cos(from), s = sin(from); return vec2(q.x * c + q.y * s, q.x * s - q.y * c); }
// The water itself, past which the glider flies.
vec2 on_water(vec2 p) { float c = cos(heading), s = sin(heading); return vec2(p.x * c - p.y * s, p.x * s + p.y * c) + gone_by; }

// The glider leaves a lane: under it the waves are low, to its left and right they stand as walls.
float lane(vec2 q) { return 0.24 + 0.76 * smoothstep(1.4, 6.0, length(vec2(q.x, q.y * 0.30))); }

Sea sea_at(vec2 place, vec2 water) {
	Sea s = Sea(0.0, vec2(0.0), 0.0, 0.0);
	vec2 q = to_sea(place);
	float ease = lane(q);
	for (int i = 0; i < 5; i++) {
		float f = float(i);
		vec2 k = vec2(sin(f * 2.4 + 0.6) * 0.75, 1.0 - 0.18 * f) * (0.32 + 0.27 * f);
		float a = 0.050 / (1.0 + 0.55 * f) * swell, x = dot(k, water) + clock * (0.85 + 0.38 * f) + f * 2.1;
		s.h += a * sin(x);
		s.slope += a * cos(x) * k;
	}
	float bend = 0.9 * sin(q.x * 0.21 + 1.0) + 0.5 * sin(q.x * 0.47 + 4.0) + 0.020 * q.x * q.x / (1.0 + 0.03 * abs(q.x));
	float bent = 0.9 * 0.21 * cos(q.x * 0.21 + 1.0) + 0.5 * 0.47 * cos(q.x * 0.47 + 4.0) + 0.040 * q.x / (1.0 + 0.03 * abs(q.x));
	for (int i = 0; i < many; i++) {
		vec4 w = waves[i];
		float d = w.x, wide = 0.45 + 0.050 * max(d, 0.0) + 0.17 * w.y;
		float u = q.y - d + bend * smoothstep(3.0, 16.0, d + 2.0);
		if (abs(u) > wide * 4.5 + 9.0) continue;
		// It grows until it breaks, and dies away behind the glider.
		float a = w.y * (0.34 + 0.66 * exp(-max(d - REEF, 0.0) * 0.050)) * (w.z < 0.0 ? exp(w.z * 0.9) : 1.0);
		a *= 0.74 + 0.26 * sin(q.x * (0.13 + 0.17 * w.w) + w.w * 40.0);
		float steep = smoothstep(1.2, 0.0, w.z), side = wide * (u < 0.0 ? 1.0 - 0.52 * steep : 1.0 + 0.5 * steep);
		float x = u / side, p = bump(x), down = -2.0 * x * p * a / side;
		s.h += a * p;
		s.slope += to_world(vec2(down * bent, down));
		float tall = clamp(a * 1.5, 0.0, 1.0);
		s.crest += p * p * p * p * tall * smoothstep(5.0, 0.3, w.z) * (w.z < 0.0 ? exp(w.z * 1.6) : 1.0);
		// Broken, it leaves foam behind that drifts past.
		float left = smoothstep(0.12, -0.08, w.z) * exp(min(w.z, 0.0) * 0.55);
		float behind = smoothstep(-0.4 * wide, 0.2, u) * smoothstep(1.2 + min(-w.z, 3.0) * 2.4, 0.0, u);
		s.foam += left * tall * (behind * 0.60 + p * 1.1);
	}
	s.h *= ease;
	s.slope *= ease;
	return s;
}

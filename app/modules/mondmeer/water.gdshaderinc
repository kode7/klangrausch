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
uniform float ride = 0.0;  // metres the glider is above the calm sea, on the wave it rides

struct Sea {
	float h;
	float rise;  // what the ridden wave adds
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

// The wave the glider rides on. It is level under the deck, falls away ahead, and its lip stands
// behind and reaches forward on both sides. Below zero it is the trough one has plunged into.
float ridden(vec2 p, out float lip) {
	float far = length(p), up = max(ride, 0.0), long = 5.0 + 1.7 * up;
	float a = -p.y - 0.22 * (sqrt(p.x * p.x + 16.0) - 4.0) + 0.6 * sin(p.x * 0.31 + clock * 0.3) * smoothstep(3.0, 7.0, far);
	float body = (1.0 - smoothstep(1.9, 1.9 + long, a)) * smoothstep(-8.0 - 1.2 * long, -6.5, a);
	lip = bump((a + 5.0) / 2.2) * smoothstep(3.0, 5.5, far);
	return (ride * body + up * 0.30 * lip) * (0.35 + 0.65 * exp(-p.x * p.x * 0.0005));
}

Sea sea_at(vec2 place, vec2 water) {
	Sea s = Sea(0.0, 0.0, vec2(0.0), 0.0, 0.0);
	vec2 q = to_sea(place);
	float ease = lane(q);
	for (int i = 0; i < 5; i++) {
		float f = float(i);
		vec2 k = vec2(sin(f * 2.4 + 0.6) * 0.75, 1.0 - 0.18 * f) * (0.32 + 0.27 * f);
		float a = 0.050 / (1.0 + 0.55 * f) * swell, x = dot(k, water) + clock * (0.85 + 0.38 * f) + f * 2.1;
		s.h += a * sin(x);
		s.slope += a * cos(x) * k;
	}
	ease *= 1.0 - 0.88 * smoothstep(3.0, 8.0, ride) * smoothstep(60.0, 12.0, length(place));  // nothing stands in the way of the view down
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
	s.crest *= 1.0 - 0.8 * smoothstep(3.0, 8.0, ride) * smoothstep(60.0, 12.0, length(place));
	s.foam *= 1.0 - 0.7 * smoothstep(3.0, 8.0, ride);
	s.slope *= ease;
	float lip, other;
	s.rise = ridden(place, lip);
	s.slope += (vec2(ridden(place + vec2(0.1, 0.0), other), ridden(place + vec2(0.0, 0.1), other)) - s.rise) * 10.0;
	float tower = smoothstep(1.5, 7.0, ride);
	s.crest += lip * tower * 0.85;
	s.foam += (lip * 0.9 + 0.35 * bump((place.y + 6.0) / 6.0)) * tower;
	return s;
}

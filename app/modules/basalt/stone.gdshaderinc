// How high each column stands. Every one is asked for itself and for each of its neighbours.
const int RINGS = 9;
const int HUSHES = 8;
const int DRAWN = 4;
const float FLOOR = -1.7;
uniform vec4 rings[RINGS];  // how far out, how high, how wide
uniform vec4 hushes[HUSHES];  // x, z, how quiet it is there, 1 floor and -1 roof
uniform vec4 drawn[DRAWN];  // the column a hand pulls at: x, z, metres, and again which side
uniform vec3 hot : source_color = vec3(1.0, 0.3, 0.05);
uniform vec3 cold : source_color = vec3(0.3, 0.78, 1.0);
uniform vec3 night : source_color = vec3(0.02, 0.07, 0.15);
uniform float still = 0.0;  // before a drop
uniform float wide_open = 0.0;  // after it
uniform float ember = 0.4;
uniform float organ = 0.6;
uniform vec2 pop = vec2(0.0);
uniform vec2 arms = vec2(0.0);
uniform float clock = 0.0;
uniform float turn = 0.0;
uniform vec4 steps[6];  // x, z, seconds ago, strength
uniform float joy = 0.0;
uniform float throb = 9.0;
uniform float ride = 0.0;  // metres the dance floor has been pulled up; the hall sinks by as much

// 0 straight ahead, 1 behind
float around(vec2 c) { return abs(atan(c.x, -c.y)) / 3.14159; }

// The hall is open towards the sea.
float mouth(vec2 c) { return 1.0 - smoothstep(0.10, 0.21, around(c) + 0.05 * (noise2(c * 0.4) - 0.5)); }

float jump(vec2 c, float r, float own) {
	float h = 0.0;
	for (int i = 0; i < RINGS; i++) {
		vec4 w = rings[i];
		if (w.y > 0.0) h += w.y * bump((r - w.x) / w.z) * (0.55 + 0.9 * own);
	}
	return h;
}

// What the feet set going: a ring that runs out from every step.
float trodden(vec2 c) {
	float h = 0.0;
	for (int i = 0; i < 6; i++) {
		vec4 s = steps[i];
		if (s.w > 0.0) h += s.w * bump((length(c - s.xy) - 3.4 * s.z) / 0.42) * exp(-s.z * 1.5);
	}
	return h + joy * 0.8 * bump((length(c) - 4.2 * throb) / 0.5) * exp(-throb * 1.6);
}

// Where a hand presses down on the music: 1 is silence.
float hushed(vec2 c, float side) {
	float q = 0.0;
	for (int i = 0; i < HUSHES; i++) {
		vec4 l = hushes[i];
		if (l.z > 0.0 && l.w * side > 0.0) q += l.z * smoothstep(1.0, 0.35, length(c - l.xy) / (1.9 + 0.12 * length(c)));
	}
	return min(q, 1.0);
}

// How much a column belongs to the bunch a hand pulls at: 1 for the one it holds, less and less around it.
float bunch(vec2 c, vec4 l, float wider) {
	float d = length(c - l.xy);
	return d < 0.03 ? 1.0 : 0.94 * bump(d / ((1.15 + 0.085 * length(l.xy)) * wider));
}

// What hands have pulled out. The stone on the other side gives way, so that the gap between
// floor and roof stays about the same.
float tugged(vec2 c, float side) {
	float h = 0.0, way = 0.0, taken = 0.0;
	for (int i = 0; i < DRAWN; i++) {
		vec4 l = drawn[i];
		if (l.z == 0.0) continue;
		if (l.w * side > 0.0) {
			float k = bunch(c, l, 1.0);
			h += l.z * k * (0.86 + 0.14 * hash2(c * 5.1));
			taken = max(taken, k * min(abs(l.z), 1.0));
		} else way += 0.92 * l.z * bunch(c, l, 1.25);
	}
	return h + way * (1.0 - taken);  // unless another hand pulls right there
}

// The dance floor pulled up with its neighbours: a hill of columns, and the roof above makes room.
float lifted(float r, float side) {
	return ride * (side > 0.0 ? bump(max(r - 2.0, 0.0) / 1.7) : bump(max(r - 1.5, 0.0) / 4.5));
}

float floor_at(vec2 c) {
	float r = length(c), own = hash2(c * 3.17 + 5.0), a = around(c);
	float out_there = smoothstep(1.9, 3.3, r);
	float walls = smoothstep(10.5, 17.5, r) * (1.0 - 0.97 * mouth(c));
	float h = (own - 0.5) * 0.26 + (noise2(c * 0.33 + 8.0) - 0.42) * 1.7 * smoothstep(2.6, 7.0, r);
	h += 0.055 * max(r - 4.0, 0.0) * (1.0 - mouth(c));
	h -= mouth(c) * smoothstep(5.0, 14.0, r) * 1.6;
	// Pipes: the lowest tone stands ahead on both sides of the mouth, the highest one behind.
	float belt = smoothstep(3.4, 6.5, r) * (1.0 - smoothstep(11.0, 15.0, r));
	float x = clamp((a - 0.12) / 0.88 * 0.86 + 0.03 * (own - 0.5), 0.0, 1.0);
	float loud = mix(spec_calm(x), spec(x), 0.45) * (1.0 + 1.2 * x);
	float moves = belt * loud * organ * 2.7 * (0.45 + 0.75 * own);
	moves += belt * mix(arms.x, arms.y, smoothstep(-1.5, 1.5, c.x)) * 2.6 * (0.5 + 0.5 * own);
	moves += jump(c, r, own);
	moves += pop.y * step(0.90, fract(own * 13.7 + pop.x)) * 0.55;
	float q = hushed(c, 1.0);
	h = mix(h + moves * (1.0 - q), -0.05 + 0.03 * own, still * (1.0 - smoothstep(12.0, 16.0, r)));
	h = mix(h, -1.5 + 0.12 * own, q);
	h += tugged(c, 1.0);
	h += trodden(c) * 0.55 * smoothstep(5.5, 2.4, r) * (0.5 + own);
	return FLOOR + h * out_there + lifted(r, 1.0) * (1.0 + 0.10 * (own - 0.5) * out_there) + walls * (1.0 - 0.55 * q) * (9.5 + 3.5 * (own - 0.5) + 3.0 * noise2(c * 0.21));
}

// The roof hangs like broken pipes. After a drop it opens from the middle, one after the other.
float roof_at(vec2 c) {
	float r = length(c), own = hash2(c * 3.17 + 9.0);
	float h = 7.2 - 2.1 * own * own - 2.4 * noise2(c * 0.26 + 3.0) + 0.02 * r * r * (1.0 - mouth(c));
	float q = hushed(c, -1.0);
	h -= (0.35 * jump(c, r, own) + 0.8 * still) * (1.0 - q);
	h += 2.6 * q + tugged(c, -1.0) + lifted(r, -1.0);
	float away = clamp(wide_open * 2.1 - r * 0.085 - 0.5 * own, 0.0, 1.0);
	return h + away * away * 26.0;
}

float level_of(vec2 c, float side) { return side > 0.0 ? floor_at(c) : roof_at(c); }

vec3 outside(vec3 d) {
	float ahead = max(dot(normalize(vec3(d.x, 0.0, d.z) + 1e-5), vec3(0.0, 0.0, -1.0)), 0.0);
	float low = exp(-abs(d.y - 0.03) * 5.0);
	vec3 c = night * (0.35 + 0.9 * low);
	c += cold * low * (0.10 + 0.62 * ahead * ahead * ahead) * (1.0 - 0.72 * still);
	return c;
}

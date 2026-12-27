// What all parts of the studio share: its colours, its light, and the faders.
const int CHANNELS = 16;
const float EACH = 0.2617994;
uniform float level[CHANNELS];
uniform float gain[CHANNELS];
uniform float aim[CHANNELS];
uniform vec2 rings[7];  // seconds since a stroke, how strong it still is
uniform vec4 steps[6];
uniform vec3 shell : source_color = vec3(0.7);
uniform vec3 dark : source_color = vec3(0.04);
uniform vec3 lamp : source_color = vec3(1.0, 0.4, 0.1);
uniform vec3 lamp2 : source_color = vec3(0.1, 0.9, 0.8);
uniform vec3 above : source_color = vec3(1.0);
uniform float hush = 0.0;
uniform float open = 0.0;
uniform float bars = 0.0;
uniform float spread = 0.5;
uniform float joy = 0.0;
uniform float clock = 0.0;

float rounded(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r; }
// 1 inside, 0 outside, soft over a width of w
float inside(float d, float w) { return smoothstep(w, -w, d); }

// Which part of the music belongs to a direction: low on the left, high on the right, and behind
// the listener back again.
float part_of(float angle) {
	float a = angle / 2.0943951;  // -1 to 1 along the desk
	return abs(a) < 1.0 ? 0.5 + 0.5 * a : (a > 0.0 ? 1.0 - (a - 1.0) * 1.0 : (-a - 1.0) * 1.0);
}
float gain_of(float x) {
	float n = clamp(x * float(CHANNELS) - 0.5, 0.0, float(CHANNELS) - 1.001);
	return mix(gain[int(n)], gain[int(n) + 1], fract(n));
}

// The wave of the music without corners.
float curve(float x) { float t = x * 128.0; return wav((floor(t) + smoothstep(0.0, 1.0, fract(t)) + 0.5) / 128.0); }

float hit(float far) {  // waves that run out from the front
	float w = 0.0;
	for (int i = 0; i < 7; i++) w += rings[i].y * bump((far - 7.5 * rings[i].x) / 0.9);
	return w;
}

// A big soft lamp circles slowly under the roof, a second one stands still.
vec3 light_on(vec3 p, vec3 n, vec3 v, float rough) {
	vec3 a = vec3(2.3 * sin(clock * 0.11), 4.2, 2.3 * cos(clock * 0.11)), b = vec3(0.0, 2.6, 0.0);
	vec3 la = a - p, lb = b - p;
	float da = length(la), db = length(lb);
	la /= da; lb /= db;
	float key = max(dot(n, la) * 0.85 + 0.15, 0.0) * 17.0 / (6.0 + da * da), fill = max(dot(n, lb) * 0.7 + 0.3, 0.0) * 6.0 / (6.0 + db * db);
	float gloss = pow(max(dot(n, normalize(la - v)), 0.0), mix(90.0, 14.0, rough)) * mix(1.2, 0.18, rough) * 6.0 / (4.0 + da * da);
	return above * (key + fill + gloss) * (1.0 - 0.82 * hush) * (0.82 + 0.3 * a_calm);
}

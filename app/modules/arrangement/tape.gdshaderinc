// The tape and the tunnel it runs through. Heights are measured from the floor.
const float LONG = 2048.0;
const float HOPS = 50.0;
const float HEAD = -1.7;
uniform sampler2D tape : filter_linear, repeat_enable;
uniform float tape_now = 0.0;
uniform vec4 notes[256];  // seconds to go, lane, strength, a number
uniform vec4 gates[4];  // seconds to go, strength
uniform vec4 steps[6];
uniform float solo[9];
uniform vec3 ca : source_color = vec3(1.0, 0.2, 0.4);
uniform vec3 cb : source_color = vec3(1.0, 0.6, 0.1);
uniform vec3 cc : source_color = vec3(0.1, 0.7, 1.0);
uniform vec3 head : source_color = vec3(0.8, 1.0, 0.9);
uniform vec3 night : source_color = vec3(0.02);
uniform float speed = 1.7;  // metres per second
uniform float beat_now = 0.0;
uniform float period = 0.5;
uniform float hush = 0.0;
uniform float open = 0.0;
uniform float joy = 0.0;
uniform float throb = 9.0;
uniform float clock = 0.0;
uniform float sure = 0.0;
uniform vec4 times;  // minutes, seconds, tempo, how far through the track

float inside(float d, float w) { return smoothstep(w, -w, d); }
float rounded(vec2 p, vec2 b, float r) { vec2 q = abs(p) - b + r; return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r; }

vec4 on_tape(float row, float t) { return textureLod(tape, vec2(tape_now + t * HOPS / LONG, (row + 0.5) / 5.0), 0.0); }

// 0 to 1 all around, 0 at the feet. Gives the place, and which way is inwards.
vec3 tunnel(float turn, float z, out vec3 inward) {
	float a = turn * 6.2831853, wide = 1.0 - 0.20 * hush + 0.42 * open;
	vec2 s = vec2(3.6, 2.05) * vec2(wide, wide);
	// The floor stays where it is, whatever the walls do.
	float y = 1.75 - s.y * cos(a);
	y = mix(y, 1.75 - 2.05 * cos(a), smoothstep(-0.2, 0.75, cos(a)));
	inward = normalize(vec3(-sin(a) / s.x, cos(a) / s.y, 0.0));
	return vec3(s.x * sin(a), y, z);
}

float loud_of(int lane, float t, float soft) {
	vec4 fine = on_tape(0.0, t), slow = on_tape(1.0, t), more = on_tape(4.0, t);
	vec4 v = mix(fine, slow, soft);
	if (lane == 1) return v.x * 0.6;
	if (lane == 2) return v.x;
	if (lane == 3) return v.z * 0.7;
	if (lane == 4) return v.y;
	if (lane == 5) return v.w * 0.6;
	if (lane == 6) return v.w;
	if (lane == 7) return more.x;
	if (lane == 8) return more.y;
	return 0.0;
}

float there(int lane, float t) {
	if (lane == 0) return 0.0;
	vec4 a = on_tape(2.0, t), b = on_tape(3.0, t);
	if (lane < 5) return a[lane - 1];
	return lane < 8 ? b[lane - 5] : b.w;
}

vec3 colour_of(float lane) {
	float x = lane / 8.0;
	if (lane < 0.5) return mix(head, vec3(1.0), 0.3);
	vec3 c = x < 0.5 ? mix(ca, cb, x * 2.0) : mix(cb, cc, x * 2.0 - 1.0);
	// Halfway between two colours lies grey, unless one insists.
	c = max(mix(vec3(dot(c, vec3(0.333))), c, 1.7), vec3(0.03));
	return c / max(max(c.r, max(c.g, c.b)), 0.01);
}

float stepped_back(int lane) {  // while another lane plays solo
	float most = 0.0;
	for (int i = 0; i < 9; i++) if (i != lane) most = max(most, solo[i]);
	return most;
}

float segment(vec2 p, vec2 a, vec2 b, float w) { vec2 q = p - a, d = b - a; return length(q - d * clamp(dot(q, d) / dot(d, d), 0.0, 1.0)) - w; }

// A digit of seven strokes, about 1 high and 0.55 wide.
float digit(vec2 p, int n) {
	int on = int[10](119, 36, 93, 109, 46, 107, 123, 37, 127, 111)[clamp(n, 0, 9)];
	float d = 9.0, w = 0.055;
	p.x -= p.y * 0.12;
	if ((on & 1) != 0) d = min(d, segment(p, vec2(-0.20, 0.46), vec2(0.20, 0.46), w));
	if ((on & 2) != 0) d = min(d, segment(p, vec2(-0.25, 0.40), vec2(-0.25, 0.06), w));
	if ((on & 4) != 0) d = min(d, segment(p, vec2(0.25, 0.40), vec2(0.25, 0.06), w));
	if ((on & 8) != 0) d = min(d, segment(p, vec2(-0.20, 0.0), vec2(0.20, 0.0), w));
	if ((on & 16) != 0) d = min(d, segment(p, vec2(-0.25, -0.06), vec2(-0.25, -0.40), w));
	if ((on & 32) != 0) d = min(d, segment(p, vec2(0.25, -0.06), vec2(0.25, -0.40), w));
	if ((on & 64) != 0) d = min(d, segment(p, vec2(-0.20, -0.46), vec2(0.20, -0.46), w));
	return d;
}

// A whole number with that many places, its middle at 0.
float number(vec2 p, float n, int places) {
	float d = 9.0;
	for (int i = 0; i < places; i++) {
		float x = p.x - (float(places - 1) * 0.5 - float(i)) * 0.78;
		if (abs(x) < 0.45) d = digit(vec2(x, p.y), int(mod(floor(n / pow(10.0, float(i)) + 0.0001), 10.0)));
	}
	return d;
}

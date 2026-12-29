shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "threads.gdshaderinc"
#include "frame.gdshaderinc"
// All that is tied to the pins of the frame, every thread dead straight again.
// Under the glass three pictures, one below the other: pin n goes to pin n * times, which draws a
// heart, a kidney and so on. Beyond the hoop a wreath of threads leans outwards to the figures.
// They are twisted against each other, and so their crossings draw a bowl with a narrow waist.
// Its edge has as many petals as the figure around it has corners. A few long threads lead up:
// on those the frame hangs.
const int FLOOR = 440, WREATH = 288, ROPES = 24;  // what follows are the heads of the pins
uniform float times = 2.0;
uniform float ring = 1.0;
uniform float soft = 0.0;  // 1: broad and faint beyond the hoop, as the figures are then
uniform float taut = 0.0;  // before a drop the wreath is wrung
uniform float ground = -1.65;  // the floor, seen from the middle of the visual
uniform vec2 figures = vec2(0.0, 1.0);
uniform float weave = 0.0;
uniform vec4 pluck0 = vec4(0.0);
uniform vec4 pluck1 = vec4(0.0);
uniform vec2 nearer = vec2(1.0);
varying vec2 q;
varying flat vec4 own;  // hue at its beginning and at its end, strength, length
varying flat vec2 pinned_at;
varying flat float kind;  // 0 under the glass, 1 wreath, 2 rope, 3 pin
varying float far;
varying float here_y;
varying vec2 flat_at;

vec3 around(float lon, float r, float y) { return vec3(sin(lon) * r, y, cos(lon) * r); }
float petals(float f) { return f < 0.5 ? 6.0 : (f < 1.5 ? 5.0 : (f < 2.5 ? 12.0 : (f < 3.5 ? 4.0 : (f < 4.5 ? 7.0 : 4.0)))); }
vec3 edge(float lon) {
	float m = smoothstep(0.2, 0.8, weave), turn = clock * 0.03;
	float wave = mix(cos(petals(figures.x) * (lon + turn)), cos(petals(figures.y) * (lon + turn)), m);
	float loud = spec_calm(abs(fract(lon / TAU * 2.0) * 2.0 - 1.0) * 0.75);
	return around(lon, 4.55 + 0.42 * wave - 0.7 * max(taut, 0.0), 0.36 + 0.26 * wave + 0.75 * loud + 0.5 * max(taut, 0.0));
}
vec3 plucked(vec3 p, vec4 hand, float close) {
	float l = length(p);
	vec3 d = p / l - hand.xyz;
	return mix(p, hand.xyz * l * close, 0.45 * hand.w * exp(-dot(d, d) * 3.0));
}

void vertex() {
	int n = int(VERTEX.z + 0.5);
	float t = VERTEX.x, wide = 0.0034;
	vec3 a, b;
	own = vec4(hue + 0.12, hue + 0.37, 1.0, 1.0);
	kind = 0.0;
	if (n < FLOOR) {
		int k = n < 200 ? 0 : (n < 340 ? 1 : 2);
		float many = k == 0 ? 200.0 : (k == 1 ? 140.0 : 100.0), o = TAU * float(n - (k == 0 ? 0 : (k == 1 ? 200 : 340))) / many;
		float r = k == 0 ? R : (k == 1 ? 2.00 : 1.60), y = k == 0 ? 0.006 : (k == 1 ? -0.27 : -0.56), spin = clock * (k == 1 ? -0.035 : 0.05);
		a = around(o + spin, r, y);
		b = around(o * (times + float(k)) + spin, r, y);
		float h = hue + 0.12 + 0.17 * float(k);
		own = vec4(h, h, k == 0 ? 0.74 : (k == 1 ? 0.55 : 0.60), 0.0);
	} else if (n < FLOOR + WREATH) {
		int i = n - FLOOR;
		kind = 1.0;
		float way = (i & 1) == 0 ? 1.0 : -1.0, lon = TAU * float(i / 2) / float(WREATH / 2);
		// As far as it can be wrung without a thread coming over the hoop.
		float twist = clamp(0.62 + 0.55 * taut, 0.1, 0.96);
		a = around(lon, R + 0.02, 0.085);
		b = edge(lon + way * twist);
		b.y += ground;
		b = plucked(plucked(b, pluck0, nearer.x), pluck1, nearer.y);
		b.y -= ground;
		own = vec4(hue + 0.12, hue + 0.30 + 0.06 * way, 0.46, length(b - a));
		wide = 0.0042;
		if (a_quality < 1.7 && (i & 2) == 2) own.z = 0.0;
	} else if (n < FLOOR + WREATH + ROPES) {
		int i = n - FLOOR - WREATH;
		kind = 2.0;
		float way = (i & 1) == 0 ? 1.0 : -1.0, lon = TAU * (float(i / 2) + 0.5) / float(ROPES / 2);
		a = around(lon + way * 0.131, R + 0.02, 0.085);
		b = around(lon, 5.4, 5.2);
		own = vec4(hue + 0.12, hue + 0.30, 0.50, length(b - a));
		wide = 0.0040;
	} else {
		kind = 3.0;
		a = around(TAU * float(n - FLOOR - WREATH - ROPES) / 72.0, R + 0.02, 0.095);
		b = a;
	}
	pinned_at = a.xz;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz, p = mix(a, b, t), ab = b - a;
	far = length(p - eye);
	if (kind > 2.5) {
		vec3 v = normalize(a - eye), right = normalize(cross(v, vec3(0.0, 1.0, 0.0))), up = cross(right, v);
		p = a + (right * (t * 2.0 - 1.0) + up * VERTEX.y) * 0.042;
	} else {
		vec3 across = kind < 0.5 ? vec3(-ab.z, 0.0, ab.x) : cross(ab, p - eye);
		across /= max(length(across), 1e-4);
		if (kind < 0.5) {
			// A step makes the threads around it tremble.
			float shake = 0.0;
			for (int i = 0; i < 6; i++)
				if (steps[i].w > 0.0) shake += steps[i].w * exp(-steps[i].z * 3.0) * cos(steps[i].z * 34.0) * bump((length(p.xz - steps[i].xy) - 0.6 * steps[i].z) / 0.55);
			p += across * shake * 0.022 * sin(3.14159 * t);
		} else {
			p += across * taut * 0.05 * sin(6.28318 * t) * (kind < 1.5 ? 1.0 : 0.0);
		}
		p += across * VERTEX.y * wide * mix(far, kind < 0.5 ? 1.7 : 3.5, 0.4) * (kind < 0.5 ? 1.0 : 1.0 + 1.6 * soft);
	}
	VERTEX = own.z > 0.0 && (kind > 2.5 || length(ab) > 0.02) ? p : vec3(0.0, -1e5, 0.0);
	here_y = p.y;
	flat_at = p.xz;
	q = vec2(t, VERTEX_ID % 2 == 0 ? -1.0 : 1.0);
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 c;
	if (kind > 2.5) {
		float d = length(vec2(q.x * 2.0 - 1.0, q.y));
		if (d > 1.0) discard;
		c = (neon(hue + 0.10) * (1.0 - d) * (1.0 - d) * 0.9 + vec3(0.9) * exp(-d * d * 9.0)) * (0.55 + 0.35 * a_calm + 1.2 * arriving(pinned_at, 0.20));
	} else {
		float y = abs(q.y), px = clamp(fwidth(q.y), 0.01, 1.0);
		float core = smoothstep(0.30 + px, max(0.30 - px, 0.0), y) * min(1.0, 0.45 / px), halo = (1.0 - y) * (1.0 - y);
		float lit = own.z * (0.75 + 0.50 * a_calm);
		if (kind < 0.5) lit += 0.15 * bump((abs(q.x - 0.5) * 2.0 - ring) * 4.0) * (1.0 - ring) + 0.9 * arriving(flat_at, 0.20, -here_y * 0.8);
		else lit = lit * (kind < 1.5 ? 1.0 : 1.0 - 0.8 * q.x) + (kind < 1.5 ? 1.5 : 1.0) * arriving(pinned_at, 0.26, own.w * q.x);
		vec3 tone = mix(neon(mix(own.x, own.y, q.x) + (kind < 0.5 ? 0.25 * length(flat_at) / R : 0.0)), vec3(0.8), kind < 0.5 ? 0.20 : 0.12);
		float bell = (1.0 - y * y) * (1.0 - y * y);
		c = tone * mix(core * 0.8 + halo * 0.25, bell * 0.34, kind < 0.5 ? 0.0 : soft) * lit * smoothstep(0.35, 0.9, far) / (1.0 + max(far - 2.5, 0.0) * 0.10);
	}
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

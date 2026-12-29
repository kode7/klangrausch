shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
#include "threads.gdshaderinc"
// String art around the listener. Every thread is dead straight; circles, parabolas and
// hearts exist only where neighbours cross. Going from one figure to the next, each thread
// slides its two ends to new pins and stays straight on the way. Ends may only creep along
// the pins: a dense web that slides fast flickers (tools/flash.sh "1" with KR_THREADS=seconds).
uniform float N = 1536.0;  // threads of a figure; beyond them two bundles for the hands
uniform vec2 figures = vec2(0.0, 1.0);
uniform float weave = 0.0;  // how much of the next figure is done
uniform float angle = 2.0;  // favoured angles, one after the other
uniform float times = 2.0;  // pin n is tied to pin n * times
uniform float gaps = 0.0;
uniform float ring = 1.0;  // from one beat to the next
uniform float soft = 0.0;  // 1: broad and faint instead of thin and bright
uniform float taut = 0.0;  // neighbouring threads are drawn together into strands
uniform vec4 pluck0 = vec4(0.0);  // where a hand draws them, and how far; it swings to the other side when it lets go
uniform vec4 pluck1 = vec4(0.0);
uniform float ground = -1.65;  // the floor one stands on, seen from the middle
uniform vec2 nearer = vec2(1.0);  // and how much closer to the listener, for a fist that holds them
varying vec2 q;  // along the thread, across it
varying flat vec4 own;  // place in the figure, shift of its interruptions, strength, distance

vec3 pin(float lon, float lat) { return vec3(cos(lat) * sin(lon), sin(lat), -cos(lat) * cos(lon)); }
vec3 swap(vec3 v, int k) { return k == 0 ? v : (k == 1 ? v.zxy : v.yzx); }
vec3 pentagon(vec3 x, vec3 y, float s) {
	float a = (floor(s) + 0.5) * TAU / 5.0, b = a + TAU / 5.0;
	return mix(x * cos(a) + y * sin(a), x * cos(b) + y * sin(b), fract(s));
}
void figure(int f, float i, out vec3 a, out vec3 b, out float u, out float dash) {
	if (f == 0) {
		// Three great rings around the listener, tilted against each other like an armillary
		// sphere. Each is strung in both directions; the chords leave a smaller circle free.
		float s = mod(i, 6.0), way = mod(s, 2.0) * 2.0 - 1.0, g = floor(s * 0.5);
		u = floor(i / 6.0) / (N / 6.0);
		dash = u * 12.0;
		float lon = TAU * u + clock * 0.10 * way, r = 5.0 + 0.7 * g, far = lon + way * angle;
		float h = 0.55 + 0.35 * g, w = 1.3 * spec_calm(abs(fract(u * 3.0) * 2.0 - 1.0) * 0.8);
		a = vec3(sin(lon) * r, h + w, -cos(lon) * r);
		b = vec3(sin(far) * r, -h - w, -cos(far) * r);
		float tilt = g < 0.5 ? 0.0 : (g < 1.5 ? 1.05 : -1.05), about = clock * 0.05 + g * 1.3;
		a.yz = rot(tilt) * a.yz; b.yz = rot(tilt) * b.yz;
		a.xz = rot(about) * a.xz; b.xz = rot(about) * b.xz;
	} else if (f == 1) {
		// A dodecahedron: in each of its twelve windows the sides of a pentagon are tied.
		float each = N / 12.0;
		int k = int(i / each);
		u = fract(i / each);
		float s1 = (k & 1) == 0 ? 1.0 : -1.0, s2 = (k & 2) == 0 ? 1.0 : -1.0;
		vec3 n = normalize(swap(vec3(0.0, s1, s2 * 1.618034), k / 4));
		vec3 x = swap(vec3(0.0, -s1, 0.0), k / 4);
		x = normalize(x - n * dot(x, n));
		vec3 y = cross(n, x);
		dash = u * 5.0;
		a = (n + 0.764 * pentagon(x, y, u * 5.0)) * 4.6;
		b = (n + 0.764 * pentagon(x, y, u * 5.0 + 1.25 + (angle - 1.257) * 0.75)) * 5.7;
	} else if (f == 2) {
		// A wreath at eye level. The loud parts of the spectrum make it swell.
		u = i / N;
		dash = u * 48.0;
		float lon = TAU * u, turn = TAU * u * 48.0 + clock * 0.06;
		float fat = 1.5 + 1.1 * spec_calm(abs(fract(u * 2.0) * 2.0 - 1.0) * 0.8);
		a = pin(lon, 0.0) * (4.9 + fat * cos(turn)) + vec3(0.0, fat * 1.35 * sin(turn), 0.0);
		lon += 0.88 + 0.10 * sin(clock * 0.05);
		turn += 2.2 + 0.25 * sin(clock * 0.07);
		b = pin(lon, 0.0) * (4.9 + fat * cos(turn)) + vec3(0.0, fat * 1.35 * sin(turn), 0.0);
	} else if (f == 3) {
		// Six round frames with the times table: twice gives a heart, three times a kidney.
		float each = N / 6.0;
		int k = int(i / each);
		u = fract(i / each);
		float s = (k & 1) == 0 ? 1.0 : -1.0;
		vec3 n = swap(vec3(0.0, 0.0, s), k / 2), x = swap(vec3(s, 0.0, 0.0), k / 2), y = swap(vec3(0.0, 1.0, 0.0), k / 2);
		dash = u * 3.0;
		float p = TAU * u, o = p * times, spin = clock * 0.10;
		a = (n + (x * cos(p + spin) + y * sin(p + spin)) * 0.92) * 4.7;
		b = (n + (x * cos(o + spin) + y * sin(o + spin)) * 0.92) * 5.6;
	} else if (f == 4) {
		// One long curve over the whole sky, tied to itself further on.
		u = i / N;
		dash = u * 28.0;
		float s = TAU * u, o = s + 0.42 + 0.04 * sin(clock * 0.06);
		a = pin(3.0 * s, 1.12 * sin(7.0 * s + clock * 0.05)) * 5.6;
		b = pin(3.0 * o, 1.12 * sin(7.0 * o + clock * 0.05)) * 6.6;
	} else {
		// A cube: every corner of every side strung from edge to edge.
		float each = N / 24.0;
		int k = int(i / each);
		u = fract(i / each);
		vec3 c = vec3((k & 1) == 0 ? 1.0 : -1.0, (k & 2) == 0 ? 1.0 : -1.0, (k & 4) == 0 ? 1.0 : -1.0);
		dash = u * 2.0;
		float bend = exp2(0.9 * sin(angle * 2.0));
		vec3 e = swap(vec3(1.0, 0.0, 0.0), k / 8), g = swap(vec3(0.0, 1.0, 0.0), k / 8);
		a = c * (1.0 - 2.0 * e * pow(u, bend)) * 4.3;
		b = c * (1.0 - 2.0 * g * pow(1.0 - u, bend)) * 4.3;
		a.xz = rot(clock * 0.05) * a.xz;
		b.xz = rot(clock * 0.05) * b.xz;
	}
}
// Every eighth thread is the middle of a strand, towards which its neighbours are drawn.
void strands(int f, float i, inout vec3 a, inout vec3 b) {
	float step = f == 0 ? 6.0 : 1.0, u, k;
	vec3 c, d;
	figure(f, i + step * (4.0 - mod(floor(i / step), 8.0)), c, d, u, k);
	a = mix(a, c, taut);
	b = mix(b, d, taut);
}
vec3 glide(vec3 p, vec3 o, float m) {
	float l = mix(length(p), length(o), m);
	vec3 d = mix(p, o, m);
	return d * l / max(length(d), 0.3 * l);
}
vec3 plucked(vec3 p, vec4 lamp, float close) {
	float l = length(p);
	vec3 d = p / l - lamp.xyz * grab;
	return mix(p, lamp.xyz * grab * l * close, 0.45 * lamp.w * exp(-dot(d, d) * 3.0));
}
void vertex() {
	float i = VERTEX.z, t = VERTEX.x, strength = 1.0, u, v, k, l;
	vec3 a, b, c, d;
	vec4 lamp0 = vec4(a_lamp0.xyz * grab, a_lamp0.w), lamp1 = vec4(a_lamp1.xyz * grab, a_lamp1.w);
	bool mine = i >= N;  // from a hand: a new knot, tied to pins of the figure
	vec4 lamp = i < N + N / 16.0 ? lamp0 : lamp1;
	if (mine) i = floor(mod((i - N) * 16.0, N)) + mod(i, 7.0);
	figure(int(figures.x), i, a, b, u, k);
	figure(int(figures.y), i, c, d, v, l);
	if (abs(taut) > 0.003 && !mine) {
		strands(int(figures.x), i, a, b);
		strands(int(figures.y), i, c, d);
		strength *= 1.0 - 0.35 * taut;  // they shine on top of each other now
	}
	// One after the other, and dim while they move: whole bundles sweeping past would flicker.
	// Scattered all over the figure, or half of the view would be empty for a while.
	float m = smoothstep(0.0, 1.0, clamp(weave * 3.6 - 2.6 * fract(i * 0.61803399), 0.0, 1.0));
	strength *= 1.0 - 0.94 * smoothstep(0.0, 0.10, m) * smoothstep(1.0, 0.90, m);
	a = glide(a, c, m);
	b = glide(b, d, m);
	strength *= mix(figures.x < 0.5 ? 0.6 : 1.0, figures.y < 0.5 ? 0.6 : 1.0, m);  // the rings lie on top of each other
	if (mine) {
		strength = 1.6 * lamp.w * smoothstep(-0.1, 0.45, dot(normalize(a), lamp.xyz));
		b = mix(lamp.xyz * 3.0, a, smoothstep(0.0, 0.7, lamp.w));
		a = lamp.xyz * 3.0;
		if (lamp.w < 0.01) strength = 0.0;
	} else {
		a = plucked(plucked(a, pluck0, nearer.x), pluck1, nearer.y);
		b = plucked(plucked(b, pluck0, nearer.x), pluck1, nearer.y);
		if (a_quality < 1.7 && mod(i, 2.0) > 0.5) strength = 0.0;  // low effect strength: half of them
	}
	float size = exp2(-0.6 * pull);
	a *= size;
	b *= size;
	vec3 eye = transpose(mat3(MODEL_MATRIX)) * (INV_VIEW_MATRIX[3].xyz - MODEL_MATRIX[3].xyz);
	vec3 ab = b - a;
	float near = length(a + ab * clamp(dot(eye - a, ab) / max(dot(ab, ab), 1e-4), 0.0, 1.0) - eye);
	strength *= smoothstep(0.7, 1.9, near);  // never a thread across the face
	vec3 p = a + ab * t;
	float far = length(p - eye);
	vec3 across = cross(ab, p - eye);
	across /= max(length(across), 1e-4);
	float wide = 0.0052 * mix(far, 4.5, 0.45) * (1.0 + 2.2 * soft);
	VERTEX = strength > 0.004 ? p + across * VERTEX.y * wide : vec3(0.0, -1e5, 0.0);
	q = vec2(t, VERTEX_ID % 2 == 0 ? -1.0 : 1.0);
	own = vec4(mix(u, v, m), m < 0.5 ? k : l, strength, far);
}
void fragment() {
	if (gone(WHERE)) discard;
	float y = abs(q.y), px = clamp(fwidth(q.y), 0.01, 1.0);
	float core = smoothstep(0.27 + px, max(0.27 - px, 0.0), y) * min(1.0, 0.45 / px), halo = (1.0 - y) * (1.0 - y);
	// Interruptions, shifted a little from thread to thread: they draw curves of their own.
	float dash = abs(fract(q.x * 3.0 + own.y - clock * 0.16) - 0.5) * 2.0;
	float whole = mix(1.0, smoothstep(gaps - 0.06, gaps + 0.06, dash), smoothstep(0.0, 0.10, gaps));
	float loud = spec_calm(0.05 + 0.7 * abs(fract(own.x * 2.0) * 2.0 - 1.0));
	float bead = bump((abs(q.x - 0.5) * 2.0 - ring) * 5.0) * (1.0 - ring);  // each beat runs from the middle to the pins
	vec3 d = normalize(WHERE);
	// They end before the frame and the space above it, instead of cutting through them.
	float free = max(smoothstep(2.3, 3.0, length(WHERE.xz)), smoothstep(0.3, 1.1, WHERE.y - ground));
	float power = free * own.z * whole * (0.50 + 0.55 * loud + 0.20 * bead) / (1.0 + own.w * own.w * 0.011);
	vec3 c = neon(hue + 0.30 * q.x + 0.10 * sin(own.x * TAU));
	float bell = (1.0 - y * y) * (1.0 - y * y);
	vec3 glow = mix(c * (core * 0.95 + halo * 0.30) + 0.14 * core, (c * 0.95 + 0.15) * bell * 0.38, soft) * power;
	// By day a thread hides the sky behind it, or its colour would mix with that to white.
	float cover = mix(core, bell * 0.32, soft) * min(own.z * whole * free, 1.0) * day(d), s = share_of(WHERE, 0.6 * core);
	ALBEDO = display(glow) * s * s;
	ALPHA = clamp(cover * s, 0.0, 1.0);
}

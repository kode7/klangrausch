shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
// Three things in one picture, each found along the ray of either eye:
// - A swarm of crystals. There is only one: space is turned and folded over five times before one
//   looks where it is, so it is there a thousand times, and every turn of a fold moves them all.
// - Fronts, spheres that grow out of the swarm and pass over the listener. Even rows of points
//   fill all space, and a front shows where it cuts through them: dots that swell, open to rings
//   and part, three times over, each a little later and in its own colour.
// - A ring of tall crystals around the place where one stands, each with a tone of its own.
// - The floor of black glass, which cuts through the same rows and mirrors the rest.
uniform vec4 heart = vec4(0.0, 0.3, -4.2, 1.0);  // middle of the swarm, and how strongly it glows
uniform mat3 folds[5];
uniform vec3 shifts[5];
uniform float bound = 2.4;  // nothing of the swarm is farther out
uniform vec3 gem = vec3(0.10, 0.17, 0.10);  // half the size of a crystal
uniform vec4 fronts[5];  // radius, light, push, slice through the rows
uniform vec4 palms[2];  // raised hands, and how far
uniform vec4 steps[6];
uniform vec3 one;
uniform vec3 two;
uniform vec3 three;
uniform vec3 night;
uniform float ground = -1.65;
uniform float turn = 0.0;  // by the hands, around the listener
uniform float run = 0.0;  // how far the waves on the floor have come
uniform float amp = 0.6;
uniform float wave = 2.6;  // radians per metre
uniform float late = 0.25;  // how far the three copies are apart
uniform float hush = 0.0;
uniform float round_way = 0.0;  // how far the ring has turned
uniform float ring = 8.0;  // metres to it
uniform float rise = 0.0;
uniform float full = 0.5;
uniform float clock = 0.0;
varying vec3 at;
varying flat vec3 eye;
varying flat vec3 me;  // between the eyes: what both have to agree on

void vertex() {
	mat2 back = rot(turn);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
	eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
	at.xz = back * at.xz;
	eye.xz = back * eye.xz;
	me = INV_VIEW_MATRIX[3].xyz - a_centre;
	me.xz = back * me.xz;
}

float swarm(vec3 p) {
	vec3 q = p - heart.xyz;
	float l = length(q) + 0.0001;
	float push = 0.0;
	for (int i = 0; i < 3; i++) {
		float x = clamp(abs(l - fronts[i].x) * 1.25, 0.0, 1.0);
		push += fronts[i].z * (1.0 - x * x * (3.0 - 2.0 * x));
	}
	q *= 1.0 - push / l;
	for (int i = 0; i < 5; i++) {
		q = folds[i] * q;
		q.xz = abs(q.xz);
		q -= shifts[i];
	}
	// Nobody has one in the face, or under the feet.
	float room = smoothstep(0.8, 2.0, length(p.xz - me.xz) + 0.35 * max(p.y - me.y - 0.4, 0.0));
	vec3 g = gem * max(room, 0.05);
	q = abs(q) / g;
	return (q.x + q.y + q.z - 1.0) * 0.55 * min(g.x, g.y);
}

vec3 facing(vec3 p) {
	const vec2 e = vec2(1.0, -1.0) * 0.004;
	return normalize(e.xyy * swarm(p + e.xyy) + e.yyx * swarm(p + e.yyx) + e.yxy * swarm(p + e.yxy) + e.xxx * swarm(p + e.xxx) + vec3(0.0, 1e-6, 0.0));
}

// The rows of points, cut by a sphere: u is the direction from its middle, k where it cuts.
vec3 rows(vec3 u, float k, float thin) {
	vec3 g;
	for (int i = 0; i < 3; i++) {
		vec3 f = fract(u * (k + (float(i) - 1.0) * late)) - 0.5;
		g[i] = thin / (thin + dot(f, f));
	}
	g *= sqrt(g);
	return one * g.x + two * g.y + three * g.z;
}

// What there is without the swarm: the night, a dome of light far out, and the fronts before `far`.
vec3 around(vec3 from, vec3 rd, float far, bool all) {
	vec3 c = vec3(0.0);
	if (all) {
		float b = dot(from, rd), e = dot(from, from);
		vec3 u = normalize(from + rd * (-b + sqrt(max(b * b - e + 400.0, 0.0))) - vec3(0.0, ground, 0.0));
		float k = 4.6 + 0.7 * sin(clock * 0.09) + 0.75 * amp * sin(7.0 * acos(clamp(dot(u, normalize(heart.xyz)), -1.0, 1.0)) - run * 0.5);
		c += rows(u, k, 0.010) * (0.42 + 0.35 * full) * (1.0 - 0.7 * hush);
		c += night * (0.55 + 1.1 * bump(rd.y * 2.0) + 0.5 * bump((rd.y - 0.55 - 0.12 * sin(4.0 * u.x + clock * 0.13)) * 3.5)) * (1.0 - 0.5 * hush);
	}
	vec3 d = from - heart.xyz;
	float b = dot(d, rd), e = dot(d, d);
	for (int i = 0; i < 5; i++) {
		if (fronts[i].y < 0.003) continue;
		float r = fronts[i].x, h = b * b - e + r * r;
		if (h <= 0.0) continue;
		h = sqrt(h);
		float rim = min(r / max(h, 0.02), 3.5);  // seen along its skin a bubble is brighter
		vec3 mine = -d / max(sqrt(e), 0.01);  // towards where one stands: the arcs lie around that
		for (float s = -1.0; s < 2.0; s += 2.0) {
			float t = -b + s * h;
			if (t < 0.25 || t > far) continue;
			vec3 p = from + rd * t;
			vec3 u = (p - heart.xyz) / r;
			for (int n = 0; n < 2; n++) {  // hands dent the pattern
				if (palms[n].w < 0.01) continue;
				vec3 w = p - palms[n].xyz;
				u += w * palms[n].w * 0.10 * sin(length(w) * 5.0 - run * 1.5) * exp(-dot(w, w) * 0.5);
			}
			float lit = fronts[i].y * smoothstep(0.25, 2.2, t) * step(ground, p.y);
			float ripple = amp * 0.9 * sin(9.0 * dot(u, mine) - run * 1.2) * smoothstep(0.0, 0.35, 1.0 - abs(dot(u, mine)));
			c += (rows(u, fronts[i].w + ripple, 0.011) * 1.15 + mix(two, one, 0.3) * 0.018 * rim) * lit * (0.55 + 0.45 * rim);
		}
	}
	return c;
}

const float TALL = 11.0;  // so many stand in the ring

// The crystal of the ring that this ray may meet, exactly: four pairs of planes. t is where.
vec3 guard(vec3 from, vec3 rd, inout float t, out vec3 shine) {
	shine = vec3(0.0);
	float a = dot(rd.xz, rd.xz), b = dot(from.xz, rd.xz), c = dot(from.xz, from.xz) - ring * ring;
	float to = (-b + sqrt(max(b * b - a * c, 0.0))) / max(a, 0.0004);
	vec3 p = from + rd * to;
	float turned = (atan(p.x, p.z) + round_way) * TALL / TAU, who = floor(turned + 0.5), own = hash1(mod(who, TALL) + 3.0);
	float w = who * TAU / TALL - round_way;
	vec3 size = vec3(0.30 + 0.16 * own, 1.9 + 1.5 * fract(own * 7.0), 0.24 + 0.12 * fract(own * 17.0));
	size *= smoothstep(0.35, 0.80, length(vec2(sin(w), cos(w)) * ring - heart.xz) / ring);  // none stands behind the swarm
	size = max(size, vec3(0.001));
	vec3 at_me = vec3(sin(w) * ring, 0.9 + 1.3 * fract(own * 13.0) + rise * (0.4 + fract(own * 5.0)) + 0.14 * sin(clock * 0.5 + own * 30.0), cos(w) * ring);
	float tone = spec_calm(0.04 + 0.80 * mod(who, TALL) / TALL);
	float spin = clock * 0.16 * (own - 0.5) * 2.0 + own * 9.0;
	vec3 o = from - at_me, d = rd;
	o.xz = rot(spin) * o.xz;
	d.xz = rot(spin) * d.xz;
	o /= size;
	d /= size;
	float inside = -1e5, outside = 1e5;
	vec3 n = vec3(0.0, 1.0, 0.0);
	for (int i = 0; i < 4; i++) {
		vec3 m = vec3(i < 2 ? 1.0 : -1.0, 1.0, (i & 1) == 0 ? 1.0 : -1.0);
		float s = dot(d, m), k = dot(o, m);
		s = abs(s) < 0.0001 ? 0.0001 : s;
		float x = (-sign(s) - k) / s, y = (sign(s) - k) / s;
		if (x > inside) { inside = x; n = -m * sign(s); }
		outside = min(outside, y);
	}
	float l = length(at_me - heart.xyz), struck = 0.0;
	for (int k = 0; k < 5; k++) struck += fronts[k].y * bump((l - fronts[k].x) / 1.1);
	struck = min(struck, 1.0);
	vec3 tint = mix(two, one, fract(own * 3.0));
	// Its light on the air around it, from how close the ray comes to its middle line.
	vec3 e = at_me - from;
	float near = max(dot(e.xz, rd.xz) / max(a, 0.0004), 0.0);
	vec3 off = (from + rd * near - at_me) / vec3(1.0, size.y * 0.8, 1.0);
	shine = tint * (0.06 + 0.26 * tone + 0.40 * struck) * exp(-dot(off, off) * 1.8) * (1.0 - 0.6 * hush) * step(0.1, size.y);
	if (inside > outside - 0.012 || inside < 0.05 || inside > t) return vec3(0.0);
	t = inside;
	n = normalize(n / size);
	n.xz = n.xz * rot(spin);
	vec3 q = o + d * inside, r = reflect(rd, n);
	q = abs(q);
	float edge = smoothstep(0.05, 0.0, min(q.x, q.z)) + 0.35 * smoothstep(0.010, 0.0, q.y), slope = 1.0 - max(dot(n, -rd), 0.0);
	vec3 light = normalize(heart.xyz - at_me);
	// Black glass like the floor: it shows the swarm and the waves, and only its edges are its own.
	float gleam = max(dot(r, light), 0.0);
	vec3 seen = around(from + rd * inside, r, 1e4, false) * 1.3 + mix(two, three, gleam) * (0.55 * pow(gleam, 5.0) + 1.1 * pow(gleam, 60.0)) * heart.w;
	return (seen * (0.45 + 0.55 * slope) + mix(tint, vec3(1.0), 0.25) * edge * (0.20 + 0.60 * tone + 0.7 * struck) + night * 1.5) * (1.0 - 0.5 * hush);
}

vec3 glass(vec2 p, float far) {
	vec2 d = p - heart.xz;
	float l = length(d) + 0.001, r = length(p) + 0.001;
	vec2 u = d / l, q = vec2(0.0);
	float swell = amp * sin(wave * l - run) * smoothstep(0.0, 1.0, l), rings = 0.0;
	for (int i = 0; i < 6; i++) if (steps[i].w > 0.0) {
		vec2 v = p - steps[i].xy;
		float k = length(v) + 0.001, x = bump((k - 2.6 * steps[i].z) / (0.14 + 0.25 * steps[i].z)) * steps[i].w * exp(-steps[i].z * 1.2);
		q -= v / k * x * 0.5;
		rings += x;
	}
	// One's own place: the waves close around it, and a thin ring marks where it ends.
	q += p / r * 0.55 * amp * sin(4.2 * r - run * 1.1) * exp(-r * 0.55) * smoothstep(0.1, 0.8, r);
	float place = bump((r - 1.45) / 0.022) + 0.35 * bump((r - 1.45) / 0.16);
	// Within it the same thing once more, small, with its middle between the feet.
	float inner = smoothstep(1.42, 1.15, r);
	vec3 bloom = vec3(0.0);
	if (inner > 0.0) for (int i = 0; i < 3; i++) {
		vec2 f = fract(p / 0.30 + 0.5 + q * 0.5 + p / r * 0.9 * amp * sin(6.5 * r - run * 1.3 + (float(i) - 1.0) * late * 2.0) * smoothstep(0.0, 0.3, r)) - 0.5;
		bloom[i] = 0.012 / (0.012 + dot(f, f));
	}
	bloom = (one * bloom.x + two * bloom.y + three * bloom.z) * inner * (0.28 + 0.25 * full + 0.7 * rings) * (1.0 - 0.6 * hush);
	for (int n = 0; n < 2; n++) {
		vec2 v = p - palms[n].xz;
		float k = length(v) + 0.001;
		q += v / k * palms[n].w * 0.45 * sin(6.0 * k - run * 1.6) * exp(-k * 0.6);
	}
	vec3 g;
	for (int i = 0; i < 3; i++) {
		float w = amp * sin(wave * l - run + (float(i) - 1.0) * late * 1.6);
		vec2 f = fract(d / 0.85 + u * w + q) - 0.5;
		g[i] = 0.008 / (0.008 + dot(f, f));
	}
	g *= sqrt(g);
	float sweep = 0.0;
	for (int i = 0; i < 5; i++) {
		float to = sqrt(max(fronts[i].x * fronts[i].x - (ground - heart.y) * (ground - heart.y), 0.0));
		sweep += fronts[i].y * bump((l - to) / 0.35);
	}
	float fade = 1.0 / (1.0 + far * far * 0.012);
	return bloom + (one * g.x + two * g.y + three * g.z) * fade * (1.0 - inner) * (0.34 + 0.35 * full + 1.3 * sweep + 0.9 * rings) * (1.0 - 0.6 * hush)
		+ mix(two, three, 0.5) * fade * (0.10 * sweep + 0.12 * rings + place * (0.16 + 0.25 * full + 0.5 * rings));
}

// The swarm and what is behind and before it. `cost` is how many steps it may take.
vec3 look(vec3 from, vec3 rd, float far, float cost, bool all) {
	vec3 d = heart.xyz - from;
	float along = dot(d, rd), off2 = max(dot(d, d) - along * along, 0.0), end = far;
	vec3 halo = vec3(0.0), body = vec3(0.0);
	float solid = 0.0;
	if (off2 < bound * bound) {
		float half_way = sqrt(bound * bound - off2), t = max(along - half_way, 0.12), stop = min(along + half_way, far);
		for (float i = 0.0; i < cost && t < stop; i++) {
			vec3 p = from + rd * t;
			float s = swarm(p), l = length(p - heart.xyz) / bound;
			if (s < 0.0015 + 0.0009 * t) {
				vec3 n = facing(p), u = (heart.xyz - p) / (l * bound + 0.001);
				float edge = 1.0 - max(dot(n, -rd), 0.0), lit = max(dot(n, u), 0.0), lamp = 1.0 / (0.35 + 3.0 * l * l);
				edge *= edge;
				vec3 r = reflect(rd, n);
				body = mix(three, two, smoothstep(0.1, 0.6, l)) * (0.05 + 0.75 * lit * lamp * heart.w);
				body += mix(two, one, smoothstep(0.4, 1.0, l)) * (0.05 + 0.55 * edge) + vec3(0.9, 0.95, 1.0) * 0.5 * pow(max(dot(r, u), 0.0), 12.0) * lamp;
				body += one * 0.10 * max(r.y, 0.0);
				float hit = 0.0;
				for (int k = 0; k < 3; k++) hit += fronts[k].y * bump((l * bound - fronts[k].x) / 0.35);
				body += mix(one, vec3(1.0), 0.3) * 0.5 * min(hit, 1.2);
				solid = 1.0;
				end = t;
				break;
			}
			float move = max(s * 0.92, 0.004);
			vec3 tone = mix(three, mix(two, one, smoothstep(0.35, 0.95, l)), smoothstep(0.05, 0.45, l));
			halo += tone * move * exp(-s * 9.0) * (0.8 + 1.4 * exp(-l * 3.0)) * smoothstep(0.3, 1.5, t);
			t += move;
		}
	}
	float core = (0.020 / (0.020 + off2) + 0.16 / (1.0 + 2.6 * off2)) * step(0.0, along) * (along < end ? 1.0 : 0.25);
	vec3 c = body + halo * (0.55 + 0.35 * full) * heart.w + mix(three, vec3(1.0), 0.45 * bump(off2 * 14.0)) * core * 0.75 * heart.w;
	vec3 shine = vec3(0.0);
	if (solid < 0.5) {
		float t = all ? 1e4 : far;
		vec3 g = guard(from, rd, t, shine);
		if (t < (all ? 1e4 : far)) {
			c += g;
			solid = 1.0;
			end = t;
		}
	}
	return c + shine + around(from, rd, solid > 0.5 ? end : 1e4, all && solid < 0.5);
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 rd = normalize(at - eye), c;
	float cost = floor((a_quality > 1.5 ? 44.0 : 22.0) * fineness());
	if (rd.y > -0.004 || eye.y < ground + 0.05) {
		c = look(eye, rd, 1e4, cost, true);
	} else {
		float down = (ground - eye.y) / rd.y;
		c = look(eye, rd, down, cost, false);
		// Only what the swarm leaves free. It is thin, so its own light tells well enough.
		vec3 d = heart.xyz - eye, hit = eye + rd * down;
		float mirror = 0.22 + 0.78 * pow(clamp(1.0 + rd.y, 0.0, 1.0), 4.0);
		vec3 up = vec3(rd.x, -rd.y, rd.z);
		up = normalize(up + 0.012 / (1.0 + 0.15 * down) * vec3(noise2(hit.xz * 7.0) - 0.5, 0.0, noise2(hit.zx * 7.0 + 9.0) - 0.5));
		vec3 below = glass(hit.xz, down) + look(hit + vec3(0.0, 0.01, 0.0), up, 1e4, floor(cost * 0.55), true) * mirror;
		c += below;
	}
	c *= 1.0 + 1.1 * lit_by_hand(normalize(WHERE), 14.0);
	c *= 1.0 - 0.30 * hush;
	c = c / (1.0 + 0.30 * max(c.r, max(c.g, c.b)));
	c = attuned(c, 0.05);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

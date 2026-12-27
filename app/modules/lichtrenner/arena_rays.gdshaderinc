// Ray tracing through the light-cycle city, in its own coordinates: streets along x and z,
// the ground at y = 0, the sun towards -z. Rays walk from lot to lot, one block of glass in
// each, meet walls of light and cycles on the way, and bounce off glass, ground and lacquer.
#include "arena.gdshaderinc"
uniform bool rays = false;
uniform int bounces = 2;
uniform mat4 inward;  // from the world to the city
uniform vec3 goals[2];  // crossings where a hand has chosen the way: place, light
uniform vec4 turns[2];  // the way into each of them, and out
uniform sampler2D lots : filter_nearest, repeat_disable;  // height, width, chance, band
uniform vec4 walls[160];  // from (x, z) to (x, z)
uniform vec4 wall_info[160];  // metres behind the cycle at both ends
uniform vec4 bounds[7];  // around all walls of one rider
uniform vec4 spans[7];  // first wall, how many, how tall
uniform vec4 cycles[7];  // place and facing
uniform vec3 paints[7];
const float LOT = 18.0;
const float SIDE = 18.0;  // lots in each direction
const vec2 NOON = vec2(0.0, -1.0);

// How strongly a chosen way lights a spot: x the lane itself, up to the crossing and on from
// there, y the houses along the street it leads into.
vec2 chosen(vec2 w) {
	const float WIDE = 12.3;  // of the bend
	vec2 sum = vec2(0.0);
	for (int k = 0; k < 2; k++) {
		if (goals[k].z < 0.004) continue;
		vec2 p = w - goals[k].xy, both = turns[k].xy + turns[k].zw;
		float u = dot(p, turns[k].xy), v = dot(p, turns[k].zw);
		float off = u < -WIDE ? abs(v) : (v > WIDE ? abs(u) : abs(length(vec2(u + WIDE, v - WIDE)) - WIDE));
		float on = smoothstep(3.0, 9.0, dot(w - rider, both)) * step(-WIDE, v);  // only ahead
		sum.x += goals[k].z * on * (smoothstep(1.5, 1.1, off) * 0.5 + 0.8 * bump((off - 1.3) * 5.0) + 0.10 * exp(-off * 0.35)) * exp(-max(v, 0.0) * 0.02);
		sum.y += goals[k].z * smoothstep(17.0, 9.0, abs(u)) * smoothstep(2.0, 9.0, v) * exp(-max(v, 0.0) * 0.02);
	}
	return sum;
}

vec3 heaven(vec3 d) { return haze_at(d, NOON) + (d.y > -0.02 ? sunlight_at(d, NOON, 0.012) : vec3(0.0)); }

bool glass(vec3 o, vec3 d, inout float t, out vec3 n, out vec4 lot, out vec2 mid) {
	vec2 e = vec2(abs(d.x) < 1e-5 ? 1e-5 : d.x, abs(d.z) < 1e-5 ? 1e-5 : d.z);
	float up = abs(d.y) < 1e-5 ? 1e-5 : d.y;
	vec2 c = floor(o.xz / LOT), way = sign(e), next = ((c + max(way, 0.0)) * LOT - o.xz) / e, each = LOT / abs(e);
	float enter = 0.0;
	for (int i = 0; i < 16; i++) {
		if (enter > t || (up > 0.0 && o.y + up * enter > 44.0)) return false;
		vec2 cell = c + SIDE * 0.5 - 1.0;
		if (all(greaterThanEqual(cell, vec2(0.0))) && all(lessThan(cell, vec2(SIDE)))) {
			vec4 l = texelFetch(lots, ivec2(cell), 0);
			vec2 m = c * LOT + mix(vec2(11.5), vec2(6.5), mod(c, 2.0));
			l.x *= hop(l.xzwx) * stand(length(m - rider));
			vec3 a = (vec3(m.x, l.x * 0.5, m.y) - o), inv = 1.0 / vec3(e.x, up, e.y);
			vec3 r = abs(inv) * vec3(l.y, l.x, l.y) * 0.5, lo = a * inv - r, hi = a * inv + r;
			float t0 = max(max(lo.x, lo.y), lo.z), t1 = min(min(hi.x, hi.y), hi.z);
			if (t0 < t1 && t0 > 0.002 && t0 < t) {
				t = t0;
				n = t0 == lo.y ? vec3(0.0, -sign(up), 0.0) : (t0 == lo.x ? vec3(-way.x, 0.0, 0.0) : vec3(0.0, 0.0, -way.y));
				lot = l;
				mid = m;
				return true;
			}
		}
		if (next.x < next.y) { enter = next.x; next.x += each.x; c.x += way.x; }
		else { enter = next.y; next.y += each.y; c.y += way.y; }
	}
	return false;
}
// Two wheels with burning rims and a body: enough for a mirror image.
bool cycle(vec3 o, vec3 d, vec4 c, inout float t, out vec3 n, out float glow) {
	vec2 right = vec2(-c.w, c.z);
	vec2 a = o.xz - c.xy;
	vec3 q = vec3(dot(a, right), o.y, -dot(a, c.zw)), e = vec3(dot(d.xz, right), d.y, -dot(d.xz, c.zw));
	vec3 g = q - vec3(0.0, 0.6, 0.0);
	float b = dot(g, e), h = b * b - dot(g, g) + 2.4;
	if (h < 0.0 || -b + sqrt(h) < 0.0 || -b - sqrt(h) > t) return false;
	bool hit = false;
	vec3 m = vec3(0.0, 1.0, 0.0);
	glow = 0.0;
	for (float s = -0.9; s < 1.0; s += 1.8) {
		vec3 w = q - vec3(0.0, 0.38, s);
		float tc = (-sign(e.x) * 0.13 - w.x) / (abs(e.x) < 1e-5 ? 1e-5 : e.x), r = length(w.yz + e.yz * tc);
		if (tc > 0.01 && tc < t && r < 0.38 && r > 0.2) {
			t = tc; hit = true;
			m = vec3(-sign(e.x), 0.0, 0.0);
			glow = max(smoothstep(0.025, 0.010, abs(r - 0.318)), step(r, 0.235));
		}
		float k = dot(e.yz, e.yz), f = dot(w.yz, e.yz) / k, u = f * f - (dot(w.yz, w.yz) - 0.1444) / k;
		if (u > 0.0) {
			tc = -f - sqrt(u);
			if (tc > 0.01 && tc < t && abs(w.x + e.x * tc) < 0.13) {
				t = tc; hit = true; glow = 0.0;
				m = vec3(0.0, (w.yz + e.yz * tc) / 0.38);
			}
		}
	}
	const vec3 SIZE = vec3(0.21, 0.27, 1.12);
	vec3 w = (q - vec3(0.0, 0.80, 0.05)) / SIZE, v = e / SIZE;
	float k = dot(v, v), f = dot(w, v) / k, u = f * f - (dot(w, w) - 1.0) / k;
	if (u > 0.0) {
		float tc = -f - sqrt(u);
		if (tc > 0.01 && tc < t) {
			t = tc; hit = true;
			m = normalize((w + v * tc) / SIZE);
			glow = smoothstep(0.05, 0.02, abs((q + e * tc).y - 0.78)) * 0.8;
		}
	}
	if (hit) n = vec3(right.x * m.x - c.z * m.z, m.y, right.y * m.x - c.w * m.z);
	return hit;
}
// All walls of light in front of `t`; they are transparent and only add.
vec3 curtains(vec3 o, vec3 d, float t) {
	vec3 sum = vec3(0.0);
	vec2 inv = 1.0 / vec2(abs(d.x) < 1e-5 ? 1e-5 : d.x, abs(d.z) < 1e-5 ? 1e-5 : d.z);
	for (int k = 0; k < 7; k++) {
		vec2 a = (bounds[k].xy - o.xz) * inv, b = (bounds[k].zw - o.xz) * inv;
		vec2 lo = min(a, b), hi = max(a, b);
		float t0 = max(max(lo.x, lo.y), 0.0), t1 = min(min(hi.x, hi.y), t);
		if (t0 > t1 || min(o.y + d.y * t0, o.y + d.y * t1) > 1.0) continue;
		int first = int(spans[k].x), last = first + int(spans[k].y);
		for (int i = first; i < last; i++) {
			vec2 p = walls[i].xy - o.xz, s = walls[i].zw - walls[i].xy;
			float det = d.x * s.y - d.z * s.x;
			if (abs(det) < 1e-5) continue;
			float at = (p.x * s.y - p.y * s.x) / det, u = (p.x * d.z - p.y * d.x) / det;
			float y = (o.y + d.y * at) / spans[k].z;
			if (at < 0.02 || at > t || u < 0.0 || u > 1.0 || y < 0.0 || y > 1.0) continue;
			float behind = mix(wall_info[i].x, wall_info[i].y, u);
			float rim = smoothstep(0.93, 0.97, y) + 0.35 * exp(-(1.0 - y) * 9.0);
			sum += (paints[k] + 0.35 * rim) * (0.10 + 0.12 * y + 0.9 * rim) * smoothstep(90.0, 50.0, behind) * smoothstep(0.0, 0.6, behind)
				* exp(-at * at / 9000.0) * 0.75;
		}
	}
	return sum;
}
// `own_shell`: the first ray leaves a cycle and must not hit its stand-in.
vec3 trace(vec3 o, vec3 d, bool own_shell) {
	vec3 sum = vec3(0.0);
	float left = 1.0, gone_by = 0.0;
	for (int b = 0; b < bounces; b++) {
		float t = d.y < -1e-4 ? -o.y / d.y : 260.0, back = 0.0, glow = 0.0, side = 1.0;
		bool ground = t < 230.0;
		vec3 n = vec3(0.0, 1.0, 0.0), own = vec3(0.0), m;
		vec4 lot;
		vec2 mid;
		bool hit = ground, tower = glass(o, d, t, m, lot, mid);
		if (tower) { n = m; hit = true; ground = false; }
		for (int k = own_shell && b == 0 ? 7 : 0; k < 7; k++) {
			if (!cycle(o, d, cycles[k], t, m, glow)) continue;
			n = m;
			own = paints[k] * (1.25 * glow + 0.03) + 0.12 * glow;
			back = 0.35;
			hit = true; ground = false; tower = false;
		}
		vec3 p = o + d * t;
		float cosine = clamp(-dot(d, n), 0.0, 1.0), px = (gone_by + t) * 0.0011 / max(cosine, 0.12) + 0.004;
		if (tower) {
			float top = step(0.5, n.y);
			vec2 q = p.xz - mid;
			vec2 face = top > 0.5 ? q : vec2(abs(n.x) > 0.5 ? q.y : q.x, p.y - lot.x * 0.5);
			own = facade(face, vec2(lot.y, top > 0.5 ? lot.y : lot.x) * 0.5, p.y, top, lot.xzwx, px, chosen(p.xz).y + front(length(p.xz - rider)) + merry(length(p.xz - rider))) + haze_at(vec3(d.x, 0.1, d.z), NOON) * 0.05;
			back = 0.10 + 0.80 * pow(max(1.0 - cosine, 0.0), 3.0);
		} else if (ground) {
			own = street_lines(p.xz, vec2(px), rider, ring) + MINE * chosen(p.xz).x * 0.7;
			back = 0.16 + 0.70 * pow(max(1.0 - cosine, 0.0), 4.0);
		}
		sum += left * curtains(o, d, t);
		if (!hit) { sum += left * heaven(d); return sum; }
		gone_by += t;
		float fog = 1.0 - exp(-gone_by * gone_by / 9000.0);
		sum += left * mix(own, haze_at(d, NOON), fog);
		left *= back * (1.0 - fog);
		if (left < 0.02) return sum;
		o = p + n * 0.004;
		d = reflect(d, n);
	}
	return sum + left * heaven(d);
}
// What a surface at `at` (seen from a_centre) mirrors. `n` and `eye` in world directions.
vec3 mirrored(vec3 at, vec3 eye, vec3 n, bool own_shell) {
	vec3 o = (inward * vec4(at + a_centre, 1.0)).xyz;
	vec3 d = mat3(inward) * reflect(eye, n);
	return trace(o + mat3(inward) * n * 0.01, normalize(d), own_shell);
}

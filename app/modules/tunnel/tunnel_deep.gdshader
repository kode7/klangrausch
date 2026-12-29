shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
// Raymarched flight through five halls, patterned like yarn paintings: the round one with peyote
// blossoms, as the Wixarika make them; a square temple of stepped frets and god's eyes; a cage of
// ribs that flies inside a far wider tunnel; a six-sided one with the labyrinth lines of the
// Shipibo; and a cathedral whose blossoms are as deep as rooms. Gates lie between them.
// Neon on dark ground: every other yarn is deep, and the lines between them glow. Bright
// stretches alternate with nearly black ones, where only the lines are left.
// The walls also carry the last seconds of music as relief, running away from the listener.
// Everything repeats after 1024 m, so `travel` can wrap without a visible jump.
uniform sampler2D history : filter_linear, repeat_disable;
uniform float travel = 0.0;
uniform float calm_speed = 3.0;  // speed without the kicks, for light
uniform float clock = 0.0;
uniform float steps = 54.0;
uniform float roll = 0.0;  // turned by a hand
uniform float coil = 0.0;  // and wound up by the swing of it, radians per metre
uniform vec2 steer = vec2(0.0);  // where the listener leans, at most 1
uniform float room = 1.0;  // how wide it is
uniform vec2 ripple = vec2(0.0);  // the wave of the last snare: how far it has come, how high it is
uniform float glow = 0.5;  // how loud it has been lately, 0..1: loud passages are the bright ones
uniform vec2 hues = vec2(0.0);  // how far the colours are turned behind the wave of the last drop, and ahead of it
uniform float wave = 99.0;  // metres it has come
uniform float burst = 0.0;  // and how much more the lines glow
uniform float dance = 0.0;  // the listener goes along with the music
uniform vec4 halls = vec4(0.0, 0.0, 0.0, 0.0);  // which one this is, which comes next, where it begins, 1 if one is coming
uniform vec4 pushes[2];  // where a hand is at the wall: angle, metres ahead, how far the wall gives way (or comes closer, below 0), how hot it is
uniform vec4 blooms[12];  // light that hands have put into the wall: angle, place along the way, strength, seconds ago
const float even_out = 0.88;  // with less, the patterns flash as they rush by
const float W = 0.006135923;  // TAU / 1024
const float R = 2.75;
const float LOW = 0.35;  // its middle lies below the eyes, so that there is room under the raft
const float WIDE[5] = { 1.0, 1.35, 2.9, 1.15, 2.5 };
const float RELIEF[5] = { 1.0, 1.9, 3.2, 1.1, 4.6 };
const float LOOSE[5] = { 1.0, 0.5, 0.5, 1.0, 0.5 };  // the wide ones have larger patterns
const float DEEP = 0.15;  // how much light the dark yarns give back
varying vec3 at;
varying flat vec3 eye;
varying flat vec4 course;  // where the path is here, and where it is heading

vec2 way(float s) {
	return vec2(sin(s * W * 9.0) * 1.9 + sin(s * W * 21.0) * 0.55, cos(s * W * 7.0) * 1.5 + sin(s * W * 17.0) * 0.6);
}
void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - centre;
	eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - centre;
	course = vec4(way(travel), (way(travel + 0.5) - way(travel - 0.5)));
}
// Curated colours: indigo, magenta, amber, teal. A plain rainbow turns muddy here.
vec3 hue(float t) {
	t = fract(t) * 4.0;
	vec3 a = vec3(0.20, 0.16, 1.0), b = vec3(1.0, 0.14, 0.58), c = vec3(1.0, 0.52, 0.14), d = vec3(0.06, 0.80, 0.86);
	float k = smoothstep(0.1, 0.9, fract(t));
	return t < 1.0 ? mix(a, b, k) : (t < 2.0 ? mix(b, c, k) : (t < 3.0 ? mix(c, d, k) : mix(d, a, k)));
}
float cellhash(vec2 c) { return hash2(vec2(c.x, mod(c.y, 4096.0)) * 0.731 + 3.1); }
float tri(float x) { return abs(fract(x) - 0.5) * 2.0; }
// Dyed wool and glass beads.
vec3 yarn(float k) {
	k = mod(floor(k + 0.01), 8.0);
	return k < 1.0 ? vec3(1.0, 0.07, 0.16) : (k < 2.0 ? vec3(1.0, 0.72, 0.05) : (k < 3.0 ? vec3(0.02, 0.62, 0.80)
		: (k < 4.0 ? vec3(1.0, 0.10, 0.62) : (k < 5.0 ? vec3(0.10, 0.80, 0.32) : (k < 6.0 ? vec3(1.0, 0.36, 0.03)
		: (k < 7.0 ? vec3(0.16, 0.12, 0.95) : vec3(0.58, 0.05, 1.0)))))));
}
// A hook with its stairs, eight by eight.
const int FRET[8] = { 0, 255, 129, 189, 165, 180, 132, 252 };
float knot(vec2 c) { ivec2 i = ivec2(mod(c, 8.0)); return float((FRET[i.y] >> (7 - i.x)) & 1); }
// 0 in the darkest stretches, 1 in the brightest.
float day(float s) { return smoothstep(0.18, 0.82, 0.5 + 0.16 * sin(s * W * 8.0) + 0.08 * sin(s * W * 19.0 + 1.0) + 0.3 * (a_bright - 0.5) + 0.8 * (glow - 0.5)); }

// How far this place belongs to the next hall.
float next_hall(float s) { return halls.w * smoothstep(-5.0, 5.0, mod(s - halls.z + 512.0, 1024.0) - 512.0); }
int hall_at(float k) { return int((k > 0.5 ? halls.y : halls.x) + 0.5); }
float wide_at(float k) { return mix(WIDE[int(halls.x + 0.5)], WIDE[int(halls.y + 0.5)], k); }
// The distance from the middle, measured so that the wall is where it is 1 everywhere.
float across(vec2 q, int hall) {
	if (hall == 1) { vec2 p = q * q; p *= p; p *= p; return pow(p.x + p.y, 0.125); }
	if (hall == 3) { q = abs(q); return max(q.y, q.x * 0.866 + q.y * 0.5); }
	return length(q);
}
float across(vec2 q, float k) {
	float l = 0.0;
	if (k < 1.0) l = across(q, int(halls.x + 0.5));
	if (k > 0.0) l = mix(l, across(q, int(halls.y + 0.5)), k);
	return l;
}
// The angle, 0 below and half a turn above; in the square hall it runs evenly along the sides.
float around(vec2 q, int hall) {
	if (hall != 1) return atan(q.x, -q.y);
	vec2 b = abs(q);
	float f = min(b.x, b.y) / max(max(b.x, b.y), 0.001) * 0.7853982;
	f = b.x < b.y ? f : 1.5707963 - f;
	f = q.y < 0.0 ? f : 3.1415927 - f;
	return q.x < 0.0 ? -f : f;
}
// Rings and bars, where the listener flies in a cage. `which`: number of the ring, or -1 on a bar.
float ribs(vec2 q, float s, float k, out float which) {
	float there = (int(halls.x + 0.5) == 2 ? 1.0 - k : 0.0) + (int(halls.y + 0.5) == 2 ? k : 0.0);
	which = 0.0;
	if (there < 0.02) return 1e3;
	float l = length(q), thick = 0.085 * there, n = floor(s / 4.0);
	float ring = length(vec2(l - 2.85, s - (n + 0.5) * 4.0)) - thick;
	float a = atan(q.x, -q.y), step_of = TAU / 6.0, off = (fract(a / step_of) - 0.5) * step_of;
	float bar = length(vec2(l * cos(off) - 2.85, l * sin(off))) - thick * 0.6;
	which = ring < bar ? n : -1.0;
	return min(ring, bar);
}
vec2 centre_at(float z) { return way(travel - z) - course.xy + course.zw * z + steer * 0.6 * (sqrt(z * z + 25.0) - 5.0) - vec2(0.0, LOW); }

// What is narrower than about two pixels would only flicker: there its average takes over.
// `grain`: metres of wall under one pixel, which sees it at a slant.
float told(float width, float grain) { return smoothstep(1.3, 3.2, width / grain); }
// The wall: height above its base, glow of the lines, number of the yarn, and how much
// of the surface is painted at all. `mixed` is 1 where its yarns can no longer be told apart.
vec4 wall(vec2 q, float s, float ahead, float pixel, float k, out float mixed) {
	float dist = abs(ahead);
	int hall = hall_at(k);
	float broad = wide_at(k), near_r = R * broad, way_s = s;
	float grain = (dist * dist + near_r * near_r) * pixel / near_r * LOOSE[hall] * min(1.0, 1.4 / broad + 0.3);
	s *= LOOSE[hall];
	mixed = 0.0;
	float round_it = around(q, hall), a = round_it + roll + coil * min(dist, 30.0);
	vec3 w = hall == 0 || hall == 4 ? vec3(1.0, 0.0, 0.0) : (hall == 1 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
	float soft = 0.05 + 0.012 * dist, seen = smoothstep(40.0, 14.0, dist);
	float h = 0.16 * sin(a * 3.0 + s * W * 60.0) * sin(s * W * 38.0) + 0.16;
	vec4 o = vec4(h, 0.0, 0.0, 1.0);
	float most = max(w.x, max(w.y, w.z));
	if (w.x > 0.01) {
		// Two lattices of blossoms, large ones and small ones between them.
		vec2 u = vec2(a / TAU * 8.0, s * 0.5);
		vec2 f = fract(u) - 0.5, g = fract(u + 0.5) - 0.5;
		bool big = length(f) < 0.42;
		vec2 id = floor(big ? u : u + 0.5);
		id = mod(id, vec2(8.0, 512.0 * LOOSE[hall]));
		float own = cellhash(id + (big ? 0.0 : 51.0));
		f = big ? f : g * 1.75;
		float r = length(f), th = atan(f.y, f.x) + clock * (own - 0.5) * 0.5;
		float d = r * (1.0 + (big ? 0.13 : 0.2) * cos(th * (big ? 8.0 : 5.0)) * smoothstep(0.03, 0.2, r));
		float b = d * 15.0 + clock * 0.55;  // the yarns run down into the cup
		float line = abs(fract(b) - 0.5) * 2.0;
		float clear = told(big ? 0.133 : 0.076, grain);
		// Open cups with a lip of petals. They breathe, each in its own time, and light lies in them.
		float opens = 0.5 + 0.5 * sin(clock * 0.9 + own * 6.3), lip = mix(0.20, 0.33, opens);
		float petal = 0.5 + 0.5 * cos(th * (big ? 8.0 : 5.0));
		o.x += w.x * (0.34 * smoothstep(0.50, lip, d) * mix(0.75, 1.0, petal) - 0.40 * smoothstep(lip, 0.0, d) + 0.055 / RELIEF[hall] * (1.0 - line) * seen * clear * smoothstep(lip * 0.7, lip, d));
		o.y += w.x * (smoothstep(1.0 - 2.2 * soft, 1.0, line) * seen * clear + 0.75 * bump((d - lip * 0.36) * 24.0) * clear + 0.35 * exp(-r * r * 70.0));
		if (w.x == most) {
			o.z = floor(b) + floor(own * 8.0);
			o.w = mix(0.6, mod(floor(b), 2.0) < 0.5 ? 1.0 : DEEP, clear);
			mixed = 1.0 - clear;
		}
	}
	if (w.y > 0.01) {
		vec2 u = vec2(a / TAU * 12.0, s * 0.75);
		float row = mod(floor(u.y), 3.0), ow = floor(mod(u.x, 12.0));
		vec2 f = fract(u) - 0.5;
		if (row < 0.5) {
			float d = abs(f.x) + abs(f.y);
			float own = floor(cellhash(vec2(ow, mod(floor(u.y), 768.0 * LOOSE[hall]))) * 8.0);
			bool eye_of = d < 0.5;
			d = eye_of ? d : 1.0 - d;
			float b = d * 12.0 - (eye_of ? clock * 0.25 : 0.0);
			float line = abs(fract(b) - 0.5) * 2.0;
			float clear = told(0.11, grain);
			o.x += w.y * ((eye_of ? 0.36 : 0.12) * (1.0 - d * 1.6) + 0.045 / RELIEF[hall] * (1.0 - line) * seen * clear);
			o.y += w.y * (smoothstep(1.0 - 2.4 * soft, 1.0, line) * seen * clear + 0.8 * smoothstep(0.07, 0.02, d));
			if (w.y == most) {
				o.z = floor(b) + own + (eye_of ? 0.0 : 3.0);
				o.w = mix(0.6, mod(floor(b), 2.0) < 0.5 ? 1.0 : DEEP, clear);
				mixed = 1.0 - clear;
			}
		} else {
			// Frets run one way in one row and mirrored in the next.
			vec2 c = vec2(row < 1.5 ? f.x + 0.5 : 0.5 - f.x, row < 1.5 ? f.y + 0.5 : 0.5 - f.y) * 8.0 - 0.5;
			vec2 i = floor(c), k = smoothstep(0.5 - soft * 1.6, 0.5 + soft * 1.6, c - i);
			float v = mix(mix(knot(i), knot(i + vec2(1, 0)), k.x), mix(knot(i + vec2(0, 1)), knot(i + vec2(1, 1)), k.x), k.y);
			float clear = told(0.167, grain);
			o.x += w.y * 0.26 * mix(0.5, v, clear);
			o.y += w.y * (1.0 - smoothstep(0.0, 0.5, abs(v - 0.5))) * 0.9 * seen * clear;
			if (w.y == most) {
				o.z = v > 0.5 ? row * 2.0 + mod(floor(u.y / 3.0), 3.0) : 6.0 + row;
				o.w = mix(0.6, mix(DEEP, 1.0, v), clear);
				mixed = 1.0 - clear;
			}
		}
	}
	if (w.z > 0.01) {
		// Mirrored left and right and every eight tiles along, like a painted cloth.
		vec2 u = vec2(a / TAU * 10.0, s * 0.625);
		vec2 id = vec2(floor(mod(u.x, 10.0)), mod(floor(u.y), 16.0)), f = fract(u) - 0.5;
		bool side = id.x > 4.5, back = id.y > 7.5;
		id = vec2(side ? 9.0 - id.x : id.x, back ? 15.0 - id.y : id.y);
		bool turn = cellhash(id + mod(floor(u.y / 16.0), 40.0 * LOOSE[hall]) * 13.0) < 0.5;
		if ((turn != side) != back) f.x = -f.x;
		vec2 m = f + 0.5, n = 0.5 - f;
		float round_off = 0.5 + 0.5 * sin(s * W * 24.0);
		float d1 = mix(m.x + m.y, length(m), round_off), d2 = mix(n.x + n.y, length(n), round_off);
		float d = min(abs(d1 - 0.5), abs(d2 - 0.5));
		float thick = smoothstep(0.10 + soft * 0.3, 0.075 - soft * 0.1, d);
		float thin = smoothstep(0.022 + soft * 0.2, 0.0, abs(d - 0.17)) + smoothstep(0.022 + soft * 0.2, 0.0, abs(d - 0.25));
		float dots = smoothstep(0.05, 0.02, abs(min(d1, d2) - 0.12)) * step(min(d1, d2), 0.3);
		float clear = told(0.30, grain);
		thin *= told(0.06, grain);
		o.x += w.z * (0.24 * mix(0.3, thick, clear) + 0.07 * thin * seen + 0.05 * dots * clear);
		o.y += w.z * (smoothstep(0.03 + soft * 0.3, 0.0, abs(d - 0.088)) * clear + thin * 0.55 + dots * 0.5 * clear) * seen;
		if (w.z == most) {
			o.z = thick > 0.5 ? floor(u.y / 16.0) + 1.0 : (d1 < d2 ? 6.0 : 0.0);
			o.w = mix(0.6, thick > 0.5 ? 1.0 : DEEP, clear);
			mixed = 1.0 - clear;
		}
	}
	float song = textureLod(history, vec2(abs(round_it) / PI * 0.86 + 0.02, clamp(dist / 48.0, 0.0, 0.98)), 0.0).r;
	o.x *= RELIEF[hall] * abs(2.0 * k - 1.0);
	o.x += song * song * 0.7 * min(broad, 1.6);
	if (hall == 1) o.x += 0.42 * smoothstep(0.30, 0.36, abs(fract(s / 8.0) - 0.5)) * smoothstep(0.02, 0.10, abs(2.0 * k - 1.0));  // pillars and beams
	// Gates: a frame that stands out where one hall ends and the next begins.
	float gate = k > 0.0 && k < 1.0 ? bump((k - 0.5) * 9.0) * smoothstep(0.9, 1.0, halls.w) : 0.0;
	o.x += 0.55 * gate;
	o.y += 1.1 * gate;
	for (int i = 0; i < 2; i++) {
		if (pushes[i].z == 0.0) continue;
		float turn = abs(round_it - pushes[i].x);
		vec2 off = vec2(min(turn, TAU - turn) * near_r, ahead - pushes[i].y) / (0.75 + 0.22 * near_r);
		o.x -= pushes[i].z * exp(-dot(off, off));
	}
	o.x *= 1.0 + 0.16 * a_kick * smoothstep(20.0, 4.0, dist);
	o.x += 0.34 * ripple.y * bump((dist - ripple.x) * 0.7);
	o.y *= (0.35 + 0.9 * spec_calm(abs(round_it) / PI * 0.8)) * smoothstep(44.0, 15.0, dist);
	return o;
}
// How far the wall can stand out at most: what lies further in than that is open air.
float highest(float k) {
	int hall = hall_at(k);
	float most = 0.76 * RELIEF[hall] + 0.7 * min(wide_at(k), 1.6) + (hall == 1 ? 0.42 : 0.0) + (halls.w > 0.0 ? 0.55 : 0.0);
	return (most + max(-pushes[0].z, 0.0) + max(-pushes[1].z, 0.0)) * 1.16 + 0.34;
}
// The distance to the tunnel, and in `go` how far a ray may go on from here.
float gap(vec3 p, float pixel, out float go) {
	vec2 q = p.xy - centre_at(p.z);
	float mixed, s = travel - p.z, k = next_hall(s), which, l = across(q, k), broad = R * wide_at(k);
	float rib = ribs(q / room, s, k, which) * room, air = (broad - highest(k)) * room - l;
	float sure = 0.82 / max(room, 1.0) * rib;
	go = min(sure, 0.9 * air);
	if (air > 0.25) return min(air, rib);
	float d = (broad - wall(q, s, -p.z, pixel, k, mixed).x) * room - l;
	go = min(sure, d * (int((k > 0.5 ? halls.y : halls.x) + 0.5) == 4 ? 0.44 : 0.58) / max(room, 1.0));
	return min(d, rib);
}
float gap(vec3 p, float pixel) { float go; return gap(p, pixel, go); }
void fragment() {
	if (gone(WHERE)) discard;
	vec3 rd = normalize(at - eye);
	float t = 0.9, px = 0.0011, d = 0.0, go = 0.0, pixel = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	for (float i = 0.0; i < steps * fineness(); i++) {
		d = gap(eye + rd * t, pixel, go);
		if (d < px * t || t > 62.0) break;
		t += go + 0.0015 * t;
	}
	vec3 p = eye + rd * t;
	float e = max(0.010, 0.0030 * t), mixed;
	vec2 q = p.xy - centre_at(p.z);
	float s = travel - p.z;
	float k = next_hall(s), broad = wide_at(k), which;
	vec4 w = wall(q, s, -p.z, pixel, k, mixed);
	bool rib = ribs(q / room, s, k, which) * room < e * 2.0 && length(q) < 3.2 * room;
	int hall = hall_at(k);
	float light = day(s);
	vec3 n = normalize(vec3(gap(p + vec3(e, 0, 0), pixel), gap(p + vec3(0, e, 0), pixel), gap(p + vec3(0, 0, e), pixel)) - gap(p, pixel));
	float face = clamp(-dot(n, rd), 0.0, 1.0);

	float ahead = abs(p.z), passed = smoothstep(wave, wave - 9.0, ahead), turn = mix(hues.y, hues.x, passed);
	float tone = s * W * 6.0 / TAU + clock * 0.013 + turn + float(hall) * 0.17;
	float knit = w.z + floor(s / 64.0) * 3.0;
	vec3 paint = mix(yarn(knit + hues.y * 8.0), yarn(knit + hues.x * 8.0), passed);
	paint = mix(paint, hue(tone + 0.1), mixed);
	paint = mix(paint, hue(tone + 0.1), smoothstep(12.0, 30.0, t));
	paint = mix(paint * paint * vec3(0.5, 0.4, 1.0), paint, light);  // night colours are deep
	vec3 key = mix(hue(tone), paint, 0.85), other = hue(tone + 0.42);
	// A lamp flies a few metres ahead (and one behind), so the relief casts form.
	vec3 lamp = vec3(centre_at(sign(rd.z) * 7.0), sign(rd.z) * 7.0) - p;
	float near_lamp = 1.0 / (1.0 + dot(lamp, lamp) * 0.045 / (broad * broad));
	vec3 l1 = normalize(lamp), l2 = vec3(0.0, 0.0, -sign(rd.z) * -1.0);
	float deep = w.x / mix(RELIEF[hall], 1.0, 0.25), open = clamp(1.15 - deep * -1.0 - 0.75, 0.0, 1.0);  // recesses are darker
	vec3 film = hue(face * 0.7 + deep * 0.8 + tone + 0.2);  // oil-slick reflection
	vec3 c = mix(key, vec3(1.0), 0.12) * (0.07 + 1.05 * max(dot(n, l1), 0.0) * near_lamp) + key * 0.22 * face + film * pow(1.0 - face, 2.5) * 0.40;
	c += other * pow(max(dot(reflect(rd, n), l2), 0.0), 14.0) * 0.8 + film * 0.10 * face;
	c *= (0.45 + open) * w.w * mix(0.07, 1.5, light);
	// Waves of light overtake the listener and race ahead.
	float run = fract(s / 64.0 - clock * 0.16);
	c += other * (bump((run - 0.5) * 9.0) * (0.25 + w.y)) * (0.35 + 0.8 * a_calm + 0.5 * a_pad) * smoothstep(3.0, 9.0, t) * mix(0.35, 1.0, light);
	// Close walls rush by: soften them with speed, as motion blur would.
	// This is also what keeps the flight below three flashes a second (tools/flash.sh).
	float reach = (2.5 + calm_speed * 2.2) * max(room, 1.0) * min(broad, 1.5) * (1.0 + 0.4 * max(a_bright - 0.5, 0.0));
	float rush = smoothstep(reach * 1.5, reach * 0.5, t) * smoothstep(0.5, 2.0, calm_speed);
	// Colour may race past, brightness may not: form shows as hue, at even luminance.
	c = mix(c, mix(hue(tone + n.x * 0.22 + n.y * 0.16 + deep * 0.55), paint, 0.75) * (0.30 + 1.0 * open), rush * 0.45);
	float slow = smoothstep(3.6, 2.0, calm_speed);  // only then may dark yarns pass by as dark
	float even = mix(0.006, mix(0.15, 0.20, slow), light) * mix(1.0, w.w, 0.7 * slow);
	float lum = dot(c * c, vec3(0.2126, 0.7152, 0.0722));
	c *= pow(clamp(even / max(lum, 0.002), 0.05, 14.0), 0.5 * even_out * rush);
	c -= 0.45 * min(c.r, min(c.g, c.b));  // neon has no grey in it
	// The lines are what shines, by night they alone, and most of all as the wave of a drop runs along them.
	float crest = burst * bump((ahead - wave) * 0.16);
	vec3 wire = hue(tone + 0.5 * deep + 0.3);
	c += mix(wire, vec3(1.0), 0.10 + 0.2 * crest) * w.y * mix(mix(1.3, 0.7, light) + 0.5 * dance + 0.5 * burst + 0.8 * crest, 0.45, rush * (1.0 - slow))
		+ wire * crest * 0.6;
	// What hands have put there: a blossom of light that opens into rings, and goes by with the wall.
	float at_angle = around(q, hall);
	vec3 given = vec3(0.0);
	for (int i = 0; i < 12; i++) {
		vec4 b = blooms[i];
		if (b.z <= 0.0) continue;
		float away = mod(at_angle - b.x + PI, TAU) - PI;
		vec2 off = vec2(away * R * broad, mod(s - b.y + 512.0, 1024.0) - 512.0) / (0.6 + 0.4 * broad);
		float l = length(off);
		if (l > 2.6) continue;
		l /= 1.0 + 0.20 * cos(atan(off.x, off.y) * 8.0);
		float front = 0.30 + 1.5 * (1.0 - exp(-b.w * 1.6)), fine = min(9.0, 0.5 / (t * pixel + 1e-4));
		float ring = 1.2 * bump((l - front) * fine) * exp(-b.w * 0.55) + 0.9 * bump((l - front * 0.62) * fine) * exp(-b.w * 0.7) + 0.7 * bump((l - front * 0.32) * fine) * exp(-b.w * 0.8);
		given += mix(hue(tone + 0.55 + 0.25 * l), vec3(1.0, 0.95, 0.85), 0.25) * b.z * (ring + 0.6 * exp(-l * l * 14.0) * exp(-b.w * 0.5));
	}
	for (int i = 0; i < 2; i++) {
		if (pushes[i].w <= 0.0) continue;
		float away = abs(at_angle - pushes[i].x), l = length(vec2(min(away, TAU - away) * R * broad, -p.z - pushes[i].y)) / (0.6 + 0.4 * broad);
		given += mix(other, vec3(1.0), 0.45) * pushes[i].w * (0.45 * exp(-l * l * 2.5) * (0.25 + w.y) + 0.8 * bump((l - 1.0) * 9.0));
	}
	c += given;
	if (rib) {
		// Dark rods, on which the music climbs: each ring has its own tone.
		vec3 own = hue(tone + 0.42 + 0.07 * which);
		float tone_of = which < 0.0 ? 0.35 : spec_calm(0.06 + 0.7 * hash1(which));
		c = own * (0.10 + 0.55 * pow(1.0 - face, 1.5) + (0.15 + 0.95 * tone_of) * (which < 0.0 ? 0.35 : 1.0) * smoothstep(0.35, 0.95, face)) + given * 0.5;
		c += other * pow(max(dot(reflect(rd, n), l1), 0.0), 18.0) * 0.6;
	}
	vec3 far = hue(clock * 0.013 + (travel + 40.0) * W * 6.0 / TAU + 0.16 + turn);
	c = mix(c, far * (0.32 + 0.25 * a_calm) * mix(0.10, 0.9, day(travel + 34.0)), 1.0 - exp(-t * t * 0.0011 / (room * min(broad, 1.7))));

	c = attuned(c * mix(0.7, 1.12, glow), 0.03);
	ALBEDO = display(c / (1.0 + c * 0.38) * 0.95 * share_of(WHERE, glowing(c)));
}

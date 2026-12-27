shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
// A Mandelbulb drifting towards its Julia sets, and a cabinet of mirrors around it. The
// mirrors stand far outside at first; as they close in, reflections of the ball arrive from
// all sides, until the twelve corners of an icosahedron are filled and grow together.
uniform float mirror = 0.0;  // 0 a single ball, 1 all mirrors meet in the listener
uniform float clock = 0.0;
uniform float size = 1.0;  // of the ball: a bud below 1
uniform float away = 0.0;  // metres it has drifted off behind the mirrors
uniform float leap = 0.0;  // how far its shape is ahead of the music
uniform float apart = 0.5;  // how far two hands have pulled it apart: the farther, the more petals
uniform float tint = 0.0;
uniform float shades = 1.0;  // how much the reflections differ in colour
uniform float dance = 0.0;  // the listener goes along with the music
uniform mat3 room = mat3(1.0);  // how the hands have turned the mirrors
uniform mat3 ball = mat3(1.0);  // and the ball in its chamber
const float R = 1.3;
const vec3 MIRROR = vec3(-0.5, -0.809017, 0.309017);
const vec3 HOME = vec3(0.525731, 0.0, 0.850651);  // a corner of the icosahedron, lies ahead
varying vec3 at;
varying flat vec3 eye;
varying flat vec2 set_up;  // mirrors' distance, ball's distance
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
	eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
	float open = 1.0 - mirror;
	set_up = vec2(5.5 * open * open, mix(2.15, 2.12 + away, mirror) * exp2(-0.6 * pull) - 0.07 * a_beat * mirror);
}
// Into the one chamber that holds the ball; `n` counts the reflections.
vec3 fold(vec3 p, float k, out float n) {
	n = 0.0;
	for (int i = 0; i < 4; i++) {
		n += step(p.x, -k) + step(p.y, -k) + step(p.z, -k);
		p = abs(p + k) - k;
		float d = min(dot(p, MIRROR) + k, 0.0);
		n += step(d, -1e-5);
		p -= 2.0 * d * MIRROR;
	}
	return p;
}
vec3 aim(vec3 p) {
	p = p * room;
	return vec3(-0.850651 * p.x - 0.525731 * p.z, p.y, 0.525731 * p.x - 0.850651 * p.z);
}
float bulb(vec3 p, int turns, out float trap) {
	p = ball * p;
	p.xz = rot(clock * 0.15) * p.xz;
	p.yz = rot(clock * 0.07) * p.yz;
	vec3 z = p;
	float grown = a_phase + leap;
	vec3 c = mix(p, vec3(0.45 * sin(grown * 0.19), 0.55 * cos(grown * 0.13), 0.35 * sin(grown * 0.11 + 1.0)),
		0.30 + 0.22 * sin(grown * 0.08));
	float power = max(6.5 + 1.5 * sin(grown * 0.07) + 5.0 * (apart - 0.5), 5.0)  // below that it is dust
		+ (0.4 * a_bass + 0.3 * a_beat) * mix(1.0, 0.3, max(mirror, smoothstep(0.45, 0.8, apart)));  // so many petals jerking on a fast beat flicker
	float dr = 1.0, r = length(z);
	trap = 10.0;
	for (int i = 0; i < turns; i++) {
		if (r > 1.6) break;
		float th = acos(clamp(z.y / max(r, 1e-4), -1.0, 1.0)) * power + grown * 0.12;
		float ph = atan(z.z, z.x) * 7.0;
		float rp = pow(max(r, 1e-4), power - 1.0);
		dr = rp * power * dr + 1.0;
		z = rp * r * vec3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph)) + c;
		r = length(z);
		trap = min(trap, dot(z, z));
	}
	return 0.5 * log(max(r, 1e-4)) * r / dr;
}
vec3 middle() { return normalize(HOME + vec3(0.10, 0.19, 0.0) * mirror * size) * set_up.y; }  // off the axis: petals
float map(vec3 p, int turns, out float trap, out float n) {
	vec3 q = (fold(aim(p), set_up.x, n) - middle()) / size;
	float l = length(q);
	trap = 1.0;
	if (l > R + 0.12) return (l - R) * size;  // far from the ball: no need to look closely
	return bulb(q, turns, trap) * size;
}
// A colour of pal(), but green and yellow no brighter than blue: petals that move under a light then
// change in hue, not in brightness, which would flicker.
vec3 dye(float t) {
	vec3 c = pal(t);
	return c * min(0.48 / sqrt(dot(c * c, vec3(0.2126, 0.7152, 0.0722))), 1.35);
}
void fragment() {
	if (gone(WHERE)) discard;
	vec3 rd = normalize(at - eye);
	bool rich = a_quality > 1.5;
	int turns = rich ? int(mix(9.0, 6.0, mirror)) : 4;
	int steps = rich ? int(mix(150.0, 84.0, mirror) * fineness()) : 40;
	float reach = mix(3.6, 13.0, smoothstep(0.0, 0.05, mirror));
	float t = 0.15, trap = 0.0, glow = 0.0, dist = 1.0, n = 0.0, hit = 0.0;
	for (int i = 0; i < steps; i++) {
		dist = map(eye + rd * t, turns, trap, n);
		glow += exp(-dist * 26.0);
		if (dist < (rich ? mix(0.00035, 0.0009, mirror) : 0.0016) * (1.0 + t)) { hit = 1.0 - float(i) / float(steps); break; }
		t += dist;
		if (t > reach) break;
	}
	vec3 c = vec3(0.0);
	float a_n = 0.0;
	float shift = 0.035 * sin(n * 1.7) * mirror * shades, tone = a_phase * 0.05 + tint;  // every reflection in a shade of its own
	hit = rich ? sqrt(hit) * 1.35 : hit;
	if (hit > 0.0) {
		// Lit inside the one chamber: a light fixed in the room would break off at every mirror.
		vec3 q = fold(aim(eye + rd * t), set_up.x, a_n);
		vec3 look = normalize(q - fold(aim(eye + rd * (t - 0.002)), set_up.x, a_n));
		q = (q - middle()) / size;
		vec2 e = vec2(1.0, -1.0) * (rich ? mix(0.0007, 0.002, mirror) : 0.003) * (1.0 + t * mirror);
		float a;
		vec3 m = normalize(e.xyy * bulb(q + e.xyy, turns, a) + e.yyx * bulb(q + e.yyx, turns, a)
			+ e.yxy * bulb(q + e.yxy, turns, a) + e.xxx * bulb(q + e.xxx, turns, a));
		vec3 base = dye(sqrt(trap) * (0.9 + 0.5 * dance) + tone + shift);
		float key = max(dot(m, normalize(mix(aim(vec3(0.5, 0.8, 0.6)), -look + vec3(-0.35, 0.55, 0.0), min(mirror * 2.5, 1.0)))), 0.0);
		float rim = 1.0 - max(dot(m, -look), 0.0);
		rim *= rim;
		// So many petals on the move flicker, so behind the mirrors light and shadow are softer.
		c = base * (0.10 + 0.75 * mix(key, 0.55, 0.62 * mirror)) * (0.3 + 0.7 * mix(hit, 0.8, 0.62 * mirror)) * (0.7 + 0.5 * a_calm);
		c += dye(tone + 0.6 + shift) * rim * (0.25 + 0.6 * a_calm + 0.35 * dance);
	}
	if (hit > 0.0 && a_lamp0.w + a_lamp1.w > 0.01) {
		// A light in the hand. Behind the mirrors it burns in every reflection.
		vec3 f = fold(aim(eye + rd * t), set_up.x, a_n);
		vec3 g = fold(aim(a_lamp0.xyz * t), set_up.x, a_n) - f, h = fold(aim(a_lamp1.xyz * t), set_up.x, a_n) - f;
		float lamp = a_lamp0.w * exp(-dot(g, g) * 22.0) + a_lamp1.w * exp(-dot(h, h) * 22.0);
		c += (c * 0.9 + pal(sqrt(trap) * 0.9 + tone + 0.4) * 0.12) * lamp;
	}
	c += pal(tone + 0.45 + shift) * min(glow, 40.0) * (1.0 + 0.8 * dance) * (rich ? 0.012 : 0.022) * (0.35 + 0.9 * a_calm) * mix(1.0, 0.6, mirror);
	c *= exp(-max(t - 3.0, 0.0) * 0.16 * mirror);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

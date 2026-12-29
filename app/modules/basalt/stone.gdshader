shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "stone.gdshaderinc"
uniform float side = 1.0;  // -1: the roof
uniform vec4 aims[2];  // what each hand points at: x, z, how much to show it, which side

varying vec3 at;  // as in the hall
varying vec3 there;  // as in the room
varying vec3 out_of;
varying flat vec2 mine;
varying flat float level;
varying flat float quiet;
varying float lower;  // where the neighbour ends
varying vec4 kind;

void vertex() {
	float a = level_of(UV, side), b = COLOR.r > 0.25 ? level_of(UV2, side) : a;
	float low = side * min(side * a, side * b);
	vec3 p = VERTEX;
	p.y = COLOR.r > 0.75 ? low - side * mix(1.3, 0.34, smoothstep(3.0, 6.0, length(UV))) : a + side * VERTEX.y;
	VERTEX = p;
	at = p;
	there = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	out_of = NORMAL * vec3(1.0, side, 1.0);
	mine = UV;
	level = a;
	quiet = hushed(UV, side);
	lower = low;
	kind = COLOR;
}

void fragment() {
	if (gone(WHERE)) discard;
	float r = length(at.xz), own = hash2(mine * 3.17 + 5.0);
	if (side < 0.0 && level > 21.0) discard;  // it is out of the way
	vec3 eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz;
	vec3 v = at - (vec4(eye, 1.0) * MODEL_MATRIX).xyz;
	float far = length(v);
	v /= max(far, 0.001);
	bool top = kind.r < 0.25;
	vec3 n = normalize(out_of);
	float fine = 1.0 / (1.0 + far * far * 0.006);
	float above = side * (at.y - lower);  // over the neighbour, negative down in the crack
	float down = side * (level - at.y);  // from its own end
	float tone, wet = 0.0, dark = 1.0;
	if (top) {
		vec2 q = at.xz;
		float a = noise2(q * 7.0), b = noise2(q * 23.0 + 4.0);
		tone = 0.62 + 0.55 * a * b + 0.30 * own;
		n = normalize(n + vec3(noise2(q * 15.0) - 0.5, 0.0, noise2(q * 15.0 + 9.0) - 0.5) * 0.35 * fine);
		dark = 1.0 - 0.35 * smoothstep(0.93, 1.0, kind.g);
		// Rain has gathered in the hollow ones.
		float pool = step(0.62, fract(own * 5.3)) * smoothstep(0.62 + 0.16 * a, 0.52 + 0.16 * a, kind.g) * step(0.0, side);
		wet = pool;
		n = normalize(mix(n, vec3(0.03 * sin(clock * 1.7 + q.x * 9.0), 1.0, 0.03 * sin(clock * 1.3 + q.y * 11.0)), pool));
	} else {
		// Cross joints cut the columns into drums, each a little out of line.
		float cut = down * (0.9 + 0.7 * own) + own * 7.0;
		float drum = floor(cut), line = abs(fract(cut) - 0.5);
		float joint = smoothstep(0.5 - (0.018 + 0.010 * far * 0.2), 0.5, line);
		float stripe = noise2(vec2(kind.a * 7.0 + kind.b * 40.0, at.y * 1.3)) * noise2(vec2(kind.a * 23.0 + kind.b * 40.0, at.y * 5.0));
		tone = 0.50 + 0.42 * kind.b + 0.55 * stripe * (0.4 + 0.6 * fine) + 0.14 * hash2(vec2(drum, own * 50.0));
		tone *= 1.0 - 0.62 * joint;
		n = normalize(n + vec3(0.0, (hash2(vec2(drum, own * 90.0)) - 0.5) * 0.35, 0.0));
		dark = mix(0.12, 1.0, 1.0 - exp(-max(above, 0.0) * 2.2)) * (above < 0.0 ? 0.25 : 1.0);
		dark *= 0.80 + 0.20 * smoothstep(0.0, 0.08, min(kind.a, 1.0 - kind.a));
	}
	vec3 rock = vec3(0.46, 0.48, 0.53) * tone;
	// Daylight, or what there is of it, falls in through the mouth and through the roof.
	vec3 l = normalize(vec3(-at.x * 0.6, 3.0 - at.y, -17.0 - at.z));
	float reach = exp(-max(at.z + 9.0, 0.0) * 0.050) * (1.0 - 0.72 * still);
	float grazing = max(dot(n, l), 0.0);
	vec3 c = rock * cold * (grazing * 0.72 + 0.045 + 0.11 * max(n.y, 0.0)) * reach * dark;
	c += rock * mix(cold, night, 0.5) * (0.10 + 0.08 * max(n.y, 0.0)) * dark;
	float up = max(n.y, 0.0) * 0.5 + 0.10;
	c += rock * mix(cold, vec3(1.0), 0.25) * up * wide_open * exp(-r * r * 0.008) * 0.60 * dark;
	vec3 h = normalize(l - v);
	float shine = pow(max(dot(n, h), 0.0), 38.0) * (0.22 + 0.5 * fine);
	c += cold * shine * reach * dark * (0.5 + 0.8 * tone);
	if (wet > 0.0) {
		vec3 m = reflect(v, n);
		float f = 0.06 + 0.94 * pow(clamp(1.0 + dot(v, n), 0.0, 1.0), 4.0);
		c = mix(c, outside(m) * (f * 2.0 + 0.10) + cold * 0.035 * reach + c * 0.35 + hot * 0.05 * ember, wet);
	}
	// The glow from below.
	float heat = ember * (0.75 + 0.5 * noise2(mine * 0.5 + clock * 0.15)) * (1.0 - 0.75 * quiet);
	if (side > 0.0) {
		float deep = clamp(-above / 0.34, 0.0, 1.0);
		if (!top) {
			c += mix(hot, vec3(1.0, 0.86, 0.62), 0.45 * deep) * (deep * deep * 1.35 + 0.12 * step(above, 0.0)) * heat;
			c += rock * hot * exp(-max(above, 0.0) * 1.7) * 0.95 * heat * (1.0 - exp(-r * 0.4));
		}
		// The dance floor: light in the cracks around the columns one has trodden on.
		float near = smoothstep(3.6, 1.4, length(mine));
		float trod = trodden(mine) * near;
		for (int i = 0; i < 6; i++) if (steps[i].w > 0.0) trod += near * steps[i].w * bump(length(mine - steps[i].xy) / 0.42) * exp(-steps[i].z * 1.3) * smoothstep(0.0, 0.06, steps[i].z);
		vec3 burns = mix(hot, vec3(1.0, 0.86, 0.62), 0.35);
		c += burns * trod * (top ? smoothstep(0.80, 1.0, kind.g) * 0.75 + 0.05 : 0.45);
		// Its rim is marked, so that one feels without looking where it ends.
		c += hot * near * smoothstep(0.90, 1.0, kind.g) * smoothstep(1.2, 1.9, length(mine)) * smoothstep(2.3, 1.9, length(mine)) * 0.30 * heat * (top ? 1.0 : 0.0);
		float tall = jump(mine, length(mine), own);
		float risen = clamp(tall, 0.0, 1.0);
		c += hot * smoothstep(0.88, 1.0, kind.g) * risen * 0.34 * (top ? 1.0 : exp(-down * 5.0));
	} else {
		c += rock * hot * max(-n.y, 0.18) * 0.16 * heat * exp(-r * 0.05) * (1.0 - 0.6 * wide_open);
	}
	// The column a hand holds is hot, and the one it points at has a bright edge.
	float edge = top ? smoothstep(0.80, 1.0, kind.g) : exp(-abs(down) * 2.5) * (0.35 + 0.65 * smoothstep(0.12, 0.0, min(kind.a, 1.0 - kind.a)));
	for (int i = 0; i < DRAWN; i++) {
		vec4 k = drawn[i];
		if (k.w * side <= 0.0 || k.z == 0.0) continue;
		float with_it = bunch(mine, k, 1.0) * min(abs(k.z) * 1.5, 1.0);
		c += mix(hot, vec3(1.0, 0.86, 0.62), 0.4 * with_it) * with_it * (edge * 0.75 + (top ? 0.04 : 0.15 * exp(-max(above, 0.0) * 0.9)));
	}
	for (int i = 0; i < 2; i++) {
		vec4 k = aims[i];
		if (k.w * side <= 0.0) continue;
		bool under_feet = k.w > 1.5;
		float with_it = under_feet ? step(length(mine), 2.1) * smoothstep(0.6, 1.9, length(mine)) : bunch(mine, k, 1.0);
		c += mix(cold, vec3(1.0), 0.35 * with_it) * edge * k.z * (with_it > 0.99 ? 1.0 : 0.55 * with_it);
	}
	// The pillar one stands on glows down its flanks while it is up.
	if (side > 0.0) c += hot * min(ride, 1.0) * bump(max(length(mine) - 2.0, 0.0) / 1.7) * smoothstep(1.7, 2.2, length(mine)) * (top ? 0.30 * smoothstep(0.85, 1.0, kind.g) : 0.20 * exp(-down * 1.6));
	c += rock * lit_by_hand(normalize(there - a_centre), 14.0) * mix(cold, vec3(1.0), 0.4) * 0.40;
	// Spray hangs in the mouth.
	vec3 air = outside(normalize(vec3(v.x, 0.02, v.z)));
	c = mix(c, air, (1.0 - exp(-max(far - 6.0, 0.0) * 0.022)) * mix(0.35, 1.0, clamp(-v.z, 0.0, 1.0)));
	c = attuned(c, 0.10);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

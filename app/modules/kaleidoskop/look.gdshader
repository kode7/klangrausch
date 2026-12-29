shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
// Mirrors folded in 3D. The pattern is a relief: each eye looks along its own ray until it
// meets the surface, whose bright lines stand out as ridges metres in front of the dark.
uniform float near = 2.4;  // metres to the brightest ridges and to the dark; the hands draw them out or push them in
uniform float deep = 4.8;
uniform float bulge = 0.0;  // 1 drawn out, -1 pushed in
uniform float outer = 0.0;  // how far the left hand has turned the mirrors, in radians
uniform float inner = 0.0;  // and the right one
uniform float narrow = 0.0;  // 1: more mirrors close in and cut it into a mosaic, -1: it opens up wide
uniform float whirl = 0.0;  // how far drops have turned the rings against each other, in radians
uniform vec4 palms[2];  // where each hand points, and how much it shows
uniform float pulse = 0.0;  // since the last beat, 0 to 1: rings run out from the hands
uniform float flow = 0.0;  // how far the rings are ahead of the music on their way outwards
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre; }
vec2 fold(vec3 p) {
	// Icosahedral mirror folds: symmetric all around, no poles.
	const vec3 n1 = vec3(-0.5, -0.809017, 0.309017);
	for (int i = 0; i < 5; i++) {
		p = abs(p);
		p -= 2.0 * min(dot(p, n1), 0.0) * n1;
	}
	vec2 q = p.xy / max(p.z, 0.2);
	// Four more mirrors around it. At first they stand just outside, where they reflect nothing.
	float m = 0.64 * exp2(-3.4 * max(narrow, 0.0));
	q = abs(mod(q - m, 4.0 * m) - 2.0 * m) - m;
	return q * (2.2 - 0.14 * a_calm) * exp2(narrow - 0.35 * pull - 0.75 * bulge);
}
vec2 again(vec2 q, float fi) {
	return (abs(rot(a_phase * 0.06 + fi * 0.9 + (fi < 0.5 ? outer * 0.5 + whirl : (fi < 1.5 ? inner * 0.6 - whirl * 1.3 : 0.0))) * q) - vec2(0.42 + 0.10 * sin(a_phase * 0.21 + fi), 0.28)) * 1.32;
}
float wave(vec2 q, float fi) { return abs(sin(length(q) * 5.0 - (a_phase + flow) * (0.9 + 0.2 * fi))); }
// 0 in the dark, 1 on the brightest ridges. Fine lines rise less, or they would be needles.
float height(vec3 d) {
	vec2 q = fold(d);
	float h = 0.0, w = 0.50;
	for (float fi = 0.0; fi < 4.0; fi++) {
		q = again(q, fi);
		float r = 1.0 - wave(q, fi);
		h += r * r * w * (0.75 + 0.5 * spec_calm(0.08 + fi * 0.2) + 0.22 * a_beat);
		w *= 0.52;
	}
	return min(h, 1.15) * (1.0 - 0.35 * max(narrow, 0.0));
}
float ground(vec3 d) { return mix(deep, near, smoothstep(0.02, 1.1, height(d))); }
void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
	vec3 ray = normalize(at - eye) * grab;  // into the turned chamber of mirrors
	eye = eye * grab;
	vec3 d = ray;
	// The viewer drifts slowly off the middle, so the ridges slide in front of each other.
	eye += vec3(sin(a_phase * 0.11), 0.6 * sin(a_phase * 0.083 + 1.0), cos(a_phase * 0.097)) * 0.36;
	float far = 0.0, light = 1.0;
	if (a_quality > 1.5) {
		float b = dot(eye, ray), c = dot(eye, eye);
		// Even steps in 1/r: that is even steps across the pattern, so no thin ridge is jumped.
		float before = 0.0, t = 0.0, steps = floor(40.0 * (bulge > 0.0 ? 1.0 + 0.4 * bulge : 1.0 + 0.2 * bulge) * min(fineness(), 1.0));
		for (float i = 0.0; i <= steps; i++) {
			float shell = 1.0 / mix(1.0 / near, 1.0 / deep, i / steps);
			before = t;
			t = -b + sqrt(max(b * b - c + shell * shell, 0.0));
			vec3 p = eye + ray * t;
			if (ground(p / length(p)) <= shell) break;
		}
		// Close in on the surface between the last two steps.
		float a = before, z = t;
		for (int i = 0; i < 5; i++) {
			float m = (a + z) * 0.5;
			vec3 p = eye + ray * m;
			float r = length(p);
			if (ground(p / r) > r) a = m; else z = m;
		}
		vec3 p = eye + ray * z;
		float r = length(p);
		d = p / r;
		far = (r - near) / (deep - near);
		// Light from where the viewer stands and a little from above shapes the slopes.
		vec3 u = normalize(cross(d, vec3(0.31, 0.9, 0.27))), v = cross(d, u);
		const float TINY = 0.006;
		float gu = (ground(normalize(d + u * TINY)) - r) / (TINY * r), gv = (ground(normalize(d + v * TINY)) - r) / (TINY * r);
		vec3 n = normalize(-d + u * gu + v * gv);
		light = 0.30 + 0.75 * max(dot(n, normalize(vec3(0.25, 0.75, 0.1) * grab - d * 0.8)), 0.0);
	}
	vec2 q = fold(d);
	vec3 c = vec3(0.0);
	vec4 rings = vec4(0.0);  // colour times strength, strength
	if (palms[0].w + palms[1].w > 0.01) {
		// A light in the hand appears in all 120 reflections: a core and a ring.
		vec2 far_from = vec2(length(q - fold(palms[0].xyz * grab)), length(q - fold(palms[1].xyz * grab)));
		for (int i = 0; i < 2; i++) {
			float r = i == 0 ? far_from.x : far_from.y, on = palms[i].w, runs = 0.20 + 0.42 * pulse;
			float l = 1.2 * exp(-r * r * 160.0) * on + 1.3 * bump((r - 0.20) * 34.0) + 1.1 * bump((r - runs) * 28.0) * (1.0 - pulse) * smoothstep(0.0, 0.2, pulse);
			l = min(on * l, 1.0);
			rings += vec4(pal(a_phase * 0.07 + 0.3 + 0.45 * float(i)) * l, l);
		}
	}
	for (int i = 0; i < 4; i++) {
		float fi = float(i);
		q = again(q, fi);
		float s = spec(0.08 + fi * 0.2);
		c += pal(length(q) * 0.22 + fi * 0.17 + a_phase * 0.05) * (0.010 + 0.020 * s) / (wave(q, fi) / 5.0 + 0.018) * (0.25 + s);
	}
	if (a_quality > 1.5) {
		// Slopes keep some colour of their own, and everything sinks into the dark with depth.
		c = (c + pal(far * 0.55 + a_phase * 0.03) * 0.32 * (1.0 - 0.4 * far)) * light * mix(1.7, 0.62, smoothstep(0.0, 0.9, far));
	}
	if (rings.w > 0.001) {
		// They change the colour rather than the light: a hand that dances sweeps them through all mirrors.
		const vec3 EYE = vec3(0.2126, 0.7152, 0.0722);
		vec3 tone = rings.rgb / rings.w;
		tone = max(tone - 0.6 * min(tone.r, min(tone.g, tone.b)), 0.0);
		tone /= max(dot(tone, EYE), 0.05);
		c = mix(c, tone * (0.85 * dot(c, EYE) + 0.09 + 0.20 * max(a_lamp0.w, a_lamp1.w)), min(rings.w, 1.0) * 0.85);
	}
	ALBEDO = display((c / (1.0 + c * 0.55)) * share_of(WHERE, glowing(c)));
}

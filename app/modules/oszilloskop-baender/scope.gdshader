shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
uniform float N = 28.0;
uniform float spread = 1.0;  // 0: all ribbons in one cord
uniform float sway = 1.0;  // how far they swing
uniform float dance = 0.0;  // the listener moves along with the beat: they fan out into the depth
uniform vec2 knot = vec2(2.0, 3.0);
uniform float start = 0.0;  // where it began, another one each time
// Where hands hold the ribbons, and how tightly; how far they have drawn them, and whether they
// have let go; a quarter of a swing later, from which waves run outwards, and how much they stir.
uniform vec4 place[6];
uniform vec4 drawn[6];
uniform vec4 echo[6];
// A raw waveform jumps every frame, which makes whole areas flicker. So the ribbons
// swing in smooth harmonics, each as strong as its part of the spectrum, plus a
// trace of the real waveform for texture. The wider they swing, the less the beat jerks at them.
float swing(float a, float k, float calmer) {
	float w = 0.0;
	for (float h = 1.0; h < 6.0; h++) {
		w += mix(spec_calm(h * 0.13) * sway, spec(h * 0.13), 0.3 * calmer) * sin(a * (h + 1.0) + a_phase * (0.5 + 0.23 * h) * (mod(h, 2.0) * 2.0 - 1.0) + k * h) / sqrt(h);
	}
	return w * 0.75;
}
// Where it moves to, as a share of its distance: draws the ribbons to a hand like strings.
vec3 plucked(vec3 dir, out float stir) {
	stir = 0.0;
	vec3 by = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		vec3 d = place[i].xyz - dir;
		float off = length(d), ring = off * 5.0 * drawn[i].w;
		by += (drawn[i].xyz * cos(ring) + echo[i].xyz * sin(ring)) * exp(-off * mix(3.0, 1.6, drawn[i].w));
		stir += echo[i].w * exp(-off * 1.6);
		by += ((d * 0.75 - dir * 0.22) * exp(-off * off * 7.0) + d * 0.22 * exp(-off * off * 1.6)) * place[i].w;
	}
	return by;
}
varying vec2 g;
varying float e;
varying flat float tone;
varying flat float thin;
void vertex() {
	g = VERTEX.xy;
	float layer = floor(g.y * N);
	float side = (fract(g.y * N) - 0.5) * 4.0;
	float own = layer / N, a = g.x * TAU;
	float k = 0.4 + (own - 0.4) * spread, wide = max(spread - 1.0, 0.0), cord = max(1.0 - spread, 0.0);
	float calmer = 1.0 / max(sway * sway, 1.0);
	float w = (swing(a, k, calmer) + 0.10 * calmer * wav(abs(g.x * 2.0 - 1.0))) * (1.0 - k * 0.5);
	float s = mix(spec_calm(k * 0.9), spec(k * 0.9), 0.35 * calmer);
	// A torus knot swollen by the waveform, one shell per band.
	float r = 2.4 + k * (1.5 + 2.0 * dance) + 0.9 * wide + 0.55 * cos(a * knot.y + a_phase * 0.5 + k * 2.5) + w * 0.7 + 0.065 * calmer * a_beat;
	VERTEX = vec3(cos(a * knot.x) * r, sin(a * knot.y + a_phase * 0.4 + k * (2.0 + 1.2 * dance)) * (1.0 + s * 1.3 + 0.7 * wide) + w * 0.5, sin(a * knot.x) * r);
	// The cord is twisted.
	float twist = own * TAU * 3.0 + a * 9.0 - a_phase * 0.6;
	VERTEX *= 1.0 + 0.028 * cord * cos(twist);
	VERTEX.y += 0.08 * cord * sin(twist);
	VERTEX.y += side * (0.010 + 0.045 * s) * 28.0 / N * (1.2 + wide);
	VERTEX.xz = rot(a_phase * 0.10 + k * 0.5 + start * TAU) * VERTEX.xz;
	float stir;
	VERTEX += plucked(normalize(VERTEX), stir) * length(VERTEX);
	// However wide they swing, none comes nearer to the head than about a metre.
	float off = length(VERTEX);
	VERTEX *= 0.5 * (off + 1.1 + sqrt((off - 1.1) * (off - 1.1) + 0.04)) / max(off, 0.01);
	e = spec_calm(k * 0.9);  // the ribbons leap with the music, their light follows slowly
	e += 0.4 * lit_by_hand(normalize((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre), 9.0);
	tone = k * 0.7 + start;
	// They add up where they lie on each other, and flicker where they pass one by one,
	// the more the more often they come around.
	thin = mix(0.55, 1.0, smoothstep(0.0, 0.7, spread)) / sqrt((1.2 + wide + 0.3 * dance) * knot.x * 0.5) / (1.0 + 0.5 * min(stir, 1.0));
}
void fragment() {
	// Whole turns of the colours along the ribbon, or its two ends would not match.
	ALBEDO = display(pal(tone + g.x * 1.0 + a_phase * 0.04) * (0.14 + 0.66 * e) * thin * share_of(WHERE, 0.5));
}

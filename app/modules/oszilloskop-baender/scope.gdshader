shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
uniform float N = 28.0;
// A raw waveform jumps every frame, which makes whole areas flicker. So the ribbons
// swing in smooth harmonics, each as strong as its part of the spectrum, plus a
// trace of the real waveform for texture.
float swing(float a, float k) {
	float w = 0.0;
	for (float h = 1.0; h < 6.0; h++) {
		w += mix(spec(h * 0.13), spec_calm(h * 0.13), 0.7) * sin(a * (h + 1.0) + a_phase * (0.5 + 0.23 * h) * (mod(h, 2.0) * 2.0 - 1.0) + k * h) / sqrt(h);
	}
	return w * 0.75;
}
varying vec2 g;
varying float e;
void vertex() {
	g = VERTEX.xy;
	float layer = floor(g.y * N);
	float side = (fract(g.y * N) - 0.5) * 4.0;
	float k = layer / N, a = g.x * TAU;
	float w = (swing(a, k) + 0.10 * wav(abs(g.x * 2.0 - 1.0))) * (1.0 - k * 0.5);
	float s = mix(spec(k * 0.9), spec_calm(k * 0.9), 0.65);
	// A torus knot swollen by the waveform, one shell per band.
	float r = 2.4 + k * 1.5 + 0.55 * cos(a * 3.0 + a_phase * 0.5 + k * 2.5) + w * 0.7 + 0.065 * a_beat;
	VERTEX = vec3(cos(a * 2.0) * r, sin(a * 3.0 + a_phase * 0.4 + k * 2.0) * (1.0 + s * 1.3) + w * 0.5, sin(a * 2.0) * r);
	VERTEX.y += side * (0.010 + 0.045 * s) * 28.0 / N;
	VERTEX.xz = rot(a_phase * 0.10 + k * 0.5) * VERTEX.xz;
	e = spec_calm(k * 0.9);  // the ribbons leap with the music, their light follows slowly
}
void fragment() {
	float k = floor(g.y * N) / N;
	// Whole turns of the colours along the ribbon, or its two ends would not match.
	ALBEDO = display(pal(k * 0.7 + g.x * 1.0 + a_phase * 0.04) * (0.14 + 0.66 * e) * share_of(WHERE, 0.5));
}

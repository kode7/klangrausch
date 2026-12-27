// Shared by the threads and the ground behind them: night (black) and day (a deep sky in the
// colours the threads do not have). The border between the two travels around the listener, so
// every spot changes once and slowly.
#include "res://shaders/common.gdshaderinc"
uniform vec4 border = vec4(0.0, 1.0, 0.0, 2.0);  // its axis and where on it
uniform vec2 sides = vec2(0.0);  // day beyond the border, day before it
uniform float melts = 0.13;  // half the width of the border
uniform float hue = 0.0;
uniform float clock = 0.0;
float day(vec3 d) {
	float x = dot(d, border.xyz) + 0.06 * sin(d.x * 5.0 + a_phase * 0.4) * sin(d.y * 6.0 - a_phase * 0.3);
	return mix(sides.y, sides.x, smoothstep(-melts, melts, x - border.w));
}
// The glow along the border while it travels.
float dawn(vec3 d) {
	float x = day(d);
	return 4.0 * x * (1.0 - x) * step(sides.y, sides.x);
}
vec3 neon(float h) {
	vec3 c = clamp(abs(fract(h + vec3(0.0, 0.6667, 0.3333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	return mix(c, vec3(0.75), 0.10);
}

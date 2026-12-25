shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "common.gdshaderinc"
uniform sampler2D history : filter_linear, repeat_disable;
varying vec2 g;
varying float hgt;
void vertex() {
	g = VERTEX.xy;
	float x = (g.x - 0.5) * 2.0;
	// Bass runs along the valley, treble sits on the outer ridges.
	float valley = smoothstep(0.05, 0.4, abs(x));
	hgt = textureLod(history, vec2(abs(x) * 0.9 + 0.02, g.y * 0.96 + 0.01), 0.0).r;
	float ridge = noise2(vec2(x * 9.0, g.y * 14.0)) * 0.5 + 0.5;
	VERTEX = vec3(x * 26.0, -1.5 + hgt * valley * ridge * 6.5, 4.0 - g.y * 55.0);
	hgt *= valley;
}
void fragment() {
	if (mix_side != 0.0 && share_of(WHERE, 0.5) < 0.6) discard;  // solid: it crumbles
	vec2 cell = g * vec2(96.0, 110.0);
	vec2 f = abs(fract(cell) - 0.5);
	vec2 w = fwidth(cell);
	vec2 l = smoothstep(0.5 - w * 1.6 - 0.03, vec2(0.5), f) * clamp(1.2 - w * 1.5, 0.0, 1.0);
	float line = max(l.x, l.y);
	vec3 tint = pal(0.78 + hgt * 0.45 + a_phase * 0.015);
	vec3 c = tint * hgt * 0.22 + tint * line * (0.35 + hgt * 0.9);
	vec3 fog = mix(vec3(0.02, 0.0, 0.06), vec3(0.45, 0.08, 0.35), 0.4 + 0.3 * a_bass);
	ALBEDO = display(mix(c, fog, smoothstep(0.35, 1.0, g.y)) * share_of(WHERE, 1.0));
}

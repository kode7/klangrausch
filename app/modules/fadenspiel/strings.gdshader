shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "threads.gdshaderinc"
// The threads strung across the floor: pin n is tied to pin n * times, which draws a heart, a
// kidney and so on under the feet of whoever stands there.
uniform float N = 220.0;
uniform float times = 2.0;
uniform float ring = 1.0;
uniform vec4 steps[6];
const float R = 2.2;
varying vec2 q;
varying vec3 here;
varying flat float far;
void vertex() {
	float o = TAU * VERTEX.z / N, spin = clock * 0.05, t = VERTEX.x;
	vec2 a = vec2(sin(o + spin), cos(o + spin)) * R, b = vec2(sin(o * times + spin), cos(o * times + spin)) * R;
	vec2 along = b - a, side = vec2(-along.y, along.x) / max(length(along), 1e-3);
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;
	vec2 p = a + along * t;
	far = length(vec3(p.x, 0.0, p.y) - eye);
	p += side * VERTEX.y * 0.0034 * mix(far, 1.7, 0.4);
	here = vec3(p.x, 0.006, p.y);
	VERTEX = length(along) > 0.02 ? here : vec3(0.0, -1e5, 0.0);
	q = vec2(t, VERTEX_ID % 2 == 0 ? -1.0 : 1.0);
}
void fragment() {
	if (gone(WHERE)) discard;
	float y = abs(q.y), px = clamp(fwidth(q.y), 0.01, 1.0);
	float core = smoothstep(0.30 + px, max(0.30 - px, 0.0), y) * min(1.0, 0.45 / px), halo = (1.0 - y) * (1.0 - y);
	float lit = 0.30 + 0.25 * a_calm + 0.15 * bump((abs(q.x - 0.5) * 2.0 - ring) * 4.0) * (1.0 - ring);
	for (int i = 0; i < 6; i++)
		if (steps[i].w > 0.0) lit += steps[i].w * exp(-steps[i].z * 1.6) * smoothstep(0.0, 0.08, steps[i].z) * bump((length(here.xz - steps[i].xy) - 0.10 - 2.2 * steps[i].z) / 0.22);
	vec3 c = neon(hue + 0.12 + 0.25 * length(here.xz) / R) * (core * 0.8 + halo * 0.25) * lit;
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

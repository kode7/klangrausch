shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
// Drifting specks between the listener and the forest. Each beat pushes them outwards for a moment.
uniform vec3 tone_a = vec3(0.1, 0.6, 1.0);
uniform float clock = 0.0;
uniform float waves[6];
varying vec2 at;
varying float lit;
void vertex() {
	at = vec2(VERTEX.x * 2.0 - 1.0, VERTEX.y);
	float n = VERTEX.z;
	const float BOX = 9.0;
	vec3 p = vec3(hash1(n), hash1(n + 0.31), hash1(n + 0.67)) * BOX;
	p += vec3(0.05, -0.04, 0.03) * clock + 0.12 * sin(clock * 0.4 + n * vec3(1.7, 2.3, 3.1));
	p = mod(p, BOX) - BOX * 0.5;
	float r = length(p), push = 0.0;
	for (int i = 0; i < 6; i++) push += exp(-pow((r - waves[i]) * 1.6, 2.0));
	lit = smoothstep(BOX * 0.5, BOX * 0.36, r) * smoothstep(0.5, 1.0, r) * (0.25 + 0.75 * pow(hash1(n + 0.9), 3.0));
	p *= 1.0 + 0.10 * min(push, 1.0);
	vec4 v = VIEW_MATRIX * vec4(grab * p + a_centre, 1.0);
	float size = max(0.005 + 0.012 * hash1(n + 0.5), -v.z * 0.0018);
	v.xy += at * size;
	VERTEX = (inverse(MODELVIEW_MATRIX) * v).xyz;
}
void fragment() {
	if (gone(WHERE)) discard;
	vec3 c = mix(tone_a, vec3(1.0), 0.35) * lit * pow(max(1.0 - length(at), 0.0), 1.5) * 0.9;
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

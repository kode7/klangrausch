shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "arena.gdshaderinc"
// The range on the horizon, see ridge().
varying vec3 at;
varying vec2 q;
varying float up;
void vertex() {
	q = VERTEX.xz;
	float a = q.x / PEAKS * TAU, r = 176.0 + 10.4 * q.y;
	up = ridge(q.x, q.y);
	VERTEX = vec3(sin(a) * r, up, -cos(a) * r);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
}
void fragment() {
	float share = share_of(at, 0.0);
	if (mix_side != 0.0 && share < 0.6) discard;
	vec2 who;
	float e = net(q * CELL, who) / CELL, px = max(fwidth(q.x), fwidth(q.y));
	float line = smoothstep(0.022 + px, 0.022 - 0.3 * px, e) * min(1.0, 0.05 / px);
	vec3 c = range_face(line, hash2(who + 5.0), up / 30.0, haze(normalize(vec3(at.x, 0.12 * length(at.xz), at.z))));
	ALBEDO = c * share * in_view(VERTEX);
}

shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "arena.gdshaderinc"
// The wall of light a cycle leaves behind.
uniform float reach = 90.0;
varying vec3 at;
varying vec2 q;  // metres behind the cycle, height 0..1
varying flat vec3 tint;
void vertex() {
	q = vec2(mix(INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y, VERTEX.x), VERTEX.y);
	tint = COLOR.rgb;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
}
void fragment() {
	if (gone(at)) discard;
	float px = max(fwidth(q.y), 1e-4);
	float rim = smoothstep(0.95 - px, 0.95 + px, q.y) + 0.35 * exp(-(1.0 - q.y) * 9.0);
	float pulse = 0.8 + 0.5 * exp(-abs(q.x - 60.0 * fract(a_phase * 0.35)) * 0.35);
	float c = (0.10 + 0.12 * q.y + 0.9 * rim) * pulse;
	c *= smoothstep(reach, reach * 0.55, q.x) * smoothstep(0.0, 0.6, q.x);
	c *= smoothstep(1.2, 5.0, length(at));  // never a curtain in one's face
	float away = length(at.xz);
	c *= exp(-away * away / 9000.0);
	float f = share_of(at, 0.6);
	ALBEDO = (tint + 0.35 * rim) * c * f * f * 0.75 * in_view(VERTEX);
}

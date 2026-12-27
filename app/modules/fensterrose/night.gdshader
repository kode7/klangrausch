shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "hall.gdshaderinc"
// What is outside: night, a little lighter behind each window.
uniform float turn = 0.0;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre; }
void fragment() {
	if (gone(at)) discard;
	vec3 d = normalize(at);
	d.xz = rot(turn) * d.xz;
	float a = atan(d.x, -d.z), w = abs(fract(a / TAU * 6.0 + 0.5) - 0.5) * 2.0, y = abs(d.y) - 0.18;
	float behind = bump(w * 1.1) * bump(y * 3.4) * mix(0.35, 1.0, smoothstep(-0.25, 0.02, d.y));
	float mist = noise3(d * 3.0 + vec3(0.0, 0.0, a_phase * 0.03));
	vec3 c = night * (0.8 + 2.0 * behind * (0.6 + 0.6 * mist) * (0.7 + 0.4 * a_calm)) + tint(mod(floor(a / TAU * 6.0 + 0.5) + 6.0, 6.0) * 0.09 + 0.3) * behind * 0.30 * (0.5 + mist) * (0.6 + 0.6 * full);
	c = attuned(c * (1.0 - 0.4 * hush), 0.05);
	ALBEDO = display(c * share_of(at, glowing(c)));
}

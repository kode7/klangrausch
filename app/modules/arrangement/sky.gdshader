shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://shaders/common.gdshaderinc"
#include "tape.gdshaderinc"
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	if (gone(WHERE)) discard;
	vec3 d = normalize(at);
	vec3 c = night * 1.4 + mix(ca, cc, d.x * 0.5 + 0.5) * 0.10 * exp(-length(d.xy) * 5.0) * step(d.z, 0.0) * (0.6 + 0.6 * a_calm + 1.5 * hush);
	c = attuned(c, 0.05);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

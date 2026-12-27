shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "arena.gdshaderinc"
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre; }
void fragment() {
	if (gone(at)) discard;
	vec3 d = normalize(at);
	vec4 light = d.y > -0.02 ? sunlight(d) : vec4(0.0);
	vec3 c = haze(d) * (1.0 - light.a) + light.rgb;
	vec2 sp = vec2((atan(d.x, d.z) - atan(sun.x, sun.y)) * 46.0, d.y * 60.0);
	// Stars sway from side to side with the beat, and half of them flare up on each.
	sp.x += 0.7 * (dance.x - dance.y);
	float star = hash2(floor(sp) + 300.0), flare = fract(star * 9973.0) < 0.5 ? dance.x : dance.y;
	c += vec3(0.6, 0.75, 1.0) * step(0.988, star) * smoothstep(0.22 + 0.20 * flare, 0.0, length(fract(sp) - 0.5)) * smoothstep(0.12, 0.5, d.y) * (1.0 - light.a) * (0.45 + 0.6 * flare) * (1.0 + 2.0 * lit_by_hand(d, 7.0));
	float f = share_of(at, glowing(c));
	ALBEDO = c * f * f * in_view(VERTEX);
}

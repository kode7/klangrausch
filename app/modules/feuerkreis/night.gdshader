shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "fire.gdshaderinc"
// Smoke high above, lit from below.
uniform float stream = 0.0;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre; }
void fragment() {
	if (gone(at)) discard;
	vec3 d = normalize(at);
	float y = abs(d.y);
	vec2 q = d.xz / (y + 0.30);
	float c = cloudy(vec3(q * 0.16, stream * 0.05)) * 0.65 + cloudy(vec3(q * 0.37 + 0.4, stream * 0.10)) * 0.35;
	vec3 sum = mix(salt[1], salt[0], 0.45) * smoothstep(0.40, 0.75, c) * smoothstep(0.02, 0.5, y) * (0.12 + 0.16 * power + 0.08 * inside);
	sum += salt[1] * 0.08 * exp(-y * 9.0);
	if (d.y < 0.0) sum *= 0.12;
	sum = attuned(sum * (1.0 - 0.4 * hush), 0.05);
	ALBEDO = display(sum * share_of(at, glowing(sum)));
}

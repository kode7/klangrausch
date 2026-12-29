shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "threads.gdshaderinc"
#include "frame.gdshaderinc"
// The pane under the feet. It is only seen where it mirrors the sky and where rings run across it.
varying vec3 here;
void vertex() { here = VERTEX; }
void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz, v = normalize(here - eye);
	float r = length(here.xz), glint = pow(1.0 - clamp(-v.y, 0.0, 1.0), 4.0);
	vec3 c = max(neon(hue + 0.5) - 0.075, 0.0) * (0.012 + 0.22 * glint) * (0.4 + 0.6 * day(vec3(v.x, abs(v.y), v.z)));
	c += neon(hue + 0.15 + 0.25 * r) * arriving(here.xz, 0.09) * 0.50;
	for (int i = 0; i < 6; i++) {  // the glow right under a foot
		float l = length(here.xz - steps[i].xy);
		if (steps[i].w > 0.0) c += neon(hue + 0.15) * steps[i].w * exp(-steps[i].z * 2.2 - l * l * 22.0) * smoothstep(0.0, 0.08, steps[i].z) * 0.30;
	}
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

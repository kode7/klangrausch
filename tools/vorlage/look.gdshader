shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
// Veils of light on five shells around the viewer. The shells give it depth in the headset.
uniform float clock = 0.0;
uniform float breath = 0.0;
varying vec3 at;

void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre; }

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
	vec3 ray = normalize(at - eye);
	float hand = lit_by_hand(ray, 9.0);
	ray = ray * grab;  // as the hands have turned it
	eye = eye * grab;
	float b = dot(eye, ray), e2 = dot(eye, eye);
	vec3 sum = vec3(0.0);
	for (float i = 0.0; i < 5.0; i++) {
		float r = 2.0 * exp2(i * 0.6);
		vec3 p = (eye + ray * (-b + sqrt(max(b * b - e2 + r * r, 0.0)))) / r;
		float n = noise3(p * 2.6 + vec3(i * 7.0, clock * 0.11, a_phase * 0.05));
		n += 0.45 * noise3(p * 6.0 - vec3(clock * 0.09, i * 3.0, 0.0));
		float line = exp(-pow((n - 0.72) * (15.0 - 5.0 * breath), 2.0));
		sum += pal(i * 0.13 + n * 0.5 + clock * 0.015) * line * (0.35 + 0.65 * breath + 0.5 * spec_calm(i * 0.18)) / (1.0 + i * 0.35);
	}
	sum *= 1.0 + 1.5 * hand;
	ALBEDO = display(attuned(sum / (1.0 + sum * 0.5)) * share_of(WHERE, glowing(sum)));
}

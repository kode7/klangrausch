shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
#include "res://shaders/common.gdshaderinc"
#include "tape.gdshaderinc"
varying vec2 p;
varying vec3 at;

void vertex() { p = VERTEX.xz; at = VERTEX; }

// The plate of glass one dances on. It rests, whatever runs along below it.
void fragment() {
	if (gone(WHERE)) discard;
	float d = rounded(p, vec2(1.28, 1.20), 0.16), px = max(fwidth(p.x), 0.0005);
	if (d > 0.02) discard;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz;
	vec3 v = normalize(at - eye);
	float graze = pow(1.0 - abs(v.y), 3.0);
	float rim = inside(abs(d + 0.012) - 0.006, px), second = inside(abs(d + 0.050) - 0.0020, px) * min(0.004 / px, 1.0);
	vec2 g = abs(fract(p * 8.0) - 0.5);
	float dots = inside(length(fract(p * 8.0) - 0.5) - 0.045, px * 8.0);
	float trod = 0.0;
	for (int i = 0; i < 6; i++) if (steps[i].w > 0.0) {
		float l = length(p - steps[i].xy), t = steps[i].z;
		trod += steps[i].w * (bump(l / 0.17) * exp(-t * 2.0) * 0.8 + bump((l - 1.5 * t) / 0.08) * exp(-t * 2.2));
	}
	trod += joy * bump((length(p) - 2.0 * throb) / 0.12) * exp(-throb * 2.0) * 0.7;
	vec3 c = head * (rim * 0.85 + second * 0.35 + dots * 0.10) + cc * graze * 0.05;
	c += mix(head, ca, 0.35) * trod * (0.30 + 0.8 * dots + 0.10 * smoothstep(0.42, 0.5, max(g.x, g.y)));
	c = attuned(c, 0.05);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

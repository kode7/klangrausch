shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_premul_alpha;
#include "res://shaders/common.gdshaderinc"
#include "ice.gdshaderinc"
// Straight rods of clear ice with six sides. One looks through them, only their edges catch light.
varying vec3 at;
varying vec3 nn;
varying float t;
varying flat float tone;

void vertex() {
	int i = int(UV.x + 0.5);
	tone = ways[i].w;
	t = VERTEX.y;
	VERTEX = stalk(i, t) + vec3(VERTEX.x, 0.0, VERTEX.z) * (0.014 + 0.007 * feet[i].z) * (1.0 - 0.45 * t);
	nn = NORMAL;
	at = VERTEX;
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz;
	vec3 v = at - eye;
	float far = length(v);
	v /= max(far, 0.001);
	vec3 n = normalize(nn);
	if (dot(n, v) > 0.0) n = -n;
	// Its tone climbs up the stalk as light.
	float climbs = bump((fract(t * 0.8 - clock * 0.35 + tone * 5.0) - 0.5) * 5.0), loud = spec_calm(0.03 + 0.90 * tone), dense;
	vec3 c = clear_ice(n, v, (0.60 * climbs * loud + 0.06 * loud) * (1.0 - 0.7 * hush), 0.03, dense);
	c += ice * lit_by_hand(normalize((MODEL_MATRIX * vec4(at, 1.0)).xyz - a_centre), 26.0) * 0.45;
	c = mix(c, around(vec3(v.x, 0.04, v.z)), smoothstep(8.0, 40.0, far) * 0.5);
	c = attuned(c, 0.06);
	float s = share_of(WHERE, glowing(c)), near = smoothstep(0.35, 0.9, far) * smoothstep(0.0, 0.02, t);
	ALBEDO = display(c * s) * near * 0.75;
	ALPHA = dense * 0.75 * near * s;
}

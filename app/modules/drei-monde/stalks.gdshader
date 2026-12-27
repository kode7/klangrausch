shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "ice.gdshaderinc"
varying vec3 at;
varying vec3 nn;
varying float t;
varying flat float tone;

void vertex() {
	int i = int(UV.x + 0.5);
	tone = ways[i].w;
	float wide = 0.011 + 0.006 * feet[i].z;
	if (UV.y < 0.5) {
		t = VERTEX.y;
		vec3 way = normalize(stalk(i, t + 0.02) - stalk(i, t - 0.02));
		VERTEX = stalk(i, t) + vec3(VERTEX.x, 0.0, VERTEX.z) * wide * (1.25 - 0.75 * t) * (CUSTOM0.x > 1.5 ? 1.5 : 1.0) * (1.0 + 2.2 * smoothstep(0.05, 0.0, t));
		nn = normalize(NORMAL - way * dot(NORMAL, way));
	} else {
		t = CUSTOM0.z;
		float long = (0.05 + 0.10 * hash1(t * 9.0 + UV.x)) * feet[i].z * 0.45 * smoothstep(t * 0.55, t * 0.55 + 0.35, grown[i]);
		vec3 out_of = vec3(CUSTOM0.x, 0.55, CUSTOM0.y);
		VERTEX = stalk(i, t) + (CUSTOM0.w > 0.5 ? out_of * long : VERTEX * wide * 0.8);
		nn = NORMAL;
	}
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
	vec3 c = clear_ice(n, v, (0.75 * climbs * loud + 0.08 * loud) * (1.0 - 0.7 * hush), 0.42, dense);
	c = mix(c, around(vec3(v.x, 0.04, v.z)), smoothstep(8.0, 40.0, far) * 0.5);
	c = attuned(c, 0.06);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

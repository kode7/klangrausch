shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "ice.gdshaderinc"
varying vec3 at;
varying vec3 nn;
varying float t;
varying flat float own;
varying flat float hot;

void vertex() {
	own = UV.x;
	t = UV.y;
	vec3 foot = vec3(CUSTOM0.x, 0.0, CUSTOM0.z);
	float r = CUSTOM0.w;
	// They stand low, breathe with the bass, and break out when the ring of a drop reaches them.
	float past = ring * 1.0 - r, out_of = smoothstep(0.0, 5.0, past) * open;
	float s = 0.42 + 0.30 * a_calm * (0.5 + own) + 0.16 * a_pad - 0.22 * hush + 1.05 * out_of * (0.6 + 0.8 * own);
	hot = bump((past - 4.0) / 7.0) * open;
	VERTEX = foot + (VERTEX - foot) * vec3(mix(0.8, 1.0, min(s, 1.0)), s, mix(0.8, 1.0, min(s, 1.0))) - vec3(0.0, 0.2, 0.0);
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
	// Clouds and cracks inside.
	float cloud = noise3(at * vec3(0.9, 0.35, 0.9) + v * 2.0 + own * 30.0), split = 1.0 - smoothstep(0.0, 0.05, abs(noise3(at * 0.7 + v * 3.0 + own * 50.0) - 0.5));
	n = normalize(n + (vec3(noise3(at * 1.7), noise3(at * 1.7 + 5.0), noise3(at * 1.7 + 9.0)) - 0.5) * 0.20);
	float dense;
	vec3 c = clear_ice(n, v, (0.05 + 0.40 * a_calm * smoothstep(0.7, 0.0, t) + 0.9 * hot) * (1.0 - 0.7 * hush), 0.22 + 0.45 * cloud * cloud, dense);
	c += ice * split * 0.16;
	c = mix(c, around(vec3(v.x, 0.03, v.z)), smoothstep(10.0, 80.0, far) * 0.80);
	c = mix(c, around(vec3(v.x, 0.03, v.z)), smoothstep(1.2, -0.2, at.y) * 0.25);
	c = attuned(c, 0.06);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

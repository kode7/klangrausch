shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "ice.gdshaderinc"
varying vec3 at;
varying vec3 nn;
varying float up;
varying flat float tone;
varying flat float size;
varying vec3 from_middle;

void vertex() {
	int i = int(UV.x + 0.5);
	vec4 b = heaps[i];
	float g = thick[i], own = UV.y;
	tone = b.w;
	size = b.z * (0.80 + 0.25 * g + 0.10 * shake * hash1(b.w * 9.0));
	vec3 way = CUSTOM0.xyz;
	// Each knob has its own share of the growth.
	float long = 0.24 + 0.36 * g * (0.55 + 0.9 * own), wide = 0.205 * (0.90 + 0.20 * own) * (0.92 + 0.16 * g);
	up = CUSTOM0.w;
	vec3 p = up < 0.0 ? way * 0.74 : way * (0.62 + long * up) + VERTEX * wide;
	up = max(up, 0.0);
	from_middle = p;
	float a = tone * 20.0;
	mat3 spin = mat3(vec3(cos(a), 0.0, -sin(a)), vec3(0.0, 1.0, 0.0), vec3(sin(a), 0.0, cos(a)));
	VERTEX = vec3(b.x, size * 0.42, b.y) + spin * p * size;
	nn = spin * NORMAL;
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
	float fine = smoothstep(7.0, 1.5, far);
	vec3 q = at / size * 9.0;
	n = normalize(n + (vec3(noise3(q), noise3(q + 7.0), noise3(q + 13.0)) - 0.5) * 0.30 * fine);
	// White crystal: light goes into it and comes out again elsewhere, warmer deep between the knobs.
	vec3 lit = vec3(dot(n, AT_A), dot(n, AT_B), dot(n, AT_C)) * 0.5 + 0.5;
	lit *= lit;
	float deep = smoothstep(0.72, 1.00, length(from_middle)), loud = spec_calm(0.02 + 0.5 * tone);
	vec3 white = (0.34 + mix(moon_a, vec3(1.0), 0.6) * lit.x * 0.50 + mix(moon_b, vec3(1.0), 0.4) * lit.y * 0.22 + mix(moon_c, vec3(1.0), 0.5) * lit.z * 0.16) * mix(ice, vec3(1.0), 0.6);
	vec3 c = white * mix(0.42, 1.0, deep) * mix(1.0, 0.75, hush);
	c += mix(glow, ice, 0.45) * (1.0 - deep) * (0.55 * loud + 0.25 * open) * (1.0 - 0.7 * hush);
	c += mix(ice, glow, 0.35) * up * up * loud * 0.12;
	float facing = clamp(-dot(n, v), 0.0, 1.0);
	c += around(reflect(v, n)) * (0.05 + 0.75 * pow(1.0 - facing, 3.0));
	vec3 r = reflect(v, n);
	c += moon_a * pow(max(dot(r, AT_A), 0.0), 60.0) * 0.55 + moon_b * pow(max(dot(r, AT_B), 0.0), 60.0) * 0.40 + moon_c * pow(max(dot(r, AT_C), 0.0), 60.0) * 0.4;
	c += step(0.985, hash3(floor(at / size * 26.0))) * fine * 0.35 * (0.5 + 0.5 * sin(clock * 3.0 + hash3(floor(at / size * 26.0)) * 900.0));
	c *= smoothstep(-0.05, 0.10, at.y) * 0.55 + 0.45;
	c += ice * lit_by_hand(normalize((MODEL_MATRIX * vec4(at, 1.0)).xyz - a_centre), 26.0) * 0.30;
	c = mix(c, around(vec3(v.x, 0.04, v.z)), smoothstep(8.0, 45.0, far) * 0.6);
	c = attuned(c, 0.06);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

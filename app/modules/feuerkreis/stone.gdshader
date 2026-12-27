shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "fire.gdshaderinc"
// Standing stones and the bowls in front of them, lit by the fires. Each stone has a crack in which
// embers glow as high as its tone is loud. COLOR: number of the stone (of 12), 1 for a bowl.
uniform float side = 1.0;
uniform float bowls[6];  // how high each fire burns
uniform float turn = 0.0;
varying vec3 at;
varying vec3 p;
varying vec3 normal;
varying flat vec4 who;
varying flat vec3 eye;
void vertex() {
	who = COLOR;
	normal = NORMAL;
	p = VERTEX;
	vec3 v = VERTEX;
	v.y *= side;
	v.xz = v.xz * rot(turn);
	VERTEX = v + vec3(0.0, ground, 0.0);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
	eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
}
void fragment() {
	if (gone(at)) discard;
	vec3 v = eye - at;
	v.y *= side;
	v.xz = rot(turn) * v.xz;
	vec3 out_of = dot(normal, v) < 0.0 ? -normal : normal;
	float rough = cloudy(p * 0.23), fine = cloudy(p * 0.9 + 0.3);
	vec3 n = normalize(out_of + 1.3 * (vec3(cloudy(p * 0.5), cloudy(p.yzx * 0.5 + 0.3), cloudy(p.zxy * 0.5 + 0.6)) - 0.5));
	vec3 light = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		float a = float(i) * TAU / 6.0;
		vec3 l = vec3(sin(a) * 5.4, 1.2 + 0.9 * bowls[i], -cos(a) * 5.4) - p;
		float far = dot(l, l);
		light += max(dot(n, l) / sqrt(far), 0.0) / (0.6 + far) * bowls[i] * mix(salt[2], fresh[2], smoothstep(-0.5, 0.5, risen - 1.0));
	}
	vec3 l = vec3(0.0, 1.0 + 2.0 * power, 0.0) - p;  // the ring as a whole
	light += max(dot(n, normalize(l)), 0.0) * 0.15 * (0.25 + 1.3 * power + inside) * mix(salt[2], fresh[2], smoothstep(-0.5, 0.5, risen - 1.0));
	vec3 c = vec3(0.30, 0.27, 0.27) * (0.35 + 0.9 * rough) * (0.6 + 0.8 * fine) * light * 2.0;
	if (who.g < 0.5) {
		float num = floor(who.r * 12.0 + 0.5), a = (num + 0.5) * TAU / 12.0;
		float across = p.x * cos(a) + p.z * sin(a) + (cloudy(vec3(0.2 + num * 0.13, p.y * 0.30, 0.5)) - 0.5) * 0.9;
		float tone = spec_calm(0.05 + 0.80 * abs(num < 5.5 ? num + 0.5 : 11.5 - num) / 6.0), tall = 0.4 + 3.2 * tone;
		float facing = smoothstep(0.35, 0.8, -dot(out_of, vec3(sin(a), 0.0, -cos(a)))), glow = smoothstep(tall + 0.25, tall - 0.5, p.y) * smoothstep(0.1, 0.5, p.y);
		float crack = smoothstep(0.045, 0.015, abs(across)) + 0.35 * exp(-abs(across) * 11.0);
		c += mix(salt[1], salt[2], crack * 0.7) * crack * facing * glow * (0.7 + 0.5 * fine) * (1.0 - 0.5 * hush);
	}
	c *= 1.0 + 1.2 * lit_by_hand(normalize(at), 9.0);
	if (side < 0.0) c *= mirror(at, eye);
	c = attuned(c, 0.05);
	ALBEDO = display(c * share_of(at, glowing(c)));
}

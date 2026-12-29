shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "fire.gdshaderinc"
// Black glass with embers in its cracks. Where one stands it is cool and quiet; every step sends a
// ring of small flames out to the fire.
uniform vec4 steps[6];
uniform float turn = 0.0;
uniform float stream = 0.0;
uniform vec4 whirls[6];
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre; }
void fragment() {
	if (gone(at)) discard;
	vec2 p = rot(turn) * at.xz;
	float r = length(p) + 1e-5;
	if (r > 52.0) discard;
	float px = max(fwidth(p.x), fwidth(p.y)), c = cloudy(vec3(p * 0.11, 0.2)), k = cloudy(vec3(p * 0.045, 0.7)), d = cloudy(vec3(p * 0.33, stream * 0.10));
	float vein = abs(c - 0.5) + 0.35 * abs(k - 0.5), crack = smoothstep(0.022 + px * 0.2, 0.004, vein) + 0.30 * exp(-vein * 38.0);
	float bed = bump((r - 2.75) / 0.55), out_there = smoothstep(3.0, 4.0, r) * smoothstep(17.0, 7.0, r);
	vec3 sum = mix(salt[1], salt[2], d) * crack * out_there * (0.18 + 0.75 * smoothstep(0.35, 0.65, d)) * (0.45 + 0.5 * a_calm) * (1.0 - 0.4 * hush);
	sum += mix(salt[1], salt[0], 0.35 + 0.3 * hush) * bed * (0.10 + 0.35 * d) * (0.5 + 0.6 * power);  // under the ring
	sum += salt[2] * 0.030 * smoothstep(9.0, 2.0, r) * (0.3 + 1.2 * power + inside);  // its light
	for (int i = 0; i < 6; i++) {  // and that of the whirls, which run over the glass
		float l = length(p - whirls[i].xz), low = exp(-whirls[i].y * 0.7);
		sum += (salt[2] * 0.10 / (0.35 + l * l) + mix(salt[0], salt[2], smoothstep(0.1, 0.4, l)) * 0.30 * exp(-l * l * 5.0) * (0.3 + 1.4 * d)) * whirls[i].w * 0.45 * low * (1.0 - 0.5 * hush);
	}
	float e = abs(r - 1.62), rim = smoothstep(0.012 + px, 0.012 - 0.3 * px, e) * min(1.0, 0.024 / px) + 0.25 * exp(-e * 15.0);
	sum += mix(salt[0], salt[2], 0.45) * rim * 0.42;
	if (r < 3.2) for (int i = 0; i < 6; i++) {
		float l = length(p - steps[i].xy), x = l - 0.14 - 2.4 * steps[i].z, tongue = cloudy(vec3(normalize(p - steps[i].xy + 1e-4) * 0.6, steps[i].z * 0.3 + 0.1 * float(i)));
		float s = steps[i].w * exp(-steps[i].z * 1.3) * smoothstep(0.02, 0.10, x + 0.10) * exp(-max(x + 0.05 + 0.5 * (tongue - 0.35), 0.0) * 9.0) * exp(-max(-x, 0.0) * 9.0);
		sum += mix(salt[0], salt[2], smoothstep(0.35, 0.65, tongue)) * s * 0.9 * smoothstep(2.9, 2.4, r);
	}
	sum *= 1.0 + 1.2 * lit_by_hand(normalize(at), 9.0);
	sum = attuned(sum, 0.05);
	ALBEDO = display(sum * share_of(at, glowing(sum)));
}

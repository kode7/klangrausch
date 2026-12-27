shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "hall.gdshaderinc"
// Black glass with a rose of its own. Its middle is the place where one stands and dances: there it
// is quiet, and every step sends a ring through it.
uniform vec4 steps[6];
uniform float turn = 0.0;
varying vec3 at;
varying vec2 p;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
	p = rot(turn) * at.xz;
}
void fragment() {
	if (gone(at)) discard;
	float r = length(p) + 1e-5, away = r / 9.0;
	if (away > 1.0) discard;
	vec2 q = p, push = vec2(0.0);
	float rings = 0.0;
	for (int i = 0; i < 6; i++) {
		vec2 v = p - steps[i].xy;
		float l = length(v) + 1e-4, x = (l - 0.12 - 2.6 * steps[i].z) / 0.16, s = steps[i].w * exp(-steps[i].z * 1.5) * bump(x);
		rings += s;
		push += v / l * s * 0.10;
	}
	q -= push;
	vec2 px2 = max(fwidth(p), vec2(1e-5));
	float px = max(px2.x, px2.y), hit = struck(r), tone = spec_calm(0.04 + 0.7 * away);
	vec4 c = grown_rose(q / 7.2, 0, flow * 0.45, px / 7.2, 0.5), b = grown_rose(q / 5.2, 3, flow * 0.35, px / 5.2, 0.7), d = grown_rose(q / 1.5, 2, flow * 0.30, px / 1.5, 1.2);
	float place = smoothstep(1.5, 1.42, r), out_there = (1.0 - place) * smoothstep(1.0, 0.55, away);
	vec3 sum = tint(0.45 * away + 0.02 * c.z + 0.2) * (1.1 * c.x + 0.24 * c.y) * out_there * (0.30 + 0.7 * tone + 1.0 * hit + rings);
	sum += tint(0.45 * away + 0.02 * b.z + 0.6) * (1.1 * b.x + 0.24 * b.y) * out_there * (0.30 + 0.7 * tone + 1.0 * hit + rings);
	sum += tint(0.25 * r + 0.55) * (1.0 * d.x + 0.26 * d.y) * place * (0.50 + 0.45 * full + 0.8 * hit + 1.2 * rings);
	// Coloured light falls in through the windows.
	float a = atan(p.x, -p.y) / TAU * 6.0, w = floor(a + 0.5), off = abs(a - w) * r;
	sum += tint(mod(w + 6.0, 6.0) * 0.09 + 0.3) * bump(off * 0.9) * smoothstep(1.6, 4.5, r) * smoothstep(8.6, 6.0, r) * (0.20 + 0.20 * full + 0.25 * hit) * (0.7 + 0.3 * c.y);
	float e = min(abs(r - 1.5), abs(r - 1.56)), rim = smoothstep(0.010 + px, 0.010 - 0.3 * px, e) * min(1.0, 0.02 / px) + 0.22 * exp(-e * 16.0);
	sum += tint(0.5) * rim * (0.38 + 0.25 * full + 0.7 * hit + 0.5 * rings) + tint(0.8) * rings * 0.28;
	sum *= (1.0 - 0.35 * hush) * (1.0 + 1.8 * lit_by_hand(normalize(at), 9.0));
	sum = attuned(sum, 0.05);
	ALBEDO = display(sum * share_of(at, glowing(sum)));
}

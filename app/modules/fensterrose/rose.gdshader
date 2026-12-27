shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "hall.gdshaderinc"
// One layer of a window. Five of them hang one in front of the other.
varying vec3 at;
varying vec2 p;
varying flat vec4 who;  // window (6 is the ceiling), layer, 1 for the mirror image, how much it is pulled
varying flat vec3 eye;
void vertex() {
	who = INSTANCE_CUSTOM;
	VERTEX.xy *= 1.06;
	p = VERTEX.xy;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
	eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
}
void fragment() {
	float r = length(p);
	if (r > 1.06 || gone(at)) discard;
	int k = int(who.y + 0.5);
	float px = max(fwidth(p.x), fwidth(p.y)) + 1e-5, layer = who.y / 4.0, away = abs(who.x < 3.5 ? who.x : 6.0 - who.x);
	float inside = k == 0 ? smoothstep(0.955, 0.945 - px, r) : smoothstep(1.0, 0.80, r);
	vec4 c = grown_rose(p, k, flow * (0.8 + 0.12 * who.y), px, 1.0 + 0.35 * who.y);
	// Deep tones in front, high ones behind the listener; and from the middle of a window outwards.
	float tone = spec_calm(clamp(0.05 + 0.13 * away + 0.40 * r * (1.0 - 0.5 * layer), 0.0, 0.95));
	float high = abs(at.y - ground), way = who.x > 5.5 ? WALL + TOP + WALL - length(at.xz) : WALL + high;
	float hit = struck(way), light = (0.42 + 0.95 * tone + 0.25 * joy + 0.9 * hit) * (0.85 + 0.40 * full + 0.12 * who.y);
	light *= 1.0 + 1.3 * lit_by_hand(normalize(at), 12.0) + 0.25 * who.w;
	vec3 col = tint(0.30 * r + 0.17 * who.y + 0.09 * who.x + 0.013 * c.z);
	vec3 sum = (col * (0.95 * c.x + 0.24 * c.y) + vec3(0.42) * c.x * c.x * (0.6 + hit)) * inside * light;
	if (k == 0) {
		// The back one carries the frame, the spokes and a breath of coloured glass.
		float e = min(abs(r - 1.0), abs(r - 0.955)), rim = smoothstep(0.005 + px, 0.005 - 0.3 * px, e) * min(1.0, 0.010 / px);
		float part = TAU / shapes[0].x, a = abs(mod(atan(p.y, p.x + 1e-6) + 0.5 * part, part) - 0.5 * part), s = r * sin(a);
		float spoke = smoothstep(0.003 + px, 0.003 - 0.3 * px, s) * min(1.0, 0.006 / px) * smoothstep(0.25, 0.5, r) * inside;
		sum += tint(0.09 * who.x + 0.5) * (rim * (0.7 + 0.6 * hit) + 0.35 * spoke + 0.10 * exp(-e * 30.0));
		sum += tint(0.23 * c.w + 0.09 * who.x + 0.11 * mod(c.z, 5.0)) * inside * (0.11 + 0.22 * tone * tone) * (0.4 + 0.6 * full) * (0.5 + 0.5 * hash1(mod(c.z, 37.0) + c.w * 7.0));
	}
	if (who.z > 0.5) sum *= mirror(at, eye);
	sum = attuned(sum, 0.05);
	float f = share_of(at, glowing(sum));
	ALBEDO = display(sum * f);
}

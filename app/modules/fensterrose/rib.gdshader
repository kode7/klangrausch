shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "hall.gdshaderinc"
// Pointed arches around the windows, and ribs from the columns between them to the ceiling.
// VERTEX: along, edge, number. The second half of them is the mirror image.
const float HALF = 30.0;
const float BASE = 3.75;  // half the width of an arch
varying vec3 at;
varying float edge;
varying float metres;  // of half the band
varying flat float flip;
varying flat vec3 eye;
vec3 rail(float x, float n) {
	float w = floor(n / 5.0), kind = n - w * 5.0;
	if (kind > 3.5) {  // from a column up and over to the ceiling
		float a = (w + 0.5) * TAU / 6.0, up = min(x / 0.45, 1.0) * 3.4, q = max(x - 0.45, 0.0) / 0.55 * TAU * 0.25;
		float r = mix(8.25, 3.62, 1.0 - cos(q)), h = up + (TOP - 3.4) * sin(q);
		return vec3(sin(a) * r, h, -cos(a) * r);
	}
	float side = kind < 1.5 ? -1.0 : 1.0, in_by = mod(kind, 2.0) * 0.16, c = 0.35 * BASE, y0 = 1.35;
	float top = acos(c / (BASE + c - in_by));
	vec2 v = x < 0.22 ? vec2(BASE - in_by, y0 * x / 0.22) : vec2(cos(top * (x - 0.22) / 0.78) * (BASE + c - in_by) - c, y0 + sin(top * (x - 0.22) / 0.78) * (BASE + c - in_by));
	v.x = max(v.x, 0.0) * side;
	float a = w * TAU / 6.0, r = WALL + 0.12;
	return vec3(sin(a) * r + cos(a) * v.x, v.y, -cos(a) * r + sin(a) * v.x);
}
void vertex() {
	flip = step(HALF - 0.5, VERTEX.z);
	float n = VERTEX.z - flip * HALF, x = VERTEX.x;
	vec3 here = rail(x, n), next = rail(min(x + 0.004, 1.0), n), last = rail(max(x - 0.004, 0.0), n);
	vec3 up = vec3(1.0, 1.0 - 2.0 * flip, 1.0);
	mat3 m = mat3(MODEL_MATRIX);
	vec3 along = m * ((next - last) * up);
	at = (MODEL_MATRIX * vec4(here * up, 1.0)).xyz - a_centre;
	eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
	vec3 side = normalize(cross(along, INV_VIEW_MATRIX[3].xyz - a_centre - at) + 1e-6);
	metres = 0.13;
	edge = VERTEX.y;
	at += side * edge * metres;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at + a_centre, 1.0)).xyz;
}
void fragment() {
	if (gone(at)) discard;
	float d = abs(edge) * metres, px = fwidth(edge) * metres + 1e-5;
	float high = abs(at.y - ground), hit = struck(WALL + high + max(8.0 - length(at.xz), 0.0) * step(3.4, high));
	float line = smoothstep(0.014 + px, 0.014 - 0.3 * px, d) * min(1.0, 0.028 / px), glow = exp(-d * 26.0) * (1.0 - abs(edge));
	vec3 c = tint(0.55 + 0.04 * high) * (0.75 * line + 0.20 * glow) * (0.45 + 0.20 * a_calm + 1.0 * hit) * (1.0 + 1.5 * lit_by_hand(normalize(at), 12.0));
	c += 0.25 * line * hit;
	if (flip > 0.5) c *= mirror(at, eye);
	c = attuned(c * (1.0 - 0.45 * hush), 0.05);
	ALBEDO = display(c * share_of(at, glowing(c)));
}

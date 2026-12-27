shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "arena_rays.gdshaderinc"
// Hills beside the street, all planes and edges. Their corners are moved here, see peak().
varying vec3 at;
varying vec2 w;
varying float up;
void vertex() {
	vec2 lot = floor(UV / 8.0) + 4.0;
	bool some = texelFetch(land, ivec2(lot), 0).r > 0.01;
	up = some ? risen(VERTEX.xz) : 0.0;
	w = VERTEX.xz * CELL;
	VERTEX = some ? vec3(w.x, up, w.y) : vec3(0.0, -90.0, 0.0);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
}
void fragment() {
	float share = share_of(at, 0.0);
	if (mix_side != 0.0 && share < 0.6) discard;
	vec3 d = normalize(at), n = normalize(cross(dFdx(at), dFdy(at)));
	n = dot(n, at) > 0.0 ? -n : n;
	vec2 px = fwidth(w);
	float away = length(at.xz), far = length(w - rider);
	float mine = hand_wave(at) + 0.9 * chosen(w).y + front(far) + merry(far);
	vec3 c = slope(w, up, n, sun, max(max(px.x, px.y), 1e-4), mine);
	c = mix(c, haze(d), 1.0 - exp(-away * away / 11000.0));
	ALBEDO = c * share * in_view(VERTEX);
}

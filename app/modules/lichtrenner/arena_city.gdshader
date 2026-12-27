shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "arena_rays.gdshaderinc"
// Blocks of black glass with lit edges. Each listens to one part of the spectrum and
// stacks up rows of light like a level meter.
varying vec3 at;
varying vec2 p;  // on the face, metres from its middle
varying flat vec2 half_size;
varying flat vec4 info;  // height, chance, band, 1 for the mirror image
varying float up;
varying vec3 facing;
varying flat float top;
void vertex() {
	info = INSTANCE_CUSTOM;
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	float grow = hop(info) * stand(length(MODEL_MATRIX[3].xz - a_centre.xz));
	size.y *= grow;
	info.x *= grow;
	vec3 v = VERTEX * size, n = abs(NORMAL);
	top = step(0.5, n.y);
	facing = normalize(mat3(MODEL_MATRIX) * (NORMAL / size));
	p = n.y > 0.5 ? v.xz : (n.x > 0.5 ? v.zy : v.xy);
	half_size = (n.y > 0.5 ? size.xz : (n.x > 0.5 ? size.zy : size.xy)) * 0.5;
	up = v.y + size.y * 0.5;
	VERTEX.y = (VERTEX.y + 0.5) * grow - 0.5;  // it stays on the ground
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
}
void fragment() {
	float share = share_of(at, 0.0);
	if (mix_side != 0.0 && share < 0.6) discard;  // solid: it crumbles
	float px = max(length(dFdx(p)), length(dFdy(p)));
	vec3 d = normalize(at);
	vec2 w = (inward * vec4(at + a_centre, 1.0)).xz;
	float mine = hand_wave(info.w > 0.5 ? vec3(at.x, -3.2 - at.y, at.z) : at) + 0.9 * chosen(w).y + front(length(w - rider)) + merry(length(w - rider));
	vec3 c = facade(p, half_size, up, top, info, px, mine);
	// Faint sheen of the sky on the glass.
	float away = length(at.xz);
	if (rays && info.w < 0.5 && away < 130.0) {
		vec3 eye = normalize(at - ((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre)), n = normalize(facing);
		c += mirrored(at, eye, n, false) * (0.12 + 0.80 * pow(1.0 - clamp(-dot(eye, n), 0.0, 1.0), 3.0));
	} else {
		c += haze(vec3(d.x, 0.1, d.z)) * 0.07 * (1.0 + top);
	}
	c = mix(c, haze(d), 1.0 - exp(-away * away / 9000.0));
	ALBEDO = c * share * in_view(VERTEX);
}

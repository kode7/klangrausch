shader_type spatial;
render_mode unshaded, blend_premul_alpha, cull_disabled, depth_draw_never, shadows_disabled;
#include "arena_rays.gdshaderinc"
// Polished black ground. What stands on it is drawn a second time upside down below,
// and shows through where one looks along the floor.
varying vec3 at;
varying vec2 w;
void vertex() {
	w = VERTEX.xz;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
}
void fragment() {
	float share = share_of(at, 0.3);
	if (share <= 0.0) discard;
	vec2 px = max(fwidth(w), 1e-4);
	float away = length(at.xz);
	vec3 lines = street_lines(w, px, rider, ring) * (1.0 + 2.0 * hand_wave(at)) + MINE * chosen(w).x * 0.7, c = lines;
	vec3 eye = normalize(at - ((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre));
	float graze = pow(max(1.0 - abs(eye.y), 0.0), 5.0);
	// The ground is not quite even: it draws the sun out into streaks.
	float uneven = (noise2(w * vec2(0.22, 1.1) + a_phase * 0.05) - 0.5) / (1.0 + 1.5 * px.y) + (noise2(w * vec2(0.6, 3.4) + 7.0) - 0.5) / (1.0 + 5.0 * px.y);
	c += sunlight(normalize(vec3(eye.x, abs(-eye.y + 0.10 * uneven), eye.z))).rgb * (0.05 + 0.45 * graze);
	if (rays) {
		// Wet, polished ground: slight swells bend the mirror image.
		float swell = 0.006 / (1.0 + away * 0.12);
		vec2 k = w * 0.9;
		vec3 n = normalize(vec3((noise2(k + 0.4) - noise2(k - 0.4)) * swell, 1.0, (noise2(k.yx + 9.4) - noise2(k.yx + 8.6)) * swell));
		c = lines + (away < 170.0 ? mirrored(at, eye, n, false) : vec3(0.0)) * (0.16 + 0.70 * pow(max(1.0 - abs(eye.y), 0.0), 4.0));
	}
	float cover = rays ? 1.0 : mix(0.90, 0.52, graze), fog = 1.0 - exp(-away * away / 9000.0);
	c = mix(c, haze(vec3(eye.x, 0.0, eye.z)), fog);
	ALBEDO = c * share * share * in_view(VERTEX);
	ALPHA = mix(cover, 1.0, fog) * min(share, 1.0);
}

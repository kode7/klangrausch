shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
uniform sampler2D pos_tex : filter_nearest, repeat_disable;
uniform sampler2D look_tex : filter_nearest, repeat_disable;
uniform float gain = 1.0;
uniform float pitch = 0.5;  // smoothed over seconds: it tints everything at once
uniform float air = 0.0;  // how much of the sand a drop has whirled up
uniform float lift = 0.0;  // and how many metres on average: it keeps the colour of the layer it comes from
uniform float start = 0.0;  // which colours it began with
uniform float dance = 0.0;  // how far the second figure has stepped out
instance uniform int chunk = 0;
varying flat vec3 tint;
void vertex() {
	int id = VERTEX_ID + chunk * 1048576;
	ivec2 at = ivec2(id & 4095, id >> 12);
	vec4 p = texelFetch(pos_tex, at, 0), k = texelFetch(look_tex, at, 0);
	VERTEX = p.xyz;
	float d = length((MODELVIEW_MATRIX * vec4(p.xyz, 1.0)).xyz - EYE_OFFSET);
	float px = 0.0028 * PROJECTION_MATRIX[1][1] * 0.5 * VIEWPORT_SIZE.y / max(d, 0.1);
	float dot_px = clamp(px * 2.0, 2.0, 7.0);
	POINT_SIZE = dot_px;
	float r = length(p.xyz), deep = smoothstep(2.2, 7.2, r + lift);
	// Brass in front, sinking into blue and violet; low notes warm the picture, high ones cool it.
	float slow = a_phase * 0.02 + pitch * 0.5 + start;
	vec3 near = mix(vec3(1.0, 0.50, 0.10), vec3(1.0, 0.20, 0.38), 0.5 + 0.5 * sin(TAU * slow));
	vec3 middle = mix(vec3(0.95, 0.20, 0.55), vec3(0.15, 0.80, 0.85), 0.5 + 0.5 * sin(TAU * slow + 1.3));
	vec3 far = mix(vec3(0.18, 0.20, 1.0), vec3(0.50, 0.12, 0.95), 0.5 + 0.5 * sin(TAU * slow + 2.6));
	vec3 c = deep < 0.5 ? mix(near, middle, smoothstep(0.1, 0.5, deep)) : mix(middle, far, smoothstep(0.5, 0.95, deep));
	c = mix(c, mix(vec3(0.05, 0.55, 1.0), vec3(0.65, 0.15, 1.0), deep), float(id & 1) * dance);
	// Turquoise and brass no brighter than pink and blue, or some beginnings would flicker more than others.
	c *= min(0.40 / dot(c, vec3(0.2126, 0.7152, 0.0722)), 1.0);
	float touched = floor(k.w) / 15.0, heat = fract(k.w) / 0.95;
	// Resting sand shines, sand in flight is dim, so the figure stands out. Only what a drop whirls
	// up takes its light along.
	c = mix(c, c * mix(0.16, 0.36, air), smoothstep(0.04, 0.55, heat));
	// What a hand has touched glows in a green that nothing else here has, but no brighter than the
	// rest: hands that dance would make it flash.
	c = mix(c, vec3(0.05, 0.46, 0.20), 0.8 * smoothstep(0.0, 0.8, touched));
	float hot = 0.55 + 0.9 * hash1(float(id % 65521));
	tint = c * hot * smoothstep(0.0, 0.7, p.w) * smoothstep(0.5, 1.3, d) * min(px * px / (dot_px * dot_px), 0.5)
		* gain * (0.9 + 0.42 * a_calm);
	if (mix_side != 0.0) {
		float f = share_of(p.xyz, 0.4);
		tint *= f * f;
		if (f <= 0.0) VERTEX = vec3(0.0, -1e5, 0.0);
	}
}
void fragment() {
	vec2 q = POINT_COORD * 2.0 - 1.0;
	ALBEDO = tint * max(1.0 - dot(q, q), 0.0) * 2.0;
}

shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
// Far behind everything: the deep, and a little daylight that falls through the surface.
uniform vec3 tone_a = vec3(0.1, 0.6, 1.0);
uniform vec3 tone_b = vec3(0.9, 0.2, 0.8);
uniform float clock = 0.0;
uniform vec4 glows[2];  // the light of a drop: where it began, and seconds since then
const float GLOW = 8.0;  // as in main.gd
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre; }
void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
	vec3 d = normalize(at - eye) * grab;
	const vec3 SUN = vec3(0.196, 0.942, -0.275);
	float up = dot(d, SUN);
	vec3 across = normalize(d - SUN * up + vec3(1e-4));
	// Shafts fan out from the light. They depend only on the way around it, so there is no seam.
	float shaft = noise3(across * 5.0 + vec3(0.0, clock * 0.10, 0.0)) * noise3(across * 13.0 - vec3(clock * 0.07, 0.0, 0.0));
	shaft = smoothstep(0.22, 0.62, shaft) * smoothstep(-0.35, 0.75, up) * (1.0 - smoothstep(0.90, 1.0, up));
	float glow = pow(max(up, 0.0), 5.0);
	vec3 deep = mix(tone_a, vec3(0.05, 0.12, 0.6), 0.6);
	float cloud = noise3(d * 2.2 + vec3(0.0, clock * 0.03, 0.0));
	vec3 c = deep * (0.15 + 0.13 * smoothstep(-0.7, 0.9, up) + 0.08 * cloud);
	c += mix(deep, tone_a, 0.5) * (shaft * 0.30 + glow * 0.35) * (0.8 + 0.3 * a_calm);
	c += tone_b * 0.05 * smoothstep(0.2, -0.9, up) * cloud;
	for (int i = 0; i < 2; i++) {
		vec4 g = glows[i];
		if (g.w >= GLOW) continue;
		// A soft front, and a long trail in which the light plays as on the bottom of a pool.
		float x = acos(clamp(dot(grab * d, g.xyz), -1.0, 1.0)) - 3.14159 * g.w / GLOW;
		float there = smoothstep(0.5, 0.0, x) * smoothstep(-1.3, 0.0, x) * smoothstep(0.0, 1.0, g.w) * smoothstep(GLOW, GLOW * 0.4, g.w);
		vec3 q = d * 9.0 + 0.9 * noise3(d * 5.0 + clock * 0.3);
		float net = 1.0 - abs(noise3(q + clock * 0.25) - noise3(q * 1.3 + 17.0 - clock * 0.2));
		c += tone_a * there * (0.09 + 0.26 * pow(net, 9.0));
	}
	c += deep * 0.45 * lit_by_hand(grab * d, 14.0);
	c += (hash2(FRAGCOORD.xy) - 0.5) / 160.0;  // hides the steps in the dark gradient
	ALBEDO = display(max(c, vec3(0.0)) * share_of(WHERE, glowing(c)));
}

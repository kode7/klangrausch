shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
#include "common.gdshaderinc"
// The drop from the logo (tools/icon.py): a neon outline with a level meter inside.
uniform float light = 0.0;
uniform float t = 0.0;
void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * 1.25;
	const vec2 MID = vec2(0.0, 0.12);
	const float R = 0.40, TIP = -0.72;
	// A circle and the two tangents that meet above it.
	float h = MID.y - TIP, s = R / h, c = sqrt(1.0 - s * s);
	vec2 v = vec2(abs(p.x), p.y - TIP);
	float along = dot(v, vec2(s, c)), side = dot(v, vec2(c, -s));
	float d = along < h * c ? (along < 0.0 ? length(v) : side) : length(p - MID) - R;
	float px = max(fwidth(d), 0.002);
	float line = smoothstep(0.022 + px, 0.022 - px, abs(d)) + 0.55 * exp(-abs(d) * 14.0);
	for (int i = -2; i < 3; i++) {
		float x = float(i), high = (0.27 - 0.045 * x * x) * (0.55 + 0.45 * sin(t * 3.1 + x * 1.7));
		vec2 b = vec2(p.x - x * 0.125, max(abs(p.y - MID.y - 0.01) - high, 0.0));
		line += (smoothstep(0.022 + px, 0.022 - px, length(b)) + 0.25 * exp(-length(b) * 18.0)) * 0.8;
	}
	vec3 tint = mix(vec3(0.05, 0.80, 1.0), vec3(1.0, 0.12, 0.55), smoothstep(-0.45, 0.45, p.x + 0.3 * (p.y - MID.y)));
	float edge = smoothstep(1.25, 0.95, max(abs(p.x), abs(p.y)));
	ALBEDO = display(mix(tint, vec3(1.0), 0.35 * min(line, 1.0)) * line * light * edge);
}

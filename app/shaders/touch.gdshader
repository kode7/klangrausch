shader_type spatial;
render_mode unshaded, blend_add, depth_test_disabled, shadows_disabled, fog_disabled, cull_disabled;
// A light on a bare hand, always turned to the eye, with a ring that closes as `fill` grows.
uniform vec3 color : source_color = vec3(1.0);
uniform float glow = 1.0;
uniform float fill = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0 + 0.0001;  // the angle of nothing is not defined
	float r = length(q), turn = atan(q.x, -q.y) / 6.28318 + 0.5;
	float wide = fwidth(r) + 0.02;
	float ring = smoothstep(0.05 + wide, 0.05, abs(r - 0.72)) * step(1.0 - fill, 1.0 - turn) * step(0.001, fill);
	float core = exp(-r * r * 26.0) + 0.25 * exp(-r * r * 7.0) * smoothstep(1.0, 0.7, r);
	ALBEDO = (mix(color, vec3(1.0), 0.6 * exp(-r * r * 60.0)) * core + color * (ring + 0.12 * step(0.001, fill) * smoothstep(0.05 + wide, 0.05, abs(r - 0.72)))) * glow;
}

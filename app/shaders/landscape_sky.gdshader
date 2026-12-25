shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "common.gdshaderinc"
varying vec3 dir;
void vertex() { dir = VERTEX; }
void fragment() {
	if (gone(WHERE)) discard;
	vec3 d = normalize(dir);
	vec3 fog = mix(vec3(0.02, 0.0, 0.06), vec3(0.45, 0.08, 0.35), 0.4 + 0.3 * a_bass);
	vec3 c = mix(fog, vec3(0.01, 0.005, 0.05), smoothstep(-0.02, 0.45, d.y));
	vec3 s = normalize(vec3(0.0, 0.17, -1.0));
	float r = acos(clamp(dot(d, s), -1.0, 1.0)) / (0.24 + 0.05 * a_beat);
	float y = (d.y - s.y) / 0.24;
	float bars = smoothstep(-0.1, 0.1, sin(y * 24.0 + a_phase) + 0.9 + y * 1.6);
	c = mix(c, mix(vec3(1.0, 0.12, 0.45), vec3(1.0, 0.75, 0.2), y * 0.5 + 0.5), smoothstep(1.0, 0.97, r) * bars);
	c += vec3(0.8, 0.15, 0.5) * exp(-max(r - 1.0, 0.0) * 3.0) * 0.25 * (0.5 + a_bass);
	vec2 sp = vec2(atan(d.x, d.z) * 40.0, d.y * 60.0);
	c += vec3(step(0.985, hash2(floor(sp)))) * smoothstep(0.4, 0.0, length(fract(sp) - 0.5)) * smoothstep(0.2, 0.6, d.y) * (0.4 + a_treb);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

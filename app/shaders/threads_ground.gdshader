shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "threads.gdshaderinc"
void fragment() {
	if (gone(WHERE)) discard;
	vec3 d = normalize(WHERE);
	// Always the complement of the threads in front of it.
	float wide = 0.5 + 0.5 * sin(d.x * 1.7 + 1.0) * cos(d.y * 1.9 - d.z * 1.3 + a_phase * 0.05);
	vec3 tone = mix(neon(hue + 0.42), neon(hue + 0.62), wide);
	vec3 night = tone * (0.035 + 0.085 * wide * wide) * (0.6 + 0.4 * a_calm);
	vec3 noon = mix(tone, vec3(1.0), 0.34) * (0.60 + 0.18 * wide);
	vec3 c = mix(night, noon, day(d));
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

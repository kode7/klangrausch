shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "threads.gdshaderinc"
void fragment() {
	if (gone(WHERE)) discard;
	vec3 d = normalize(WHERE);
	// Always the complement of the threads in front of it, and dark enough for them to shine.
	float wide = 0.5 + 0.5 * sin(d.x * 1.7 + 1.0) * cos(d.y * 1.9 - d.z * 1.3 + a_phase * 0.05);
	vec3 tone = mix(neon(hue + 0.42), neon(hue + 0.62), wide);
	vec3 night = tone * (0.035 + 0.085 * wide * wide) * (0.6 + 0.4 * a_calm);
	float low = exp(-abs(d.y + 0.05) * 2.6), cloud = noise3(d * 2.1 + vec3(0.0, a_phase * 0.03, 4.0));
	vec3 pure = tone - 0.075;
	pure *= min(0.45 / sqrt(dot(pure * pure, vec3(0.2126, 0.7152, 0.0722))), 1.3);  // green and yellow would be day indeed
	vec3 noon = pure * (0.18 + 0.32 * low + 0.30 * cloud * cloud) * (0.85 + 0.25 * a_calm);
	vec3 c = mix(night, noon, day(d)) + (neon(hue + 0.5) - 0.075) * dawn(d) * 0.22;
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

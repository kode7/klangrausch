shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
uniform sampler2D pos_tex : filter_nearest, repeat_disable;
uniform sampler2D look_tex : filter_nearest, repeat_disable;
uniform float gain = 1.0;
uniform float dance = 0.0;  // the listener moves along
uniform vec4 core;  // where the gas gathers before a drop, and how much of it is there
instance uniform int chunk = 0;
varying flat vec3 tint;
// Three curated colour pairs, cross-faded over minutes. No muddy greens.
vec3 trio(vec3 a, vec3 b, vec3 c, float t) {
	t = fract(t) * 3.0;
	return t < 1.0 ? mix(a, b, smoothstep(0.6, 1.0, t)) : (t < 2.0 ? mix(b, c, smoothstep(1.6, 2.0, t)) : mix(c, a, smoothstep(2.6, 3.0, t)));
}
void vertex() {
	int id = VERTEX_ID + chunk * 1048576;
	ivec2 at = ivec2(id & 4095, id >> 12);
	vec4 p = texelFetch(pos_tex, at, 0), k = texelFetch(look_tex, at, 0);
	VERTEX = p.xyz;
	float d = length((MODELVIEW_MATRIX * vec4(p.xyz, 1.0)).xyz - EYE_OFFSET);
	float px = 0.0045 * PROJECTION_MATRIX[1][1] * 0.5 * VIEWPORT_SIZE.y / max(d, 0.1);
	// Never below ~2.5 px: soft overlapping dots read as gas, single pixels as noise.
	float dot_px = clamp(px * 2.0, 3.5, 11.0);
	POINT_SIZE = dot_px;
	float age = k.w - p.w;
	float own = step(2.5, k.z);  // from the listener's hand: visible at once, glowing
	k.z = mix(k.z, 1.3 * exp(-age * 0.5), own);
	float life = smoothstep(0.0, mix(0.9, 0.06, own), age) * smoothstep(0.0, 1.5, p.w);
	float hot = min(k.x * 0.36, 1.25);
	// Two related hues at a time, drifting; fast gas burns towards white.
	float slow = a_phase * 0.006;
	float mixer = clamp(k.y * 1.3, 0.0, 1.0);
	vec3 cold = mix(trio(vec3(0.10, 0.12, 0.95), vec3(0.45, 0.05, 0.75), vec3(0.02, 0.35, 0.65), slow),
		trio(vec3(0.0, 0.62, 0.85), vec3(0.95, 0.10, 0.45), vec3(0.05, 0.80, 0.60), slow), mixer);
	vec3 warm = mix(trio(vec3(1.0, 0.16, 0.50), vec3(1.0, 0.42, 0.08), vec3(0.55, 0.30, 1.0), slow),
		trio(vec3(1.0, 0.52, 0.12), vec3(1.0, 0.78, 0.35), vec3(0.95, 0.35, 0.75), slow), mixer);
	vec3 c = mix(cold, warm, smoothstep(0.25, 1.3, hot + k.z * 0.35 + 0.4 * dance * fract(k.y * 7.3)));
	c = max(mix(vec3(dot(c, vec3(0.30, 0.50, 0.20))), c, 1.0 + 0.5 * dance), vec3(0.0));
	c = c * (0.24 + 0.62 * hot) + vec3(1.0, 0.8, 0.6) * hot * hot * hot * 0.06;
	c *= 1.0 + 0.25 * k.z * exp(-age);
	// Hand-made gas keeps a clear colour instead of burning out to white.
	vec3 mine = mix(vec3(0.10, 0.45, 1.0), vec3(1.0, 0.22, 0.45), smoothstep(0.15, 0.65, k.y));
	c = mix(c, mine * (0.10 + 0.10 * min(age, 2.0)), own);
	tint = c * life * smoothstep(mix(0.35, 0.15, own), mix(1.1, 0.4, own), d) * min(px * px / (dot_px * dot_px), 0.45) * gain * (0.75 + 0.35 * a_calm);
	vec3 in_core = p.xyz - core.xyz;
	tint /= 1.0 + core.w * (3.2 + 6.0 * exp(-dot(in_core, in_core) * 1.2));  // so close together it would be nothing but white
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

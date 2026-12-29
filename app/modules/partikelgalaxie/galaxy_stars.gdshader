shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
uniform sampler2D pos_tex : filter_nearest, repeat_disable;
uniform sampler2D look_tex : filter_nearest, repeat_disable;
uniform float gain = 1.0;
uniform float groove = 0.0;
uniform float gathered = 0.0;  // a fist has drawn stars near
instance uniform int chunk = 0;
varying flat vec3 tint;
varying flat float hard;
uint pcg(uint v) { v = v * 747796405u + 2891336453u; uint w = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u; return (w >> 22u) ^ w; }
float fix(uint id, uint k) { return float(pcg(id * 7u + k) >> 8u) / 16777216.0; }
void vertex() {
	int id = VERTEX_ID + chunk * 1048576;
	ivec2 at = ivec2(id & 4095, id >> 12);
	vec4 p = texelFetch(pos_tex, at, 0), v = texelFetch(look_tex, at, 0);
	uint uid = uint(id);
	float kind = fix(uid, 0u), life = 25.0 + 50.0 * fix(uid, 2u), pick = fix(uid, 3u);
	VERTEX = p.xyz;
	float d = length((MODELVIEW_MATRIX * vec4(p.xyz, 1.0)).xyz - EYE_OFFSET);
	float unit = abs(PROJECTION_MATRIX[1][1]) * 0.5 * VIEWPORT_SIZE.y;  // some renderers turn the picture upside down
	float grain = 0.0030;
	vec3 c;
	hard = 0.0;
	float r = length(p.xz);
	if (kind < 0.5) c = mix(vec3(1.0, 0.45, 0.14), vec3(0.75, 0.42, 0.50), clamp(r * 0.35, 0.0, 1.0));
	else if (kind < 0.72) c = mix(vec3(0.12, 0.36, 1.0), vec3(0.45, 0.22, 1.0), pick);
	else if (kind < 0.86) {
		float zone = sin(p.x * 2.1 + a_phase * 0.05) * sin(p.z * 2.4 - a_phase * 0.04) * 0.5 + 0.5;
		c = mix(vec3(1.0, 0.06, 0.28), vec3(0.02, 0.60, 0.80), smoothstep(0.35, 0.75, zone));
		grain = 0.0075;
	} else if (kind < 0.955) c = mix(vec3(1.0, 0.50, 0.16), vec3(1.0, 0.74, 0.42), pick);
	else if (kind < 0.985) { c = mix(vec3(0.25, 0.42, 1.0), vec3(0.85, 0.40, 1.0), pick); life = 3.6; }
	else c = mix(vec3(0.6, 0.75, 1.0), vec3(1.0, 0.8, 0.6), pick);
	// Somebody dances: the arms run from gold through rose into turquoise.
	if (kind >= 0.5 && kind < 0.86) {
		vec3 gold = mix(mix(vec3(1.0, 0.58, 0.12), vec3(1.15, 0.25, 0.60), smoothstep(0.3, 1.3, r)), vec3(0.10, 1.25, 1.20), smoothstep(1.2, 2.6, r));
		c = mix(c, gold, 0.85 * groove);
	}
	float px = grain * unit / max(d, 0.1);
	// Stars close by are big and would cost most of the frame: fewer of them, each brighter.
	float kept = kind < 0.985 ? clamp(d * d * mix(0.42, 0.075, gathered), mix(0.10, 0.02, gathered), 1.0) : 1.0;
	if (fix(uid, 5u) > kept) px = 0.0;
	float dot_px = clamp(px * 2.6, 3.2, mix(12.0, 7.0, gathered));
	float flux = min(px * px / (dot_px * dot_px) / kept, 0.45);
	if (kind >= 0.985) { dot_px = 2.6; flux = 0.022 / max(gain, 0.05); }
	// One star in a few thousand is a giant that twinkles with the treble.
	if (kind < 0.72 && pick < 0.0009) {
		dot_px = clamp(0.020 * unit / max(d, 0.3), 3.0, 22.0);
		flux = 1.1 / max(gain, 0.1) * (0.3 + (0.9 * a_treb + 1.2 * a_hat) * (0.5 + 0.5 * sin(pick * 9e4 + a_phase * 9.0)));
		hard = 1.0;
	}
	POINT_SIZE = dot_px;
	float fade = kind >= 0.985 ? 1.0 : (kind >= 0.955 ? smoothstep(0.0, 1.2, p.w) : smoothstep(0.0, 2.0, p.w) * smoothstep(0.0, 1.5, life - p.w));
	// So many stars lie on top of each other that a little less light would not be seen.
	tint = attuned(c * c * 1.25, 0.05) * mix(0.35, 1.0, smoothstep(0.0, 0.5, a_bright)) * v.w * fade * flux * gain * smoothstep(0.35, 1.1, d);
	if (px <= 0.0) VERTEX = vec3(0.0, -1e5, 0.0);
	if (mix_side != 0.0) {
		float f = share_of(p.xyz, 0.4);
		tint *= f * f;
		if (f <= 0.0) VERTEX = vec3(0.0, -1e5, 0.0);
	}
}
void fragment() {
	vec2 q = POINT_COORD * 2.0 - 1.0;
	float m = max(1.0 - dot(q, q), 0.0);
	ALBEDO = tint * mix(m * 2.0, m * m * m * m * 2.0, hard);
}

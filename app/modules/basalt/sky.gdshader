shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://shaders/common.gdshaderinc"
#include "stone.gdshaderinc"
uniform float own = 0.0;
varying vec3 way;

void vertex() { way = VERTEX; }

void fragment() {
	if (gone(WHERE)) discard;
	vec3 d = normalize(way);
	vec3 c = outside(d);
	vec3 p = d * 46.0, i = floor(p);
	float h = hash3(i);
	if (h > 0.90) {
		vec3 s = i + 0.25 + 0.5 * vec3(hash3(i + 3.1), hash3(i + 5.7), hash3(i + 8.3));
		c += mix(vec3(0.8, 0.9, 1.0), cold, 0.4) * bump(length(cross(d, s)) / 0.055) * (h - 0.87) * 6.0 * smoothstep(0.02, 0.25, d.y);
	}
	// Curtains of light over the open roof.
	vec2 q = d.xz / (max(d.y, 0.0) + 0.35);
	float bend = noise2(q * 1.1 + vec2(own * 9.0, clock * 0.05)) * 2.6;
	float fold = noise2(vec2(q.x * 1.6 + bend, clock * 0.09)) * 0.65 + noise2(vec2(q.x * 5.0 + bend * 2.0, clock * 0.21)) * 0.35;
	float curtain = smoothstep(0.42, 0.85, fold) * smoothstep(0.10, 0.45, d.y);
	c += mix(cold, hot, smoothstep(0.35, 0.95, d.y + 0.25 * bend - 0.4)) * curtain * (0.16 + 0.55 * wide_open);
	c = attuned(c, 0.08);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

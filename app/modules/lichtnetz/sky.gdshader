shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://shaders/common.gdshaderinc"
#include "web.gdshaderinc"
varying vec3 at;

void vertex() { at = VERTEX; }

void fragment() {
	if (gone(WHERE)) discard;
	vec3 d = normalize(at);
	float cloud = noise3(d * 2.3 + vec3(0.0, clock * 0.012, 3.0)) * noise3(d * 5.1 + vec3(clock * 0.015, 7.0, 0.0));
	vec3 c = night * (0.7 + 3.4 * smoothstep(0.12, 0.50, cloud)) * (1.0 - 0.45 * hush + 0.8 * open);
	c += mix(low, high, noise3(d * 1.7 + 9.0)) * 0.13 * smoothstep(0.30, 0.65, cloud) * (0.5 + a_calm) * (1.0 - hush);
	vec3 g = d * 46.0, cell = floor(g);
	float who = hash3(cell);
	vec3 off = fract(g) - 0.5;
	c += mix(vec3(0.7), high, fract(who * 9.0)) * step(0.965, who) * exp(-dot(off, off) * 60.0) * 0.6;
	c = attuned(c, 0.05);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

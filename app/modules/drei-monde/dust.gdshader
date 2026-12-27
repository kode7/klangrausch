shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
#include "res://shaders/common.gdshaderinc"
#include "ice.gdshaderinc"
varying vec2 spot;
varying float shine;
varying vec3 tint;

// Diamond dust: tiny plates of ice that sink and flash when a moon catches them.
void vertex() {
	float n = VERTEX.z, a = hash1(n), b = hash1(n + 31.0), c = hash1(n + 77.0);
	vec3 p = vec3(a, fract(b - clock * (0.018 + 0.02 * c)), c) * vec3(11.0, 5.0, 11.0) - vec3(5.5, 0.0, 5.5);
	p.xz += 0.35 * vec2(sin(clock * 0.31 + a * 40.0), cos(clock * 0.27 + b * 40.0));
	p *= 1.0 + 0.25 * open;
	spot = vec2(VERTEX.x * 2.0 - 1.0, VERTEX.y);
	vec4 m = MODELVIEW_MATRIX * vec4(p, 1.0);
	float size = max(0.0045 + 0.006 * b, -m.z * 0.0022);
	m.xy += spot * size;
	float turn = sin(clock * (1.0 + 2.0 * c) + n * 7.0);
	shine = (0.10 + 0.9 * smoothstep(0.90, 1.0, turn)) * smoothstep(0.35, 1.0, -m.z) * smoothstep(8.0, 4.0, -m.z) * (0.7 + 0.5 * a_bright);
	tint = a < 0.5 ? moon_a : (a < 0.75 ? moon_b : moon_c);
	VERTEX = m.xyz;
	POSITION = PROJECTION_MATRIX * m;
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 c = tint * shine * exp(-dot(spot, spot) * 3.5) * 0.9;
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
uniform vec2 steer = vec2(0.0);  // where the listener leans, at most 1
uniform float room = 1.0;  // how wide it is
uniform float flight = 0.0;  // how far it has come
varying vec2 g;
varying float depth;
void vertex() {
	g = VERTEX.xy;
	float a = g.x * TAU;
	float z = g.y * g.y * 70.0 - 5.0 * (1.0 - g.y);
	float far = max(z, 0.0);
	float s = spec(abs(g.x * 2.0 - 1.0) * 0.85);
	float r = 2.6 - 0.9 * s * smoothstep(1.0, 9.0, far) + 0.25 * sin(a * 6.0 + z * 0.3);
	vec2 bend = vec2(sin(far * 0.055 + flight * 0.35), cos(far * 0.043 + flight * 0.27) - cos(flight * 0.27))
		* far * far * 0.0035;
	bend.x -= sin(flight * 0.35) * far * far * 0.0035;
	bend += steer * 0.6 * (sqrt(far * far + 25.0) - 5.0);
	VERTEX = vec3(vec2(cos(a), sin(a)) * r * room + bend, -z);
	depth = far;
}
void fragment() {
	if (mix_side != 0.0 && share_of(WHERE, 0.5) < 0.6) discard;  // solid: it crumbles
	float z = depth * 0.42 + flight * 1.5;
	float seg = g.x * 24.0;
	vec2 cell = vec2(floor(seg), floor(z));
	vec2 f = abs(fract(vec2(seg, z)) - 0.5);
	float aa = clamp(depth * 0.012, 0.02, 0.4);
	float line = smoothstep(0.44 - aa, 0.5, max(f.x, f.y));
	float lit = smoothstep(0.25, 0.7, spec_calm(hash2(cell) * 0.8)) * smoothstep(0.5, 0.2, max(f.x, f.y));
	vec3 c = pal(z * 0.03 + a_phase * 0.03) * line * (0.35 + 0.45 * a_calm);
	c += pal(hash2(cell + 7.0) * 0.4 + a_phase * 0.05) * lit * 0.8;
	float ring = smoothstep(0.12, 0.0, abs(fract(depth * 0.03 - flight * 0.35) - 0.5));
	c += pal(0.6 + a_phase * 0.04) * ring * 0.25 * a_calm;
	c = mix(c, pal(a_phase * 0.03 + 0.2) * 0.35, smoothstep(25.0, 68.0, depth));
	c = attuned(c);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

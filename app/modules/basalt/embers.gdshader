shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
#include "res://shaders/common.gdshaderinc"
#include "stone.gdshaderinc"
varying vec2 spot;
varying float shine;

// Sparks rise out of the cracks and go out below the roof.
void vertex() {
	float n = VERTEX.z, a = hash1(n + 0.3) * 6.28318, b = hash1(n + 7.1), c = hash1(n + 13.7);
	float age = fract(c + clock * (0.045 + 0.05 * b));
	float r = 2.2 + 10.5 * sqrt(b);
	vec3 p = vec3(sin(a) * r, FLOOR + 0.1 + age * 7.5, cos(a) * r);
	p.xz += vec2(sin(clock * 0.6 + n + age * 7.0), cos(clock * 0.5 + n * 1.7 + age * 6.0)) * 0.45 * age;
	spot = vec2(VERTEX.x * 2.0 - 1.0, VERTEX.y);
	float size = 0.010 + 0.014 * c;
	vec4 v = MODELVIEW_MATRIX * vec4(p, 1.0);
	size *= clamp(-v.z * 0.35, 1.0, 3.0);
	v.xy += spot * size;
	shine = smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(0.35, 0.95, age)) * (0.35 + 0.65 * ember) * smoothstep(0.6, 1.6, -v.z);
	VERTEX = v.xyz;
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	if (gone(WHERE)) discard;
	float d = dot(spot, spot);
	vec3 c = mix(hot, vec3(1.0, 0.9, 0.7), 0.45 * exp(-d * 6.0)) * exp(-d * 4.0) * shine;
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

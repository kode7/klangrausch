shader_type spatial;
render_mode unshaded, blend_add, cull_back, shadows_disabled, depth_draw_never;
#include "res://shaders/common.gdshaderinc"
// The light that makes the crystals grow: a soft blue beam out of the hand.
uniform vec3 starts[2];
uniform vec3 ends[2];
uniform vec2 power = vec2(0.0);
uniform float clock = 0.0;
varying vec3 at;
varying vec3 nn;
varying float along;  // metres from the hand
varying flat vec3 way;
varying flat vec2 much;  // light, metres to the end

void vertex() {
	int i = int(UV.x + 0.5);
	vec3 line = ends[i] - starts[i];
	much = vec2(i == 0 ? power.x : power.y, length(line));
	way = line / max(much.y, 0.001);
	vec3 u = normalize(cross(way, abs(way.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0))), w = cross(way, u);
	along = VERTEX.y * much.y;
	nn = u * VERTEX.x + w * VERTEX.z;
	at = starts[i] + way * along + nn * (0.050 + 0.0085 * along) * step(0.001, much.x);
	VERTEX = at;
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz;
	vec3 v = normalize(at - eye), n = normalize(nn);
	// How far from the middle of the beam one looks past it, 0 to 1.
	vec3 across = v - way * dot(v, way);
	float b = dot(n, across) / max(length(across), 0.02);
	float beside = sqrt(max(1.0 - min(b * b, 1.0), 0.0));
	float runs = 0.75 + 0.25 * sin(along * 5.0 - clock * 14.0);
	float l = 0.30 * bump(beside * 2.2) + 0.65 * bump(beside * 6.0) * runs;
	l *= much.x * smoothstep(0.02, 0.22, along) * smoothstep(much.y, much.y - 0.35, along) * smoothstep(0.0, 0.25, length(across));
	vec3 c = mix(vec3(0.16, 0.50, 1.0), vec3(0.75, 0.92, 1.0), bump(beside * 7.0) * 0.6) * l;
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

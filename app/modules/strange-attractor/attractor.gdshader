shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
#include "res://shaders/common.gdshaderinc"
uniform float morph = 0.0;
uniform float thin = 1.0;
varying vec3 tint;
varying vec2 corner;  // measured in widths of the line, from the middle of its piece
varying flat float stretch;  // half the length of the piece
// The music moves the paths, less the more of the view they fill, or that would flash.
vec3 swayed(vec3 p, float s, float near) {
	p *= 1.0 + 0.15 * near * a_kick + 0.25 * (s - 0.3 * near) * a_energy;
	return p * (1.0 + near * 0.07 * a_snare * sin(length(p) * 14.0));
}
void vertex() {
	float id = UV2.x, m = smoothstep(0.0, 1.0, morph);
	vec3 home = mix(VERTEX, CUSTOM0.xyz, m);
	float large = length(MODEL_MATRIX[0].xyz), near = mix(1.0, 0.12, smoothstep(0.65, 1.4, large));
	float s = spec(fract(id * 40.0) * 0.8) * near;
	vec3 p = swayed(home, s, near), next = swayed(mix(CUSTOM1.xyz, CUSTOM2.xyz, m), s, near);
	float hand = lit_by_hand(normalize((MODEL_MATRIX * vec4(p, 1.0)).xyz - a_centre), 40.0);
	p *= 1.0 + 0.22 * hand;
	next *= 1.0 + 0.22 * hand;
	float flow = pow(fract(id * 14.0 - a_phase * 0.22), 6.0);
	VERTEX = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz;
	vec3 way = (MODELVIEW_MATRIX * vec4(next, 1.0)).xyz - VERTEX;
	// Drawn out by the hands, its lines grow too, but less than the ball.
	float grown = pow(large, 0.6);
	float size = grown * (0.006 + 0.018 * flow * (1.0 + 0.5 * a_hat) + 0.007 * s + 0.003 * a_pad) * smoothstep(0.2, 0.8, -VERTEX.z) * thin;
	// Each point reaches to the next one, or fast stretches of the path would be strings of beads.
	vec2 seen = way.xy - VERTEX.xy * (way.z / min(VERTEX.z, -0.05));
	float far = length(seen);
	vec2 along = far > 1e-5 ? seen / far : vec2(1.0, 0.0);
	stretch = max(0.5 * far / max(size, 1e-5), 0.001);
	corner = vec2(UV.x * (stretch + 1.0), UV.y);
	VERTEX += way * (UV.x * 0.5 + 0.5);
	VERTEX.xy += (along * UV.x + vec2(-along.y, along.x) * UV.y) * size;
	// Neighbours share a colour, for all the colours on top of each other are white.
	float tone = id * 0.10 + length(home) * 0.45 + home.y * 0.25 + a_phase * 0.04;
	tint = pal(tone) * (0.22 + 1.5 * flow + 0.7 * s) * (1.0 + 2.0 * hand) + pal(tone + 0.5) * hand * 0.4;
	tint = attuned(tint, 0.05) * mix(0.55, 1.0, near);
}
void fragment() {
	// Pieces fade into each other so that they add up to an even line. All its light together is
	// what the point alone would give, however far that is drawn out.
	float piece = clamp((stretch + 1.0 - abs(corner.x)) * 0.5 / stretch, 0.0, min(1.0, 1.0 / stretch));
	ALBEDO = display(tint * (1.0 - abs(corner.y)) * share_of(WHERE, glowing(tint))) * piece * 0.42;
}

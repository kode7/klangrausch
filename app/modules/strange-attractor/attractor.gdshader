shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
#include "res://shaders/common.gdshaderinc"
uniform float morph = 0.0;
uniform float thin = 1.0;
varying vec3 tint;
varying vec2 corner;
void vertex() {
	corner = UV;
	float id = UV2.x;
	vec3 p = mix(VERTEX, CUSTOM0.xyz, smoothstep(0.0, 1.0, morph));
	float s = spec(fract(id * 40.0) * 0.8);
	p *= 1.0 + 0.15 * a_kick + 0.25 * (s - 0.3) * a_energy;
	p *= 1.0 + 0.07 * a_snare * sin(length(p) * 14.0);
	float hand = lit_by_hand(normalize((MODEL_MATRIX * vec4(p, 1.0)).xyz - a_centre), 40.0);
	p *= 1.0 + 0.22 * hand;
	float flow = pow(fract(id * 14.0 - a_phase * 0.22), 6.0);
	VERTEX = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz;
	// Drawn out by the hands, its lines grow too, but less than the ball.
	float grown = pow(length(MODEL_MATRIX[0].xyz), 0.6);
	float size = grown * (0.006 + 0.018 * flow * (1.0 + 0.5 * a_hat) + 0.007 * s + 0.003 * a_pad) * smoothstep(0.2, 0.8, -VERTEX.z) * thin;
	VERTEX.xy += corner * size;
	tint = pal(id * 0.8 + length(p) * 0.18 + a_phase * 0.04) * (0.22 + 1.5 * flow + 0.7 * s) * (1.0 + 2.0 * hand) + pal(id * 0.8 + 0.5) * hand * 0.4;
	tint = attuned(tint);
}
void fragment() {
	float d = max(1.0 - length(corner), 0.0);
	ALBEDO = display(tint * d * share_of(WHERE, glowing(tint)));
}

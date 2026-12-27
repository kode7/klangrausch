shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
#include "res://shaders/common.gdshaderinc"
#include "web.gdshaderinc"
varying vec3 at;
varying vec3 home;
varying vec3 part;  // how near each corner
varying flat vec3 out_of;
varying flat float own;
varying float wave;

void vertex() {
	int a = int(UV.x + 0.5), b = int(UV.y + 0.5), c = int(VERTEX.z + 0.5);
	part = vec3(VERTEX.xy, 1.0 - VERTEX.x - VERTEX.y);
	home = homes[a].xyz * part.x + homes[b].xyz * part.y + homes[c].xyz * part.z;
	vec3 p = nodes[a].xyz * part.x + nodes[b].xyz * part.y + nodes[c].xyz * part.z;
	out_of = normalize(cross(nodes[b].xyz - nodes[a].xyz, nodes[c].xyz - nodes[a].xyz) + 1e-5);
	own = hash1(UV2.x * 1.37);
	VERTEX = p + pushed(home, 0.0);
	wave = passing(home);
	at = VERTEX;
}

// It shows itself where light grazes it, in the colours of a soap bubble, and when a wave comes by.
void fragment() {
	if (gone(WHERE) || length(home) > woven - 0.4) discard;
	vec3 v = at - (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz;
	float far = length(v), graze = 1.0 - abs(dot(v / max(far, 0.01), out_of));
	float rim = min(part.x, min(part.y, part.z));
	float thick = 0.55 * own + 0.9 * rim + 0.35 * noise3(at * 1.3 + clock * 0.12) + 0.30 * graze;
	vec3 sheen = mix(mix(low, high, 0.5 + 0.5 * sin(thick * 12.0 + clock * 0.2)), spark, 0.55 * bump((fract(thick * 1.6) - 0.5) * 5.0));
	float light = (0.10 + 0.26 * graze * graze + 0.20 * spec_calm(own)) * (1.0 - 0.7 * hush) + 0.42 * wave;
	vec3 c = sheen * light * (0.5 + 0.5 * smoothstep(0.0, 0.10, rim)) * exp(-far * 0.05) * smoothstep(0.3, 1.0, far);
	c = attuned(c, 0.05);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

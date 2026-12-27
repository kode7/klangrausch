shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
#include "res://shaders/common.gdshaderinc"
#include "tape.gdshaderinc"
varying float turn;
varying float across;
varying flat float gate;  // 0: the playhead
varying flat float left;
varying flat float strong;
varying vec3 at;

void vertex() {
	turn = VERTEX.x;
	bool up = VERTEX.y > 2.0;
	across = up ? VERTEX.y - 4.0 : VERTEX.y;
	gate = VERTEX.z;
	left = 0.0;
	strong = 1.0;
	if (gate > 0.5) { vec4 g = gates[int(gate - 0.5)]; left = g.x; strong = g.y; }
	float z = HEAD - left * speed, wide = gate > 0.5 ? 0.45 : 0.07;
	vec3 inward;
	vec3 p = tunnel(turn, z, inward);
	float lift = gate > 0.5 ? 0.10 : 0.05;
	p += up ? inward * (lift + (across * 0.5 + 0.5) * wide) : inward * lift + vec3(0.0, 0.0, across * wide);
	VERTEX = (strong <= 0.0 || z < -57.0 || z > 9.0) ? vec3(0.0, -900.0, 0.0) : p;
	at = VERTEX;
}

void fragment() {
	if (gone(WHERE)) discard;
	float lane = abs(fract(turn + 0.5) - 0.5) * 16.0, far = length(VERTEX);
	vec3 own = colour_of(floor(lane + 0.5));
	float px = fwidth(across), core = inside(abs(across) - 0.16, px) * min(0.3 / px, 1.0), halo = (1.0 - abs(across)) * (1.0 - abs(across));
	vec3 c;
	if (gate < 0.5) {
		float loud = loud_of(int(lane + 0.5), 0.0, 1.0);
		c = head * (core * 0.95 + halo * 0.25) * (0.65 + 0.5 * a_calm) + own * halo * loud * 0.8;
	} else {
		// A gate: rungs of light that come nearer and nearer.
		float rungs = step(0.5, fract(turn * 48.0 - clock * 0.5));
		float near = exp(-max(left, 0.0) * 0.35);
		c = mix(head, vec3(1.0), 0.35) * (halo * 0.35 + 0.35 * rungs * inside(abs(across) - 0.8, px)) * (0.35 + 1.0 * near) * strong;
		c *= smoothstep(-3.0, 0.0, left);
	}
	c *= exp(-far * 0.028);
	c = attuned(c, 0.05);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

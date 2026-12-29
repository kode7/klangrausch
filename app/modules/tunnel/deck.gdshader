shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
// The raft one stands on: a plate of dark glass that glides along the middle of the tunnel. It
// never moves under the feet. Steps run over it as rings, and its rim carries the music.
uniform vec4 steps[6];
uniform vec3 one : source_color = vec3(0.2, 0.7, 1.0);
uniform vec3 two : source_color = vec3(1.0, 0.2, 0.6);
uniform float glow = 0.5;
varying vec3 at;
const float SIZE = 1.45;

void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - MODEL_MATRIX[3].xyz; }

void fragment() {
	if (gone(WHERE)) discard;
	vec2 p = at.xz;
	float r = length(p), px = fwidth(r) + 1e-4, a = atan(p.x, -p.y);
	if (r > SIZE + 0.05) discard;
	float rim = smoothstep(0.020 + px, 0.012, abs(r - SIZE + 0.02)), in_rim = smoothstep(0.006 + px, 0.003, abs(r - SIZE + 0.10));
	// Petals, like the first blossoms on the walls, engraved.
	float petal = SIZE * (0.52 + 0.16 * cos(a * 8.0)), line = min(abs(r - petal), abs(r - petal * 0.55));
	float cut = smoothstep(0.006 + px, 0.002, line);
	float tone = spec_calm(0.04 + 0.7 * abs(a) / 3.14159);
	vec3 c = mix(one, two, 0.5 + 0.5 * cos(a + a_phase * 0.1)) * (rim * (0.55 + 0.9 * tone) + in_rim * 0.35 + cut * 0.22 + 0.10 * exp(-(SIZE - r) * 9.0)) * (0.5 + 0.8 * glow);
	float hit = 0.0;
	for (int i = 0; i < 6; i++) {
		if (steps[i].w <= 0.0) continue;
		float l = length(p - steps[i].xy);
		hit += steps[i].w * (bump((l - 0.12 - 1.7 * steps[i].z) / 0.09) + 0.5 * bump(l / 0.16)) * exp(-steps[i].z * 1.9) * smoothstep(0.0, 0.05, steps[i].z);
	}
	c += mix(two, vec3(1.0), 0.35) * hit * (0.35 + cut);
	c += mix(one, vec3(1.0), 0.4) * lit_by_hand(normalize(at + vec3(0.0, -1.4, 0.0)), 6.0) * 0.25;
	c = attuned(c, 0.06);
	float mine = share_of(WHERE, glowing(c));
	ALPHA = clamp(0.72 + 0.28 * max(rim, cut), 0.0, 1.0) * smoothstep(SIZE + 0.02 + px, SIZE + 0.01, r) * min(mine, 1.0);
	ALBEDO = display(c + vec3(0.010, 0.012, 0.022));
}

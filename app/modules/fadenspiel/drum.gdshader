shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
#include "threads.gdshaderinc"
// The round floor under the listener: black glass in a glowing hoop. It hides the threads below
// it, and every step sends a ring of light across.
uniform vec4 steps[6];  // x, z, seconds ago, strength
const float R = 2.2;
varying vec3 here;
void vertex() { here = VERTEX; }
void fragment() {
	if (mix_side != 0.0 && share_of(WHERE, 0.5) < 0.6) discard;  // solid: it crumbles
	float r = length(here.xz), px = max(fwidth(r), 0.0005), top = step(0.033, here.y);
	vec3 sky = neon(hue + 0.5) - 0.075;
	vec3 c = sky * (0.012 + 0.05 * day(vec3(0.0, 1.0, 0.0))) * (0.5 + 0.5 * r / R);
	for (int i = 0; i < 6; i++) {
		if (steps[i].w <= 0.0) continue;
		float l = length(here.xz - steps[i].xy), age = steps[i].z;
		float on = steps[i].w * exp(-age * 1.6) * smoothstep(0.0, 0.08, age);
		c += neon(hue + 0.15 + 0.25 * l) * on * top * (0.55 * bump((l - 0.10 - 2.2 * age) / 0.10) + 0.30 * exp(-l * l * 18.0));
	}
	float hoop = max(1.0 - top, smoothstep(R - px, R + px, r));
	vec3 rim = neon(hue + 0.08 * sin(atan(here.x, here.z) * 3.0 + clock * 0.2));
	c += rim * (0.80 * hoop + 0.20 * top * exp(-(R - min(r, R)) * 9.0)) * (0.7 + 0.3 * a_calm);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

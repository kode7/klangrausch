shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://shaders/common.gdshaderinc"
#include "studio.gdshaderinc"
varying vec3 at;

void vertex() { at = VERTEX; }

// Above the studio hang rings of light, and behind it there is haze in the colours of the lamps.
void fragment() {
	if (gone(WHERE)) discard;
	vec3 d = normalize(at);
	float up = max(d.y, 0.001);
	vec3 c = mix(lamp, lamp2, 0.5 + 0.5 * sin(atan(d.x, d.z) + clock * 0.07)) * (0.05 + 0.14 * open) * exp(-abs(d.y) * 1.8) * (0.5 + 0.6 * noise3(d * 3.0 + clock * 0.03));
	float r = length(d.xz) / up;
	for (int i = 0; i < 3; i++) {
		float f = float(i), far = 0.16 + 0.14 * f + 0.02 * sin(clock * 0.4 + f * 2.0) + 0.10 * open, w = 0.010 + 0.004 * f;
		float px = fwidth(r);
		c += above * step(0.0, d.y) * (inside(abs(r - far) - w, px + 0.002) * 1.1 + 0.10 * exp(-abs(r - far) * 14.0)) * (0.30 + 0.65 * spec_calm(0.08 + 0.3 * f)) * (1.0 - 0.8 * hush);
	}
	c = attuned(c, 0.08);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

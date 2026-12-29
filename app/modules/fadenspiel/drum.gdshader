shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "threads.gdshaderinc"
#include "frame.gdshaderinc"
// The frame one stands on: a hoop like that of an embroidery, and below its glass a dark bowl
// nearly a metre deep, in which the lower threads hang. It hides the figures beneath it.
varying vec3 here;
varying vec3 nn;
varying flat float hoop;
void vertex() { here = VERTEX; nn = NORMAL; hoop = UV.x; }
void fragment() {
	if (mix_side != 0.0 && share_of(WHERE, 0.5) < 0.6) discard;  // solid: it crumbles
	float r = length(here.xz), lon = atan(here.x, here.z);
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz, v = normalize(here - eye), n = normalize(nn);
	vec3 sky = max(neon(hue + 0.5) - 0.075, 0.0), c;
	if (hoop > 0.5) {
		float rim = 1.0 - abs(dot(n, v)), lit = arriving(here.xz, 0.16);
		vec3 own = neon(hue + 0.10 + 0.08 * sin(lon * 3.0 + clock * 0.2));
		c = own * (0.10 + 0.75 * rim * rim + 0.80 * smoothstep(0.80, 0.97, n.y)) * (0.65 + 0.30 * a_calm + 1.1 * lit) + vec3(0.30) * smoothstep(0.93, 1.0, n.y) * (0.5 + lit);
	} else {
		// A little light collects at the bottom, in the colour the threads do not have.
		float deep = clamp(-here.y / HOLLOW, 0.0, 1.0);
		c = sky * (0.006 + 0.11 * deep * deep * (0.6 + 0.4 * a_calm)) + neon(hue + 0.30) * 0.05 * exp(-r * r * 1.6);
	}
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

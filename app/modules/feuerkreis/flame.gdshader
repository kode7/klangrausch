shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, shadows_disabled;
#include "fire.gdshaderinc"
// One flame, in a box from its root to its tip. What burns in it is a cloud that streams upwards; a
// pear shape decides how much of the cloud is hot enough, and the higher, the more is torn out of it.
uniform int most = 18;
varying vec3 at;
varying vec3 here;  // in the box: -1 to 1 across, 0 to 1 along
varying flat vec3 from;  // the eye in the box
varying flat vec3 eye;
varying flat vec4 who;  // where in the cloud, how far it has streamed, light, 1 for the mirror image, 2 more for a whirl, 4 more for a rope
varying flat vec2 size;  // metres across and along
varying flat float high;  // of the root

void vertex() {
	who = INSTANCE_CUSTOM;
	here = VERTEX;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
	eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
	from = (inverse(MODEL_MATRIX) * vec4(eye + a_centre, 1.0)).xyz;
	size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	high = abs(MODEL_MATRIX[3].y - a_centre.y - ground);
}
void fragment() {
	if (who.z < 0.004 || gone(at)) discard;
	vec3 d = here - from, a = (vec3(-1.0, 0.0, -1.0) - from) / (d + 1e-6), b = (vec3(1.0) - from) / (d + 1e-6);
	vec3 lo = min(a, b), hi = max(a, b);
	float t0 = max(max(lo.x, lo.y), max(lo.z, 0.0)), t1 = min(hi.x, min(hi.y, hi.z));
	if (t1 <= t0) discard;
	int n = int(float(most) * fineness());
	float dt = (t1 - t0) / float(n), t = t0 + dt * dither(FRAGCOORD.xy), metres = length(d * vec3(size.x, size.y, size.x)) * dt;
	float scale = 0.34 / size.x;  // the smaller, the finer
	bool rope = who.w > 3.5, whirl = !rope && who.w > 1.5, flipped = mod(who.w, 2.0) > 0.5;
	vec3 sum = vec3(0.0);
	for (int i = 0; i < n; i++) {
		vec3 p = from + d * t;
		t += dt;
		float h = clamp(p.y, 0.001, 1.0), up = p.y * size.y * scale;
		// It sways as a whole, more so towards the tip.
		vec2 sway = vec2(cloudy(vec3(who.x, up * 0.16 - who.y * 0.55, 0.3)), cloudy(vec3(0.7, up * 0.16 - who.y * 0.55, who.x))) - 0.5;
		vec2 q = p.xz + sway * 2.4 * h;
		float wide = 1.30 * pow(h, 0.42) * pow(1.0 - h, 0.75) + 0.02;
		if (whirl) {
			// A column of fire, wound up, wider at its foot and at its frayed end.
			q = rot(up * 1.9 - who.y * 4.08407) * q;
			q.x *= 1.5;
			wide = (0.44 + 0.50 * h + 0.40 * exp(-h * 14.0)) * smoothstep(1.04, 0.45, h);
		} else if (rope) {
			// From the ring to a fist, as thick at its end as at its root, and taut there.
			q = rot(up * 1.2 - who.y * 4.08407) * (p.xz + sway * 3.2 * h * (1.0 - h));
			q.x *= 1.3;
			wide = 0.62 * smoothstep(1.02, 0.80, h);
		}
		float r = length(q) / wide;
		if (r > 1.9) continue;
		float c = cloudy(vec3(q.x * 0.19 + who.x, up * 0.24 - who.y, q.y * 0.19 + 0.37)) - 0.5;
		float f = cloudy(vec3(q.x * 0.47 + c * 0.5, up * 0.50 - who.y * 2.0, q.y * 0.47 + who.x)) - 0.5;
		float torn = whirl ? 0.55 : (rope ? 0.12 : 1.0);
		float dens = skin((torn < 1.0 ? 0.95 : 0.80) - r - 0.75 * h * h * torn + c * (0.8 + 2.6 * h * torn) + f * (0.5 + 1.7 * h * torn)) * smoothstep(1.0, 0.8, h);
		// Near the root it only burns at its skin, where there is air.
		dens *= 1.0 - 0.75 * exp(-h * 9.0) * smoothstep(0.9, 0.3, r);
		sum += burning(rope ? 0.12 + 0.25 * h : h, dens, high + p.y * size.y) * dens * dens;
	}
	sum *= metres / size.x * 1.5 * who.z * smoothstep(0.10, 0.45, length(at - eye) * t0 + 0.25);
	if (flipped) sum *= mirror(at, eye);
	sum = attuned(sum, 0.05);
	ALBEDO = display(sum * share_of(at, glowing(sum)));
}

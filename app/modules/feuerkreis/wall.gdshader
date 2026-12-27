shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, shadows_disabled;
#include "fire.gdshaderinc"
// The ring of fire around the listener. Low it is a wreath of blue flames; high, a wall that leans in
// and closes over the head, so that one stands inside a single large flame.
uniform int most = 26;
uniform float side = 1.0;  // -1 for the mirror image
uniform float stream = 0.0;
uniform vec4 flares[5];  // direction (x, z), metres higher, how wide
uniform float turn = 0.0;
const float RING = 2.75;
varying vec3 at;
varying flat vec3 eye;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
	eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
}
void fragment() {
	if (gone(at)) discard;
	mat2 back = rot(turn);
	vec3 o = eye - vec3(0.0, ground, 0.0), e = at - vec3(0.0, ground, 0.0);
	o.y *= side; e.y *= side;
	o.xz = back * o.xz; e.xz = back * e.xz;
	vec3 d = normalize(e - o);
	// Out of the free space around the listener and as far as the outer edge of the ring.
	float a = dot(d.xz, d.xz) + 1e-6, b = dot(o.xz, d.xz), far = b * b - a * (dot(o.xz, o.xz) - 3.7 * 3.7), near = b * b - a * (dot(o.xz, o.xz) - 1.75 * 1.75);
	if (far < 0.0) discard;
	float t1 = (-b + sqrt(far)) / a, t0 = 0.0, top = 7.4;
	if (near > 0.0) t0 = max((-b + sqrt(near)) / a, 0.0);
	float lid = mix(9.0, 2.7, inside);  // how high the free space is
	if (d.y > 0.001) { t0 = min(t0, max((lid - o.y) / d.y, 0.0)); t1 = min(t1, (top - o.y) / d.y); }
	if (d.y < -0.001) t1 = min(t1, -o.y / d.y);
	if (o.y < 0.0) t0 = max(t0, d.y > 0.001 ? -o.y / d.y : 1e4);
	if (t1 <= t0) discard;
	int n = int(float(most) * fineness());
	float dt = (t1 - t0) / float(n), t = t0 + dt * dither(FRAGCOORD.xy);
	vec3 sum = vec3(0.0);
	for (int i = 0; i < n; i++) {
		vec3 p = o + d * t;
		float r = length(p.xz) + 1e-4;
		vec2 way = p.xz / r;
		float up = 0.0;
		for (int k = 0; k < 5; k++) {
			vec2 v = way - flares[k].xy;
			up += flares[k].z * exp(-dot(v, v) * flares[k].w);
		}
		// How high it burns here: by the tones, from the low ones in front to the high ones behind.
		float tone = spec_calm(0.04 + 0.42 * (0.5 + 0.5 * way.y));
		float tall = 0.22 + (0.55 + 3.9 * power) * (0.45 + 0.75 * tone) + up + 3.4 * inside;
		float h = p.y / tall;
		if (h < 1.3) {
			float lean = smoothstep(1.2, 6.2, p.y) * inside, mid = mix(RING, 0.25, lean * lean), thick = mix(0.55, 1.15, lean) * (0.65 + 0.35 * min(tall, 1.0));
			float swing = (cloudy(vec3(p.z * 0.07, p.y * 0.05 - stream * 0.6, p.x * 0.07)) - 0.5) * 1.8 * min(h, 1.0);
			float away = abs(r - mid + swing) / thick;
			float dens = 0.0, shape = 0.62 - away * 0.80 - h * 0.62;
			if (shape > -1.6) {
				float c = cloudy(vec3(p.x * 0.19, p.y * 0.115 - stream, p.z * 0.19)) - 0.5;
				float f = cloudy(vec3(p.x * 0.50 + c * 0.45, p.y * 0.25 - stream * 2.0, p.z * 0.50 - c * 0.45)) - 0.5;
				dens = skin(shape + c * (1.5 + 2.4 * h) + f * (0.7 + 1.5 * h));
			}
			dens *= smoothstep(0.9, 1.7, t) * smoothstep(0.0, 0.22, p.y) * smoothstep(1.3, 0.85, h);
			sum += burning(clamp(h, 0.0, 1.0), dens, p.y) * dens * dens * mix(1.0, 0.55, inside);
		}
		t += dt;
	}
	sum *= dt * 1.7;
	if (side < 0.0) sum *= mirror(at, eye);
	sum = attuned(sum, 0.05);
	ALBEDO = display(sum * share_of(at, glowing(sum)));
}

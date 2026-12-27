shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
// Kluever's form constants: tunnel, spiral, honeycomb, cobweb. In the log-polar map
// between retina and visual cortex all four are plain waves, so they melt into each
// other by changing wave amplitudes. Nested shells give the pattern real depth.
//
// Deliberately no a_beat, a_bass or a_phase here: brightness and motion come only from
// slow, smoothed values (see step() in main.gd), which keeps it free of flashes.
uniform vec4 form = vec4(1.0, 0.0, 0.0, 0.0);  // tunnel, spiral, honeycomb, cobweb
uniform float drift = 0.0;
uniform float breath = 0.0;
uniform float deep = 0.75;  // how far the shells lie apart
uniform float clock = 0.0;
uniform float shells = 14.0;
const float KU = 8.0829;  // with 7 around the axis this makes regular hexagons
varying vec3 at;
varying flat vec3 eye;
void vertex() {
	vec3 centre = MODEL_MATRIX[3].xyz;
	at = ((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - centre) * grab;
	eye = ((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - centre) * grab;
}
float waves(vec2 q) {
	float ring = cos(KU * q.x);
	float a = cos(KU * 0.5 * q.x + 7.0 * q.y), b = cos(KU * 0.5 * q.x - 7.0 * q.y);
	float web = max(ring, cos(14.0 * q.y)) * 1.5 - 0.75;
	return form.x * ring + form.y * a + form.z * (ring + a + b) * 0.62 + form.w * web;
}
float comb(vec2 q) {
	return (cos(KU * q.x) + 2.0 * cos(KU * 0.5 * q.x) * cos(7.0 * q.y)) / 3.0;
}
void fragment() {
	if (gone(WHERE)) discard;
	vec3 rd = normalize(at - eye);
	float b = dot(eye, rd), e2 = dot(eye, eye);
	vec3 sum = vec3(0.0);
	float open = 1.0;
	float swell = breath + 1.3 * lit_by_hand(grab * rd, 7.0);  // the pattern opens where a hand points
	float layers = floor(shells * fineness());
	for (float i = 0.0; i < layers; i++) {
		float k = i / layers;
		float r = 1.3 * exp(k * 2.3);
		vec3 p = (eye + rd * (-b + sqrt(max(b * b - e2 + r * r, 0.0)))) / r;
		float rim = length(p.xy);
		// Poles straight ahead and behind; mirrored so both sides flow past the viewer.
		vec2 q = vec2(log(max(rim, 1e-4) / (1.0 + abs(p.z))) * sign(p.z), atan(p.y, p.x));
		q.x *= smoothstep(0.0, 0.02, rim);
		q.y += k * 0.55 * sin(clock * 0.07) + 0.10 * sin(q.x * 2.0 + clock * 0.11);
		q.x += 0.09 * sin(3.0 * q.y + clock * 0.13) + 0.05 * sin(5.0 * q.y - clock * 0.09);
		q.x += drift + k * deep;
		float s = waves(q);
		// Smaller copies of the honeycomb live inside the large shapes, as in a fractal.
		float fine = comb(q * 3.0 + vec2(drift * 0.6, 0.0));
		float dust = comb(q * 9.0 - vec2(drift * 1.2, 0.0)) * smoothstep(0.25, 0.7, rim);
		float clear = smoothstep(0.03, 0.22, rim);  // the pattern gets endlessly small at the poles
		float body = smoothstep(0.12 - 0.25 * swell, 0.75, s + 0.30 * fine) * clear;
		float edge = bump((s + 0.30 * fine - 0.16 + 0.25 * swell) * 9.0) * clear;
		vec3 hue = pal(0.62 + k * 0.45 + s * 0.13 + clock * 0.012 + 0.05 * sin(q.y + clock * 0.05));
		float lit = 0.62 + 0.18 * swell + (0.30 * fine + 0.16 * dust) * smoothstep(0.08, 0.35, rim);
		float a = clamp(body * 0.42 + edge * 0.30, 0.0, 1.0);
		sum += open * a * mix(hue, vec3(0.9, 0.85, 1.0), edge * 0.25) * lit * (1.30 - 1.05 * k);
		open *= 1.0 - a;
	}
	vec3 haze = pal(0.70 + clock * 0.012) * (0.07 + 0.04 * breath);
	ALBEDO = display((sum * 1.25 + haze * open) * share_of(WHERE, glowing(sum)));
}

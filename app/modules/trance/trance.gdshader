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
uniform float full = 1.0;  // 0 quiet: thin bands in the dark, 1 loud
uniform float dance = 0.0;  // the listener moves along with the beat
uniform float turns = 1.0;  // which way the spirals wind
uniform vec4 eyes[2];  // where the hands open the pattern, and how far
uniform vec4 signs[2];  // the shape of the fingers there: a fist, spread; what has streamed out, size of the eye
uniform vec2 shaped = vec2(0.0);  // what fists and spread fingers do to all of it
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
// The spot around `to` brought to the front, by the shortest way.
vec3 fronted(vec3 p, vec3 to) {
	vec3 c = vec3(to.y, -to.x, 0.0);
	vec3 by = cross(c, p);
	return p - by + cross(c, by) / max(1.0 - to.z, 0.05);
}
void fragment() {
	if (gone(WHERE)) discard;
	vec3 rd = normalize(at - eye);
	float b = dot(eye, rd), e2 = dot(eye, eye);
	vec3 sum = vec3(0.0);
	float open = 1.0;
	vec2 near = vec2(dot(rd - eyes[0].xyz, rd - eyes[0].xyz), dot(rd - eyes[1].xyz, rd - eyes[1].xyz));
	vec2 wind = max(exp(-near * 2.0) - 0.025, 0.0) * vec2(eyes[0].w, eyes[1].w);  // around the eyes, not behind one's back
	vec2 core = vec2(smoothstep(0.42 * signs[0].w, 0.04, near.x) * eyes[0].w, smoothstep(0.42 * signs[1].w, 0.04, near.y) * eyes[1].w);  // and in them
	core /= max(core.x + core.y, 1.0);
	float own = core.x + core.y;
	float swell = breath + 0.6 * own;
	float layers = floor(shells * fineness());
	for (float i = 0.0; i < layers; i++) {
		float k = i / layers;
		float r = 1.3 * exp(k * 2.3);
		vec3 p = (eye + rd * (-b + sqrt(max(b * b - e2 + r * r, 0.0)))) / r;
		float mine = 0.0;
		vec3 calm = p;
		for (int h = 0; h < 2; h++) {
			if (wind[h] <= 0.0) continue;
			vec3 to = eyes[h].xyz;
			// Outstretched, the hand winds the pattern around itself. A fist winds it up tight, spread
			// fingers let it out straight.
			float side = float(h) * 2.0 - 1.0, by = side * wind[h] * (1.3 + 0.4 * k) * (1.0 + 1.1 * signs[h].x - 1.0 * signs[h].y);
			p = p * cos(by) + cross(to, p) * sin(by) + to * dot(to, p) * (1.0 - cos(by));
			if (core[h] < 0.002) continue;
			vec3 l = fronted(calm, to);
			float hole = length(l.xy), iris = smoothstep(0.02, 0.16, hole), around = side * atan(l.y, side * l.x);
			float ring = signs[h].z - log(max(hole, 1e-4) / (1.0 + max(-l.z, 0.0))) + k * 0.6;
			// The hand's own pattern: spiral arms, for a fist a whirl of rings that runs into it, for spread
			// fingers a flower of small hexagons.
			float flat_hand = max(1.0 - signs[h].x - signs[h].y, 0.0);
			float own_wave = flat_hand * (0.15 + cos(4.5 * ring + 3.0 * (around + side * 1.3 + 1.3 * wind[h])));
			if (signs[h].x > 0.01) own_wave += signs[h].x * (0.10 + cos(8.0 * ring + around));
			if (signs[h].y > 0.01) own_wave += signs[h].y * ((cos(6.928 * ring) + 2.0 * cos(3.464 * ring) * cos(6.0 * around)) * 0.62 + 0.05);
			mine += core[h] * mix(mix(-0.8, 1.0, signs[h].y), own_wave, iris);
		}
		float rim = length(p.xy);
		float clear = smoothstep(0.03, 0.22, rim);  // the pattern gets endlessly small at the poles
		// Poles straight ahead and behind; mirrored so both sides flow past the viewer.
		vec2 q = vec2(log(max(rim, 1e-4) / (1.0 + abs(p.z))) * sign(p.z), atan(p.y, p.x) * turns);
		q.x *= smoothstep(0.0, 0.02, rim);
		q.y += k * 0.55 * sin(clock * 0.07) + 0.10 * sin(q.x * 2.0 + clock * 0.11);
		q.x += 0.09 * sin(3.0 * q.y + clock * 0.13) + 0.05 * sin(5.0 * q.y - clock * 0.09);
		// Fists wind all of it up, spread fingers make it blossom.
		q.y += shaped.x * 0.42 * q.x;
		if (shaped.y > 0.002) q.x += shaped.y * 0.16 * cos(6.0 * q.y + 0.6 * k);
		q.x += drift + k * deep;
		float s = waves(q) * clear * (1.0 - own) + mine;
		// Smaller copies of the honeycomb live inside the large shapes, as in a fractal.
		float fine = comb(q * 3.0 + vec2(drift * 0.6, 0.0)) * clear * (1.0 - 0.8 * own);
		float dust = comb(q * 9.0 - vec2(drift * 1.2, 0.0)) * smoothstep(0.25, 0.7, rim);
		clear = mix(clear, 1.0, own);
		float body = smoothstep(mix(0.45, 0.12, full) - 0.25 * swell, mix(1.05, 0.75, full), s + 0.30 * fine) * clear;
		float edge = bump((s + 0.30 * fine - 0.16 + 0.25 * swell) * 9.0) * clear;
		vec3 hue = pal(0.08 + k * (0.45 + 0.25 * dance) + s * 0.13 + clock * 0.012 + 0.05 * sin(q.y + clock * 0.05) - 0.30 * own);
		hue *= 1.15 - 0.60 * dot(hue, vec3(0.3, 0.6, 0.1));  // yellow and green are glaring enough
		float lit = 0.62 + 0.18 * swell + (0.30 * fine + 0.16 * dust) * smoothstep(0.08, 0.35, rim);
		// Swells of light that run out of the depth, or arms and webs would seem to stand still.
		lit *= mix(0.60 + 0.12 * full, 0.95, own) + 0.32 * cos(4.0 * q.x + 3.2 * drift);
		float a = clamp(body * 0.42 + edge * 0.30, 0.0, 1.0);
		sum += open * a * mix(hue, vec3(0.9, 0.85, 1.0), edge * 0.25) * lit * (1.30 - 1.05 * k);
		// In quiet music the gaps are black, instead of a view of the bands behind.
		open *= (1.0 - a) * (1.0 - 0.45 * (1.0 - full) * smoothstep(0.1, -0.7, s) * clear);
	}
	vec3 haze = pal(0.16 + clock * 0.012) * (0.012 + 0.035 * full);
	ALBEDO = display((sum * 1.25 + haze * open) * share_of(WHERE, glowing(sum)));
}

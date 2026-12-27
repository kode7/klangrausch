shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "night.gdshaderinc"
#include "water.gdshaderinc"
uniform float thrust = 0.5;

varying vec2 place;
varying vec3 at;

void vertex() {
	place = VERTEX.xz;
	Sea s = sea_at(place, on_water(place));
	VERTEX.y += s.h + s.rise;
	// The tops lean over before they fall.
	VERTEX.xz += to_world(vec2(0.0, -1.0)) * max(s.h, 0.0) * s.crest * 0.35;
	VERTEX.z -= 0.14 * max(ride, 0.0) * smoothstep(0.3, 0.9, s.crest) * smoothstep(3.0, 5.5, length(place));
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float ripples(vec2 q) {
	return noise2(q * vec2(1.1, 2.3) + vec2(clock * 0.21, clock * 0.50)) + 0.5 * noise2(q * vec2(2.9, 5.1) + vec2(-clock * 0.42, clock * 0.93));
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz;
	vec3 v = normalize(at - eye);
	float far = length(at - eye);
	vec2 q = on_water(place);
	Sea s = sea_at(place, q);
	// Small ripples, as long as there are enough pixels for them.
	float grain = 1.0 / (1.0 + far * far * 0.0016);
	vec2 e = vec2(0.05, 0.0);
	float here = ripples(q);
	vec2 small = (vec2(ripples(q + e.xy), ripples(q + e.yx)) - here) / e.x * 0.040 * grain * (0.35 + 0.65 * (1.0 - hush));
	float traced = 0.0;
	for (int i = 0; i < TRACES; i++) {
		vec4 t = traces[i];
		if (t.w <= 0.0) continue;
		vec2 to = q - t.xy;
		float d = length(to), ring = d - 0.55 * t.z - 0.1;
		float fade = t.w * smoothstep(4.0, 0.6, t.z) * smoothstep(0.0, 0.25, t.z);
		traced += fade * (exp(-d * d * 4.0) * 0.55 + bump(ring * 8.0) * 0.40 * exp(-t.z * 0.8));
		small += to / max(d, 0.01) * bump(ring * 6.0) * 0.18 * fade * exp(-t.z);
	}
	vec2 slope = s.slope + small;
	vec3 n = normalize(vec3(-slope.x, 1.0, -slope.y));
	if (dot(n, v) > -0.02) n = normalize(n - v * (dot(n, v) + 0.02));
	vec3 r = reflect(v, n);
	r.y = abs(r.y) + 0.004;
	r = normalize(r);
	float fresnel = 0.03 + 0.97 * pow(clamp(1.0 + dot(v, n), 0.0, 1.0), 5.0);
	vec3 c = night * 0.10 * (1.0 - hush * 0.6);
	c += sky_colour(r) * fresnel * 0.85;
	// The moon in the water: close by a mirror, farther out a road of light.
	float mirror = exp(-far * 0.045);
	c += moonlight(r) * fresnel * mirror * 1.5;
	vec2 flat_r = normalize(r.xz), flat_m = normalize(moon.xz + vec2(1e-4, 0.0));
	float turn = flat_r.x * flat_m.y - flat_r.y * flat_m.x;
	float strip = floor(log(far + 1.0) * 9.0);
	turn += slip * step(1.0 - 0.7 * slip, hash2(vec2(strip, seed + 4.0))) * (hash2(vec2(strip + 3.0, seed + 6.0)) - 0.5) * 0.5;
	float ahead = dot(flat_r, flat_m) > 0.0 ? 1.0 : 0.0;
	float road = ahead * bump(turn / (large * 0.75 + 0.02)) * exp(-abs(r.y - moon.y) * 1.6);
	vec2 g = vec2(turn * 60.0, log(far + 0.5) * 34.0);
	float shards = noise2(g * vec2(0.55, 1.0) + vec2(0.0, clock * 1.3)) * 0.6 + noise2(g * vec2(1.3, 2.1) - vec2(clock * 0.7, clock * 2.1)) * 0.4;
	shards = smoothstep(0.44, 0.80, shards + 0.10 * road);
	c += mix(vec3(0.86, 0.94, 1.0), glow, 0.35) * road * (0.10 + 0.95 * shards) * lit * (1.0 - 0.5 * mirror) * 0.8;
	// Foam is a net that tears: bright where two noises are equal. The glider draws two threads of it.
	float wake = bump((abs(place.x) - 1.9 - 0.10 * place.y) * 2.6) * smoothstep(0.2, 2.5, place.y) * exp(-max(place.y, 0.0) * 0.07) * 0.75;
	float foam = s.foam + wake * (0.4 + 0.6 * thrust);
	vec2 f = q + 0.35 * vec2(noise2(q * 1.3 + 3.0), noise2(q * 1.3 + vec2(9.0, clock * 0.2)));
	float edge = noise2(q * 3.1 + vec2(0.0, clock * 0.4)) * 0.55 + noise2(q * 8.3 - vec2(clock * 0.3, 0.0)) * 0.45;
	float net = 1.0 - abs(noise2(f * 2.6 + vec2(0.0, clock * 0.16)) - noise2(f * 2.6 + vec2(17.0, -clock * 0.13))) * 2.2;
	float net2 = 1.0 - abs(noise2(f * 7.4 + 31.0) - noise2(f * 7.4 + vec2(5.0, clock * 0.3))) * 2.2;
	float thin = 0.93 - 0.55 * min(foam, 1.0);
	float lace = smoothstep(thin, thin + 0.16, net * 0.62 + net2 * 0.38) * smoothstep(0.0, 0.25, foam) * (0.45 + 0.75 * edge);
	// What lives in the water lights up where it is stirred.
	float haze = exp(-far * 0.010);
	float through = clamp(s.h + s.crest * smoothstep(1.5, 7.0, ride), 0.0, 1.0) * clamp(0.5 + 0.5 * dot(normalize(v.xz), moon.xz), 0.0, 1.0);
	c += glow * through * through * (0.10 + 0.55 * s.crest) * haze * (0.6 + 0.5 * a_groove);
	c += mix(glow, vec3(1.0), 0.30) * s.crest * s.crest * 0.75 * haze;
	c += mix(glow, vec3(0.9, 0.97, 1.0), 0.45) * lace * min(foam, 1.3) * 0.75;
	c += spark * bump((s.crest - 0.55) * 5.0) * 0.38 * haze * (0.4 + 0.6 * a_calm + 0.5 * torn);
	// After a drop lines of equal height run through the waves, as on a map of them.
	float level = s.h * 5.0 + s.rise * 1.5, lines = abs(fract(level) - 0.5) / max(fwidth(level), 0.02);
	c += spark * (1.0 - smoothstep(0.6, 1.8, lines)) * max(torn, 0.35 * smoothstep(3.0, 8.0, ride)) * smoothstep(0.08, 0.35, s.h + 0.25 * abs(s.rise)) * 0.8 * haze;
	// The higher the ridden wave, the more of these lines run down its face: one sees how high one is.
	float tall = smoothstep(1.2, 5.0, ride) * smoothstep(0.05, 0.40, abs(s.rise - ride));
	float steps_down = s.rise * 1.25 + clock * 0.25, w = fwidth(steps_down), near_line = abs(fract(steps_down) - 0.5);
	float drawn = (1.0 - smoothstep(0.02 + 0.5 * w, 0.02 + 1.8 * w, near_line)) * smoothstep(0.7, 0.2, w) + 0.10 * bump(near_line * 7.0);
	c += mix(glow, spark, clamp(s.rise / 11.0, 0.0, 1.0)) * drawn * tall * smoothstep(0.15, 0.8, s.rise) * 1.1 * haze;
	c += mix(night, glow, 0.35) * clamp(s.rise / 9.0, 0.0, 1.0) * tall * (0.10 + 0.22 * here) * haze;
	// Tiny lights drift in the water all around, more of them where it was stirred.
	vec2 cell = floor(q * 1.7), off = fract(q * 1.7) - 0.5;
	float who = hash2(cell);
	off += 0.32 * vec2(sin(who * 91.0 + clock * 0.4), cos(who * 57.0 + clock * 0.33));
	float dot_size = clamp(far * 0.004, 0.035, 0.30);
	c += mix(glow, spark, step(0.9, fract(who * 7.0))) * bump(length(off) / dot_size) * step(0.62, who) * (0.035 / dot_size) * (0.5 + 0.5 * sin(clock * 1.3 + who * 80.0)) * smoothstep(60.0, 12.0, far) * (0.55 + 0.45 * a_groove) * (1.0 - 0.5 * hush);
	// The light of the glider on the water.
	vec2 below = place / vec2(2.9, 2.0);
	c += glow * exp(-dot(below, below) * 0.9) * (0.10 + 0.16 * thrust) * (0.4 + 0.9 * edge);
	c += spark * exp(-length((vec2(abs(place.x), place.y) - vec2(0.62, 2.2)) * vec2(1.6, 0.7))) * thrust * 0.32 * (0.4 + edge);
	c += glow * traced * 0.9;
	c += glow * lit_by_hand(normalize(at - a_centre), 30.0) * 0.16 * (0.5 + edge);
	// The horizon lies in haze, there is no edge.
	vec3 air = sky_colour(normalize(vec3(v.x, 0.012, v.z)));
	c = mix(c, air, smoothstep(40.0, 205.0, far) * 0.92);
	c = attuned(c, 0.08);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

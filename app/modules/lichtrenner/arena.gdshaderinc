// Shared by everything in the light-cycle city: haze, and the sun that stays where it is.
#include "res://shaders/common.gdshaderinc"
uniform vec2 sun = vec2(0.0, -1.0);  // its direction as seen from the rider, who turns
uniform float ring = 0.0;  // runs from 0 to 1 between two beats
uniform vec2 dance = vec2(0.0);  // swings with even beats, with odd beats
uniform float high = 0.15;  // how high the sun stands
uniform float crouch = 0.0;  // before a drop the city ducks
uniform vec3 surge = vec3(1e3, 0.0, 0.0);  // and rises where the ring of the drop has come: its radius, how low it finds the city, light
uniform float narrow = 0.0;  // the edge of the view closes while the ride turns
uniform float joy = 0.0;  // the listener goes along with the music
const vec3 MINE = vec3(1.0, 0.60, 0.16);  // what the listener lights
// How much taller a block is right now; half of the city moves on each beat. `info`: height, chance, band.
float hop(vec4 info) {
	return 1.0 + min((0.35 + 2.6 * spec_calm(info.z)) * (info.y < 0.5 ? dance.x : dance.y) / info.x, 0.5);
}
// What a block has left of its height, so far away from the rider.
float stand(float away) {
	return (1.0 - crouch) * (1.0 - surge.y * smoothstep(surge.x - 26.0, surge.x, away) + 0.3 * surge.y * bump((surge.x - 38.0 - away) / 14.0));
}
float front(float away) { return surge.z * bump((away - surge.x) / (3.0 + 0.05 * surge.x)); }
// Light of a dancer, in broad slow waves outwards.
float merry(float away) { return joy * (0.42 + 0.30 * sin(away * 0.11 - a_phase * 0.7)); }
// `v`: as seen from between the eyes, so that both see the same.
float in_view(vec3 v) { return mix(1.0, smoothstep(0.72, 0.90, -normalize(v).z), narrow); }
// Light of a hand on what lies there. It runs away from the listener in slow waves.
float hand_wave(vec3 at) {
	float away = length(at);
	return lit_by_hand(at / away, 7.0) * (0.62 + 0.38 * sin(away * 0.24 - a_phase * 2.4));
}
vec3 haze_at(vec3 d, vec2 to) {
	float to_sun = pow(max(dot(normalize(d.xz + 1e-5), to), 0.0), 3.0);
	vec3 low = mix(vec3(0.030, 0.012, 0.085), vec3(0.34, 0.045, 0.22), to_sun * (0.75 + 0.25 * a_calm));
	return mix(low, vec3(0.004, 0.003, 0.018), smoothstep(-0.05, 0.42, abs(d.y)));
}
vec3 haze(vec3 d) { return haze_at(d, sun); }
vec3 sunlight_at(vec3 d, vec2 to, float soft) {
	vec3 s = normalize(vec3(to.x, high, to.y));
	float swing = dance.x + dance.y, size = 0.27 + 0.6 * max(high - 0.15, 0.0) + 0.02 * a_calm + 0.020 * swing;
	float r = acos(clamp(dot(d, s), -1.0, 1.0)) / size, y = (d.y - s.y) / size;
	float bars = smoothstep(-0.12, 0.12, sin(y * 21.0 + a_phase * 0.6 - 1.3 * swing) + 0.95 + y * 1.7);
	vec3 c = mix(vec3(0.80, 0.03, 0.26), vec3(0.95, 0.36, 0.04), smoothstep(-0.8, 0.9, y)) * smoothstep(1.0 + soft, 1.0 - soft, r) * bars * 0.62;
	c += vec3(0.95, 0.22, 0.30) * bump((r - 1.0 - 1.7 * ring) * 9.0) * (1.0 - ring) * (1.0 - ring) * 0.20;
	return c + vec3(0.75, 0.10, 0.38) * exp(-max(r - 1.0, 0.0) * 2.8) * 0.22 * (0.7 + 0.5 * a_calm);
}
vec3 sunlight(vec3 d) { return sunlight_at(d, sun, length(fwidth(d)) * 3.0 + 0.006); }
// The face of a block. `info`: height, chance, band. `px`: size of a pixel there in metres.
// `mine`: how much light of the listener falls on it.
vec3 facade(vec2 p, vec2 half_size, float up, float top, vec4 info, float px, float mine) {
	vec2 e2 = half_size - abs(p);  // less than 0 where edges are smoothed: there exp() would blaze
	float e = max(min(e2.x, e2.y), 0.0), wide = max(0.05, px * 0.8);
	float line = smoothstep(wide + px, wide - px * 0.3, e) * min(1.0, 0.10 / px);
	vec3 tint = info.y < 0.62 ? vec3(0.02, 0.55, 1.0) : (info.y < 0.86 ? vec3(0.45, 0.12, 1.0) : vec3(1.0, 0.10, 0.42));
	vec3 c = tint * (line * (0.85 + 0.3 * a_calm) + exp(-e * 2.4) * 0.05);
	// Level meter on the walls.
	float level = spec(info.z) * info.x * 0.92;
	float row = abs(fract(up / 0.9) - 0.5) * 0.9;
	float lamp = smoothstep(0.10 + px, 0.10 - px * 0.5, row) * min(1.0, 0.5 / px) * step(0.45, e2.x) * (1.0 - top);
	float lit = smoothstep(level + 0.4, level - 0.4, up);
	c += MINE * mine * (line * 0.6 + lamp * 0.55 + exp(-e * 0.9) * 0.10 + 0.03);
	return c + mix(tint, vec3(1.0, 0.35, 0.25), smoothstep(0.55, 1.0, up / info.x)) * lamp * (0.015 + lit * (0.10 + 0.45 * spec_calm(info.z)));
}
// Lines on the ground at `w`.
uniform vec2 rider;
uniform float block = 36.0;
uniform float street = 5.0;
float stripe(vec2 d, vec2 px, float wide) {
	vec2 half_wide = max(vec2(wide), px * 0.55);
	vec2 l = smoothstep(half_wide + px * 0.7, half_wide - px * 0.7, d) * min(vec2(1.0), wide * 1.8 / px);
	return max(l.x, l.y);
}
vec3 street_lines(vec2 w, vec2 px, vec2 from, float beat) {
	float cell = block / 16.0;
	float fine = stripe(abs(fract(w / cell + 0.5) - 0.5) * cell, px, 0.011);
	vec2 mid = abs(fract(w / block + 0.5) - 0.5) * block;
	// Kerbs along the streets, interrupted where streets cross.
	vec2 kerb = abs(mid - street);
	kerb += 50.0 * step(mid.yx, vec2(street - 0.02));
	float edge = stripe(kerb, px, 0.07), halo = exp(-min(kerb.x, kerb.y) * 2.2);
	float wave = bump((length(w - from) - 3.0 - 75.0 * beat) / (1.2 + 5.0 * beat)) * (1.0 - beat) * (1.0 - beat);
	vec3 cyan = vec3(0.02, 0.62, 1.0), violet = vec3(0.42, 0.10, 1.0);
	return mix(violet, cyan, 0.35) * fine * (0.16 + 0.9 * wave) + cyan * edge * (0.75 + 0.35 * a_calm) + cyan * halo * (0.045 + 0.10 * wave)
		+ MINE * (front(length(w - from)) * (0.12 + 1.2 * fine + edge) + merry(length(w - from)) * (0.02 + 0.8 * fine + 0.5 * halo));
}

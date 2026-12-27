// Shared by everything in the light-cycle city: haze, the sun that stays where it is, and the
// hills of open country, a net of triangles that begins where the houses end.
#include "res://shaders/common.gdshaderinc"
uniform vec2 sun = vec2(0.0, -1.0);  // its direction as seen from the rider, who turns
uniform float ring = 0.0;  // runs from 0 to 1 between two beats
uniform vec2 dance = vec2(0.0);  // swings with even beats, with odd beats
uniform float high = 0.15;  // how high the sun stands
uniform float crouch = 0.0;  // before a drop the city ducks
uniform vec3 surge = vec3(1e3, 0.0, 0.0);  // and rises where the ring of the drop has come: its radius, how low it finds the city, light
uniform float narrow = 0.0;  // the edge of the view closes while the ride turns
uniform float dusk = 0.0;  // the colours of the evening drift over minutes
uniform float joy = 0.0;  // the listener goes along with the music
const vec3 MINE = vec3(1.0, 0.60, 0.16);  // what the listener lights
// How much taller a block is right now; half of the city moves on each beat. `info`: height, chance, band.
float hop(vec4 info) {
	return 1.0 + min((0.35 + 2.6 * spec_calm(info.z)) * (info.y < 0.5 ? dance.x : dance.y) / info.x, 0.5);
}
// What a block has left of its height, so far away from the rider. In the distance it grows out of the ground.
float stand(float away) {
	return mix(0.02, 1.0, smoothstep(146.0, 112.0, away)) * (1.0 - crouch) * (1.0 - surge.y * smoothstep(surge.x - 26.0, surge.x, away) + 0.3 * surge.y * bump((surge.x - 38.0 - away) / 14.0));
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
	float side = dot(normalize(d.xz + 1e-5), to), y = abs(d.y), near = max(side, 0.0);
	float half_way = bump((1.0 - side) * 0.85), warm = near * near * near * (0.75 + 0.25 * a_calm);
	// From the ground up: embers, rose, violet, night.
	vec3 c = mix(vec3(0.003, 0.003, 0.020), mix(vec3(0.020, 0.012, 0.090), vec3(0.100, 0.018, 0.200), half_way), exp(-y * 3.2));
	c += mix(vec3(0.34, 0.020, 0.150), vec3(0.24, 0.020, 0.260), dusk) * (0.10 * half_way + 0.75 * warm) * exp(-y * 5.0);
	return c + mix(vec3(0.62, 0.105, 0.020), vec3(0.60, 0.045, 0.090), dusk) * warm * near * near * exp(-y * 15.0) * 0.75;
}
vec3 haze(vec3 d) { return haze_at(d, sun); }
// The sun and its light on the air. The fourth value tells how much of the sky it hides.
vec4 sunlight_at(vec3 d, vec2 to, float soft) {
	vec3 s = normalize(vec3(to.x, high, to.y));
	float swing = dance.x + dance.y, size = 0.27 + 0.6 * max(high - 0.15, 0.0) + 0.02 * a_calm + 0.020 * swing;
	float r = acos(clamp(dot(d, s), -1.0, 1.0)) / size, y = (d.y - s.y) / size;
	// Sinking slats. The lower one lies, the thinner it is, and each opens with a tone of its own.
	float deep = clamp((0.42 - y) / 1.42, 0.0, 1.0), slat = abs(fract((0.42 - y) * 6.2 - a_phase * 0.05 + 0.10 * swing) - 0.5) * 2.0;
	float gap = step(0.001, deep) * (0.10 + 0.62 * deep) * (0.75 + 0.55 * spec_calm(0.05 + 0.75 * deep)), fine = soft * 12.4;
	float disc = smoothstep(1.0 + soft, 1.0 - soft, r) * (1.0 - smoothstep(fine, -fine, slat - gap) * min(1.0, 0.5 / fine));
	vec3 c = mix(mix(vec3(0.86, 0.02, 0.20), vec3(1.0, 0.17, 0.05), smoothstep(-0.9, 0.0, y)), vec3(1.0, 0.50, 0.06), smoothstep(-0.1, 0.9, y)) * disc * 0.78;
	c += vec3(0.95, 0.22, 0.30) * bump((r - 1.0 - 1.7 * ring) * 9.0) * (1.0 - ring) * (1.0 - ring) * 0.20;
	return vec4(c + vec3(0.80, 0.09, 0.22) * exp(-max(r - 1.0, 0.0) * 2.8) * 0.20 * (0.7 + 0.5 * a_calm) * (1.0 - disc), disc);
}
vec4 sunlight(vec3 d) { return sunlight_at(d, sun, length(fwidth(d)) * 3.0 + 0.006); }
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
// --- Open country. Its hills stand on the corners of a net, eight to a block, streets stay flat.
const float CELL = 4.5;
uniform sampler2D land : filter_linear, repeat_disable;  // how high the hills of a block are, 0 where houses stand
uniform vec2 origin = vec2(0.0);  // the crossing that is (0, 0) at the moment
float country(vec2 w) { return textureLod(land, (w / block + 4.0) / 9.0, 0.0).r; }
// A corner of the net like a house: height, chance, band. So it can dance like one.
vec3 peak(vec2 c) {
	vec2 m = mod(c, 8.0), e = min(m, 8.0 - m), lot = floor(c / 8.0) + 4.0;
	if (min(e.x, e.y) < 1.5 || any(lessThan(lot, vec2(0.0))) || any(greaterThan(lot, vec2(8.0)))) return vec3(0.0);
	vec2 rise = smoothstep(0.9, 3.7, e);
	float x = hash2(mod(c + origin * 8.0, 256.0) + 17.0);
	return vec3(texelFetch(land, ivec2(lot), 0).r * rise.x * rise.y * (0.30 + 0.95 * x), fract(x * 57.0), 0.04 + 0.8 * fract(x * 917.0));
}
float risen(vec2 c) {
	vec3 p = peak(c);
	return p.x < 0.01 ? 0.0 : p.x * hop(vec4(p, 0.0)) * stand(length(c * CELL - rider));
}
// Metres to the next line of the net. `who`: the triangle.
float net(vec2 w, out vec2 who) {
	vec2 q = w / CELL, c = floor(q), f = q - c, g = min(f, 1.0 - f);
	float s = mod(c.x + c.y, 2.0) < 0.5 ? f.x - f.y : f.x + f.y - 1.0;
	who = c + (s > 0.0 ? 0.5 : 0.0);
	return min(min(g.x, g.y), abs(s) * 0.7071) * CELL;
}
float beat_wave(float away, float beat) { return bump((away - 3.0 - 75.0 * beat) / (1.2 + 5.0 * beat)) * (1.0 - beat) * (1.0 - beat); }
// The face of a hill. `n` and `to`, the way to the sun, in the same directions.
vec3 slope(vec2 w, float up, vec3 n, vec2 to, float px, float mine) {
	vec2 who;
	float e = net(w, who), wide = max(0.05, px * 0.8), x = hash2(mod(who + origin * 8.0, 256.0) + 5.0);
	float line = smoothstep(wide + px, wide - px * 0.3, e) * min(1.0, 0.10 / px), tall = smoothstep(0.0, 17.0, up);
	vec3 tint = mix(vec3(0.42, 0.05, 1.0), vec3(1.0, 0.05, 0.40), clamp(tall * 1.2 + 0.5 * (x - 0.5), 0.0, 1.0));
	float sunny = max(dot(n, normalize(vec3(to.x, 0.3, to.y))), 0.0), tone = spec_calm(0.04 + 0.8 * fract(x * 31.0));
	vec3 c = mix(vec3(0.007, 0.003, 0.030), vec3(0.044, 0.003, 0.034), 0.7 * x + 0.3 * tall) * (0.35 + 0.65 * smoothstep(0.0, 7.0, up)) + vec3(0.36, 0.042, 0.022) * sunny * (0.25 + 0.75 * tall);
	c += tint * (tone * tone * tone * 0.26 + exp(-e * 2.2) * 0.03);
	return c + tint * line * (0.62 + 0.25 * a_calm + 0.8 * beat_wave(length(w - rider), ring)) + MINE * mine * (0.7 * line + exp(-e * 0.9) * 0.10 + 0.04);
}
vec3 street_lines(vec2 w, vec2 px, vec2 from, float beat) {
	float cell = block / 16.0;
	float fine = stripe(abs(fract(w / cell + 0.5) - 0.5) * cell, px, 0.011);
	vec2 mid = abs(fract(w / block + 0.5) - 0.5) * block;
	// Kerbs along the streets, interrupted where streets cross.
	vec2 kerb = abs(mid - street);
	kerb += 50.0 * step(mid.yx, vec2(street - 0.02));
	float edge = stripe(kerb, px, 0.07), halo = exp(-min(kerb.x, kerb.y) * 2.2);
	float wave = beat_wave(length(w - from), beat);
	vec3 cyan = vec3(0.02, 0.62, 1.0), violet = vec3(0.42, 0.10, 1.0);
	// Out in the country there are no kerbs, and the net of the hills runs on across the street.
	vec2 who;
	float wild = smoothstep(1.0, 6.0, country(w)), p = max(px.x, px.y), wide = max(0.035, p * 0.6);
	float mesh = wild < 0.01 ? 0.0 : smoothstep(wide + p, wide - p * 0.3, net(w, who)) * min(1.0, 0.07 / p) * wild;
	fine *= 1.0 - wild;
	edge *= 1.0 - wild;
	halo *= 1.0 - wild;
	return mix(violet, vec3(1.0, 0.06, 0.55), 0.55) * mesh * (0.42 + 0.9 * wave) + mix(violet, cyan, 0.35) * fine * (0.16 + 0.9 * wave) + cyan * edge * (0.75 + 0.35 * a_calm) + cyan * halo * (0.045 + 0.10 * wave)
		+ MINE * (front(length(w - from)) * (0.12 + 1.2 * fine + edge) + merry(length(w - from)) * (0.02 + 0.8 * fine + 0.5 * halo + 0.6 * mesh));
}
// --- The range on the horizon, so far off that it only turns. Every tone lifts its own part of it, the
// low ones next to the sun, the high ones behind the listener. `i` around, `j` from its foot to the back.
const float PEAKS = 120.0;
float ridge(float i, float j) {
	float a = abs(mod(i / PEAKS + 0.5, 1.0) - 0.5) * 2.0, x = hash2(vec2(mod(i, PEAKS) + 3.0, j * 7.0 + 2.0));
	float row = j < 0.5 ? 0.0 : (j < 1.5 ? 0.42 : (j < 2.5 ? 0.24 : (j < 3.5 ? 0.74 : (j < 4.5 ? 0.5 : 1.0))));
	return row * (7.0 + 25.0 * x) * (0.20 + 0.80 * smoothstep(0.06, 0.34, a)) * (0.80 + 0.75 * spec_calm(0.04 + 0.8 * a)) * (1.0 - 0.45 * crouch);
}
vec3 range_face(float line, float x, float tall, vec3 air) {
	return air * (0.20 + 0.16 * x) + mix(vec3(0.45, 0.05, 0.85), vec3(1.0, 0.07, 0.34), tall) * line * (0.30 + 0.12 * a_calm);
}

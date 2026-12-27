shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://shaders/common.gdshaderinc"
#include "ice.gdshaderinc"
varying vec3 at;

void vertex() { at = VERTEX; }

vec3 moon(vec3 d, vec3 to, float size, vec3 tint, vec3 sun, float own, inout float cover) {
	vec3 u = normalize(cross(vec3(0.0, 1.0, 0.0), to)), w = cross(to, u);
	vec2 p = vec2(dot(d, u), dot(d, w)) / sin(size);
	float r = length(p), px = fwidth(p.x);
	if (dot(d, to) < 0.0 || r > 1.6) return vec3(0.0);
	float disc = smoothstep(1.0 + px, 1.0 - px, r);
	vec3 n = u * p.x + w * p.y - to * sqrt(max(1.0 - r * r, 0.0));
	vec3 q = (u * p.x + w * p.y + to * (1.0 - sqrt(max(1.0 - r * r, 0.0)))) * 2.0 + own * 11.0;
	// Plains, craters with a bright rim, and long bright cracks: a world of ice as well.
	float land = noise3(q * 1.3) * 0.6 + noise3(q * 3.4) * 0.3 + noise3(q * 8.0) * 0.1, bowls = 0.0;
	for (int k = 0; k < 2; k++) {
		vec3 g = q * (2.6 + 3.1 * float(k)), cell = floor(g);
		float who = hash3(cell + own);
		if (who > 0.45) { float l = length(fract(g) - 0.5) / (0.18 + 0.26 * who); bowls += (bump((l - 1.0) / 0.16) * 0.5 - 0.40 * smoothstep(1.0, 0.7, l)) * (1.0 - 0.4 * float(k)); }
	}
	float veins = smoothstep(0.035, 0.0, abs(noise3(q * 1.7 + 20.0) - noise3(q * 1.7 + 33.0)));
	float day = smoothstep(-0.12, 0.45, dot(n, sun));
	vec3 c = tint * (0.55 + 0.75 * land + 0.35 * bowls + 0.30 * veins) * (0.045 + 0.95 * day);
	cover = max(cover, disc);
	return c * disc + tint * exp(-max(r - 1.0, 0.0) * 5.5) * (1.0 - disc) * 0.20;
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 d = normalize(at);
	float up = max(d.y, 0.0);
	vec3 c = mix(low_down, high_up, smoothstep(0.0, 0.62, abs(d.y)));
	c *= 1.0 - 0.35 * hush;
	float cover = 0.0;
	vec3 sun = SUN;
	// The large one is the farthest: the others pass before it.
	float hides = 0.0;
	vec3 moons = moon(d, at_a, sizes.x, moon_a, sun, 1.0, cover);
	vec3 next = moon(d, at_b, sizes.y, moon_b, sun, 2.0, hides);
	moons = moons * (1.0 - hides) + next;
	cover = max(cover, hides);
	hides = 0.0;
	next = moon(d, at_c, sizes.z, moon_c, sun, 3.0, hides);
	moons = moons * (1.0 - hides) + next;
	cover = max(cover, hides);
	// Stars, but not in front of the moons.
	vec3 g = d * 80.0, cell = floor(g);
	float who = hash3(cell);
	vec3 off = fract(g) - 0.5 - 0.3 * (vec3(hash3(cell + 3.0), hash3(cell + 5.0), hash3(cell + 9.0)) - 0.5);
	c += mix(vec3(1.0), ice, 0.4) * step(0.955, who) * exp(-dot(off, off) * 70.0) * (0.35 + 0.65 * fract(who * 50.0)) * smoothstep(0.04, 0.35, d.y) * (1.0 - cover) * (0.75 + 0.25 * sin(clock * 2.0 + who * 400.0));
	// Northern lights: curtains that hang from the height each tone reaches.
	float a = atan(d.x, -d.z);
	a += 0.25 * noise3(vec3(1.4 * sin(a), 1.4 * cos(a), clock * 0.09)) + 0.09 * sin(a * 5.0 + clock * 0.13);
	vec2 fold = vec2(sin(a), cos(a));  // so that it closes behind the listener
	float x = 0.5 + 0.5 * sin(a * 3.0 + clock * 0.03), tall = 0.10 + 0.34 * spec_calm(0.04 + 0.85 * x) * (0.6 + 0.6 * a_wide) + 0.22 * open;
	float rays = 0.45 + 0.55 * noise3(vec3(fold * 42.0, clock * 0.55)), base = 0.13 + 0.05 * sin(a * 3.0 + clock * 0.11);
	float curtain = smoothstep(base - 0.015, base + 0.03, up) * exp(-max(up - base, 0.0) / tall * 2.4) * rays * smoothstep(0.25, 0.65, noise3(vec3(fold * 1.7 + 5.0, clock * 0.04)) + 0.25 * open);
	c += mix(mix(low_down * 2.6, ice, 0.25), glow, smoothstep(base, base + tall * 0.9, up)) * curtain * (0.55 + 0.35 * a_calm) * (1.0 - 0.75 * hush) * (1.0 - cover);
	// Ice in the air draws a ring around the large moon.
	float halo = acos(clamp(dot(d, at_a), -1.0, 1.0)) - 0.195 - sizes.x;
	c += mix(moon_a, glow, smoothstep(0.02, -0.02, halo)) * bump(halo / 0.012) * 0.11 * (1.0 + open) * smoothstep(0.0, 0.1, d.y);
	c = c * (1.0 - cover) + moons;
	c = attuned(c, 0.06);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

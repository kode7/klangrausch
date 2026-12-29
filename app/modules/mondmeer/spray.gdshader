shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
#include "res://shaders/common.gdshaderinc"
#include "night.gdshaderinc"
#include "water.gdshaderinc"
const int SPLASHES = 5;
const int FISH = 6;
const float DROPS = 60.0;  // that fall from each dolphin
#include "leap.gdshaderinc"
uniform vec4 splashes[SPLASHES];  // age, how hard, a number of its own
uniform float speed = 5.0;
uniform float sea_level = -3.0;
uniform float thrust = 0.5;
varying vec2 spot;
varying float shine;
varying float kind;

// Where a wave breaks, drops fly up on both sides of the glider and stay behind. The first few
// ribbons are the flames of the two engines.
void vertex() {
	float n = VERTEX.z;
	spot = vec2(VERTEX.x * 2.0 - 1.0, VERTEX.y);
	vec4 e;
	if (n < 1.5) {
		kind = 1.0;
		float side = n * 2.0 - 1.0, long = 0.55 + 1.05 * thrust;
		vec3 a = vec3(side * 0.62, 0.0, 1.22), b = a + vec3(side * 0.04, -0.05, long);
		vec3 p = mix(a, b, VERTEX.x);
		p.y += sea_level + 1.42 - 0.10;
		vec4 m = MODELVIEW_MATRIX * vec4(p, 1.0), t = MODELVIEW_MATRIX * vec4(b - a, 0.0);
		vec3 w = cross(normalize(t.xyz), normalize(m.xyz));
		e = m + vec4(normalize(w + vec3(1e-4)) * VERTEX.y * mix(0.13, 0.05, VERTEX.x), 0.0);
		shine = (0.5 + 0.7 * thrust) * (1.0 - 0.6 * hush);
	} else if (n < 1.5 + DROPS * float(FISH)) {
		// Drops that a leaping dolphin leaves behind.
		int i = int(mod(n, float(FISH)));
		vec4 l = leaps[i];
		kind = 0.0;
		float a = hash2(vec2(n * 0.713, 1.7 + l.w)), b = hash2(vec2(n * 0.391 + l.w, 3.1)), c = hash2(vec2(n * 0.577, 7.9 + l.w));
		float over = paces[i].y, some = mix(0.3, 0.44, over);  // 1: it leaps across the deck, with a splash at both ends
		float born = a < some ? l.y * 0.03 : (a > 1.0 - some ? l.y * 0.97 : l.y * b), t = l.x - born, ends = over * step(born, l.y * 0.031) + over * step(l.y * 0.969, born);
		vec3 drift = mix(ahead(i) * -speed, ahead(i) * -paces[i].x + vec3(0.0, 0.0, speed * 0.6), over);
		float turn = b * 6.28318;
		vec3 out_of = mix(vec3(b - 0.5, 0.0, c - 0.5) * 2.4, vec3(sin(turn), 0.0, cos(turn)) * (0.25 + 1.3 * (1.0 - c * c)), ends);
		vec3 p = leap(i, born) + (drift + out_of) * t + vec3(0.0, mix(0.8 + 2.6 * c, 1.6 + 4.2 * c, ends) * t - 3.6 * t * t, 0.0);
		vec4 m = MODELVIEW_MATRIX * vec4(p, 1.0);
		m.xy += spot * (0.012 + 0.024 * c * c) * (1.0 + 0.9 * ends) * clamp(-m.z * 0.30, 1.0, 3.0);
		shine = (1.0 + 0.6 * ends) * step(0.0, t) * smoothstep(1.1 + 0.4 * ends, 0.3, t) * step(fish[i].w - 0.1, p.y) * smoothstep(0.35, 0.9, -m.z) * step(0.001, l.y);
		e = m;
		if (shine <= 0.0) e = vec4(0.0, 0.0, 10.0, 1.0);
	} else {
		kind = 0.0;
		int i = int(mod(n, float(SPLASHES)));
		vec4 s = splashes[i];
		float a = hash1(n + 0.3), b = hash1(n + 5.1 + s.z * 17.0), c = hash1(n + 9.7), d = hash1(n + 3.3 + s.z * 7.0);
		float side = a < 0.5 ? -1.0 : 1.0, t = s.x - 0.05 * c;
		vec2 q = vec2(side * (1.7 + 7.0 * b * b), REEF - 0.3 + 0.8 * c);
		vec2 g = to_world(q);
		float up = (1.8 + 3.6 * d) * sqrt(s.y) * (0.65 + 0.6 * b);
		vec3 p = vec3(g.x + side * t * (0.3 + 0.9 * c), sea_level + 0.45 * s.y + up * t - 2.6 * t * t, g.y + speed * t);
		float size = (0.010 + 0.030 * c * c * c);
		vec4 m = MODELVIEW_MATRIX * vec4(p, 1.0);
		size *= clamp(-m.z * 0.30, 1.0, 3.0);
		m.xy += spot * size;
		shine = step(0.0, t) * smoothstep(1.5, 0.5, t) * step(sea_level, p.y) * min(s.y, 1.4) * smoothstep(0.35, 0.9, -m.z);
		e = m;
		if (shine <= 0.0) e = vec4(0.0, 0.0, 10.0, 1.0);
	}
	VERTEX = e.xyz;
	POSITION = PROJECTION_MATRIX * e;
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 c;
	if (kind > 0.5) {
		float a = spot.x * 0.5 + 0.5, w = 1.0 - spot.y * spot.y;
		c = mix(mix(vec3(1.0), spark, 0.55), spark, smoothstep(0.0, 0.5, a)) * w * w * (1.0 - a) * (0.75 + 0.25 * noise2(vec2(a * 9.0 - clock * 14.0, spot.y * 2.0))) * shine;
	} else {
		float d = dot(spot, spot);
		c = mix(glow, vec3(1.0), 0.45) * exp(-d * 3.4) * shine * 1.15;
	}
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

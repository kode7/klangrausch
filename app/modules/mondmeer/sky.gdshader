shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;
#include "res://shaders/common.gdshaderinc"
#include "night.gdshaderinc"

varying vec3 way;

void vertex() { way = VERTEX; }

vec3 stars(vec3 d) {
	vec3 c = vec3(0.0);
	for (int k = 0; k < 2; k++) {
		float many = k == 0 ? 34.0 : 71.0;
		vec3 p = d * many, i = floor(p);
		float h = hash3(i + float(k) * 17.0);
		if (h < 0.90) continue;
		vec3 at = i + 0.25 + 0.5 * vec3(hash3(i + 3.1), hash3(i + 5.7), hash3(i + 8.3));
		float r = length(cross(d, at)) / (k == 0 ? 0.055 : 0.050);
		float blink = 0.75 + 0.25 * sin(clock * (0.6 + 1.4 * hash3(i + 1.0)) + h * 90.0);
		c += mix(vec3(0.75, 0.88, 1.0), k == 0 ? spark : glow, 0.35 * hash3(i + 2.0)) * bump(r) * (h - 0.88) * (k == 0 ? 7.0 : 4.0) * blink;
	}
	return c;
}

void fragment() {
	vec3 eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz;
	if (gone(WHERE)) discard;
	vec3 d = normalize(way);
	vec3 c = sky_colour(d);
	float high = smoothstep(0.02, 0.20, d.y);
	vec2 p = on_moon(d);
	bool front_side = dot(d, moon) > 0.0;
	float free = front_side ? smoothstep(1.0, 1.8, length(p)) : 1.0;
	c += stars(d) * high * mix(1.0, free, lit) * (0.8 + 0.5 * hush);
	// The Milky Way stands behind the listener's back and overhead.
	float across = dot(d, normalize(vec3(0.62, 0.35, -0.25))), along = noise2(vec2(atan(d.x, d.z) * 2.0, d.y * 5.0) + 40.0);
	float way_of = bump(across * 4.2) * (0.45 + 0.55 * noise3(d * 5.0 + 2.0)) * (0.35 + 0.65 * smoothstep(0.30, 0.70, noise3(d * 11.0 + 8.0)));
	c += mix(glow, spark, along) * way_of * high * (0.13 + 0.10 * hush);
	c += stars(d.yzx) * bump(across * 3.4) * high * 0.7;
	// Thin veils drift past; close to the moon they catch its light.
	vec2 v = d.xz / (max(d.y, 0.0) + 0.16);
	float veil = noise2(v * vec2(0.7, 1.9) + vec2(clock * 0.012, 2.0)) * 0.6 + noise2(v * vec2(1.7, 4.4) + vec2(clock * 0.021, 7.0)) * 0.4;
	veil = smoothstep(0.42, 0.85, veil) * smoothstep(0.0, 0.10, d.y) * (1.0 - smoothstep(0.35, 0.9, d.y));
	float near = front_side ? exp(-length(p) * 0.38) : 0.0;
	vec3 m = moonlight(d);
	c += m * (1.0 - 0.5 * veil) + mix(night * 1.4, glow, 0.4) * veil * (0.10 + 0.75 * near * lit);
	c += lit_by_hand(d, 60.0) * glow * 0.10;
	c = attuned(c, 0.08);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

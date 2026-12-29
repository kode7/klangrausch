shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "fire.gdshaderinc"
// Smoke high above, lit from below, and all around, far away, the land burns.
uniform float stream = 0.0;
uniform float turn = 0.0;
varying vec3 at;
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre; }
void fragment() {
	if (gone(at)) discard;
	vec3 d = normalize(at);
	float y = abs(d.y);
	vec2 q = d.xz / (y + 0.30);
	float c = cloudy(vec3(q * 0.16, stream * 0.05)) * 0.65 + cloudy(vec3(q * 0.37 + 0.4, stream * 0.10)) * 0.35;
	vec3 sum = mix(salt[1], salt[0], 0.45) * smoothstep(0.40, 0.75, c) * smoothstep(0.02, 0.5, y) * (0.12 + 0.16 * power + 0.08 * inside);
	sum += salt[1] * 0.08 * exp(-y * 9.0);
	// The burning horizon: two rows of flames behind each other, and their image in the glass.
	if (y < 0.45) {
		vec2 way = normalize(rot(turn) * d.xz);
		if (d.y < 0.0) {  // the image wavers in the glass and is drawn out, so it is no mere copy
			float sway = cloudy(vec3(way * 2.2, y * 9.0 + stream * 0.22)) - 0.5;
			way += vec2(-way.y, way.x) * sway * smoothstep(0.0, 0.05, y) * 0.55;
			y *= 0.62;
		}
		for (int i = 0; i < 2; i++) {
			float k = float(i), fine = 1.9 - 0.8 * k;
			float a = cloudy(vec3(way * fine, y * (1.5 - 0.6 * k) - stream * (0.10 + 0.05 * k) + 0.37 * k)) - 0.5;
			float b = cloudy(vec3(way * fine * 2.7 + a * 0.3, y * 3.0 - stream * 0.30)) - 0.5;
			float land = cloudy(vec3(way * (0.45 + 0.2 * k), 0.17 + 0.4 * k)), tall = (0.045 + 0.085 * k + 0.13 * smoothstep(0.35, 0.7, land)) * (0.7 + 0.8 * power + 0.8 * spec_calm(0.06 + 0.4 * (0.5 + 0.5 * way.y))) * (1.0 - 0.5 * hush) + 0.05 * inside;
			float h = y / tall, field = 0.55 - h * 0.70 + a * (1.0 + 1.3 * h) + b * (0.5 + 0.8 * h);
			float dens = (0.62 * skin(field) + 0.34 * smoothstep(0.0, 0.9, field)) * smoothstep(2.4, 1.0, h);
			sum += burning(clamp(h * 0.5 + 0.22, 0.0, 1.0), dens, 1.0) * dens * (0.52 - 0.30 * k);
		}
		sum += mix(salt[1], salt[2], 0.35) * 0.20 * exp(-y * 9.0) * (0.6 + 0.6 * power);
	}
	// Full strength at the horizon itself, otherwise a straight edge runs all around.
	if (d.y < 0.0) sum *= 0.10 + 0.90 * exp(-y * 20.0);
	sum = attuned(sum * (1.0 - 0.4 * hush), 0.05);
	ALBEDO = display(sum * share_of(at, glowing(sum)));
}

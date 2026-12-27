shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "studio.gdshaderinc"
varying vec3 at;

void vertex() { at = VERTEX; }

// The dance floor is a meter as well: rings of tiles, each ring one part of the music.
void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz;
	vec3 v = at - eye;
	float far = length(v);
	v /= max(far, 0.001);
	float r = length(at.xz), a = atan(at.x, -at.z);
	float wide = 0.34, ring = floor(r / wide), many = max(floor(6.2831853 * (ring + 0.5) * wide / 0.40), 3.0);
	float turn = a / 6.2831853 + 0.5 + 0.5 / many * mod(ring, 2.0), tile = floor(fract(turn) * many);
	vec2 q = vec2((fract(turn * many) - 0.5) * 6.2831853 * r / many, (fract(r / wide) - 0.5) * wide);
	vec2 s = vec2(3.1415927 * r / many, wide * 0.5) - 0.007;
	float px = max(length(fwidth(at.xz)) * 0.7, 0.0004), d = rounded(q, max(s, vec2(0.01)), 0.022), in_tile = inside(d, px);
	float own = hash2(vec2(ring, tile) + 3.0);
	vec3 n = normalize(vec3(0.0, 1.0, 0.0) + vec3(sin(a), 0.0, -cos(a)) * 0.35 * smoothstep(-0.012, 0.0, d) * sign(q.y));
	vec3 c = mix(dark * 0.5, shell * 0.55 * (0.88 + 0.24 * own), in_tile) * light_on(at, n, v, 0.45);
	// Steps light tiles, whole ones, and the ones around them a moment later.
	vec2 mid = vec2(sin(6.2831853 * ((tile + 0.5 - 0.5 * mod(ring, 2.0)) / many - 0.5)), -cos(6.2831853 * ((tile + 0.5 - 0.5 * mod(ring, 2.0)) / many - 0.5))) * (ring + 0.5) * wide;
	float trod = 0.0;
	for (int i = 0; i < 6; i++) if (steps[i].w > 0.0) {
		float t = steps[i].z, l = length(mid - steps[i].xy);
		trod += steps[i].w * (bump(l / 0.24) * exp(-t * 1.6) + 0.8 * bump((l - 2.6 * t) / 0.30) * exp(-t * 2.2));
	}
	float loud = spec_calm(clamp(ring / 13.0, 0.0, 1.0)), lit = step(own, loud * 1.15 - 0.05);
	float pulse = hit(r * 1.0 + 0.4);
	vec3 tint = mix(lamp, lamp2, smoothstep(0.2, 0.9, fract(ring * 0.5 + own * 0.3)));
	float glass = in_tile * smoothstep(0.0, -0.05, d + 0.02);
	c += tint * glass * (0.05 + 0.32 * lit * a_calm + 0.25 * pulse * (0.4 + 0.6 * joy)) * (1.0 - 0.85 * hush);
	c += mix(lamp, vec3(1.0), 0.25) * trod * (0.65 * glass + 0.4 * (1.0 - in_tile));
	c *= smoothstep(7.5, 4.2, r) * (1.0 - 0.75 * open * smoothstep(3.5, 6.0, r));
	c = attuned(c, 0.08);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

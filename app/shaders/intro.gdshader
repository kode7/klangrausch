shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;
#include "common.gdshaderinc"
// The opening, told by scripts/intro.gd: a line of light runs around the listener, swings,
// becomes many, and out of them rises the name, as a relief made of nothing but lines.
uniform sampler2D name_tex : filter_linear, repeat_disable;  // tools/make_intro.py
uniform float t = 0.0;  // in beats
uniform float lines = 81.0;
const float FAR = 5.0, HALF = 0.62, TALL = 1.85, PITCH = 0.034;  // metres; HALF: angle to the end of the name
varying vec2 q;
varying flat vec3 tint;
varying float strength;

float ease(float a, float b, float x) { return smoothstep(a, b, x); }
vec3 place(float lon, float k, float own, out float light) {
	float open = ease(0.0, 1.0, (t - 7.0 - 0.035 * abs(k)) / 4.2), around = abs(lon) / PI;
	float rest = PITCH * k + 0.00003 * k * k * k;
	// The name. Each letter comes with its note, and overshoots a little.
	vec2 uv = vec2(lon / HALF, -rest / TALL * 2.0) * 0.5 + 0.5;
	vec3 relief = max(abs(uv.x - 0.5), abs(uv.y - 0.5)) < 0.5 ? textureLod(name_tex, uv, 0.0).rgb : vec3(0.0);
	float age = max(t - 10.0 - 5.0 * floor(relief.g * 10.0 + 0.5) / 10.0, 0.0);
	float rise = relief.r * (1.0 - exp(-age * 3.2) * cos(age * 5.0));
	float after = max(t - 16.0, 0.0), leave = clamp((t - 20.3 - 1.1 * own) / 2.7, 0.0, 1.0);
	// Around the name the lines keep still and dark, so that it can be read.
	float beside = smoothstep(0.75, 1.25, max(abs(lon) / HALF, abs(rest) / TALL * 2.6));
	// Swinging: the first line alone, then all together, calm again when the name stands.
	float loud = ease(4.0, 6.5, t) * mix(1.0, mix(0.04, 0.30, beside), ease(10.0, 13.5, t)) * (0.45 + 1.1 * a_calm);
	float swing = sin(lon * 9.0 + t * 1.9 + k * 0.16) * sin(lon * 4.0 - t * 1.1 + k * 0.07) + 0.4 * sin(lon * 17.0 - t * 2.6 + k * 0.31);
	float wave = exp(-pow((length(vec2(around, rest * 0.09)) - 0.10 - after * 0.26) * 8.0, 2.0)) * step(16.0, t) * exp(-after * 0.35) * beside;
	float r = FAR - 0.42 * swing * loud - 0.95 * rise - 0.5 * wave;
	float y = rest * open + 0.15 * swing * loud * mix(1.0, 0.5, open) + 0.045 * rise + 0.10 * wave * sin(k * 0.4);
	r *= 1.0 + 1.6 * leave * leave;
	y *= 1.0 + 2.4 * leave * leave;
	lon += (own - 0.5) * 0.9 * leave * leave;
	// Light. The line starts where the drop fell in, and its two ends meet behind the listener.
	float reach = ease(4.0, 8.0, t) * 1.12, first = k == 0.0 ? 1.0 : 0.0;
	light = mix(first, 0.13 + 0.06 * swing * loud, open) * step(4.0, t);
	light *= smoothstep(0.0, 0.03, reach - around) * mix(1.0, mix(0.28, 0.6, beside), ease(11.0, 16.0, t));
	light += 1.8 * first * exp(-pow((around - reach) * 26.0, 2.0)) * step(4.0, t) * (1.0 - open) * step(around, 1.0);
	light += clamp(rise, 0.0, 1.4) * (0.62 + 0.9 * exp(-after * 0.9) * step(16.0, t) + 0.25 * exp(-age * 1.4) * step(0.001, age)) + 0.55 * wave;
	light *= (1.0 - leave) * (1.0 - leave);
	return vec3(sin(lon) * r, y, -cos(lon) * r);
}
void vertex() {
	float k = VERTEX.z - floor(lines * 0.5), s = VERTEX.x * 2.0 - 1.0, own = hash1(VERTEX.z + 3.0), light, other;
	float lon = PI * (0.28 * s + 0.72 * s * s * s * s * s);  // finest where the name is
	vec3 p = place(lon, k, own, light), ahead = place(lon + 0.004, k, own, other) - p;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(INV_VIEW_MATRIX[3].xyz, 1.0)).xyz;
	vec3 across = cross(ahead, p - eye);
	across /= max(length(across), 1e-5);
	strength = light;
	tint = mix(vec3(0.05, 0.80, 1.0), vec3(1.0, 0.12, 0.55), 0.5 + 0.5 * sin(clamp(lon / HALF, -1.0, 1.0) * PI * 0.5) * cos(max(abs(lon) - HALF, 0.0) * 0.5));
	VERTEX = light > 0.003 ? p + across * VERTEX.y * 0.0045 * length(p - eye) * (0.55 + 0.45 * min(light, 1.0)) : vec3(0.0, -1e5, 0.0);
	q = vec2(VERTEX.x, VERTEX_ID % 2 == 0 ? -1.0 : 1.0);
}
void fragment() {
	float y = abs(q.y), px = clamp(fwidth(q.y), 0.01, 1.0);
	float core = smoothstep(0.30 + px, max(0.30 - px, 0.0), y) * min(1.0, 0.5 / px), halo = (1.0 - y) * (1.0 - y);
	vec3 c = mix(tint, vec3(1.0), 0.25 * clamp(strength, 0.0, 1.0)) * (core * 0.95 + halo * 0.35) * sqrt(max(strength, 0.0));
	ALBEDO = display(c);
}

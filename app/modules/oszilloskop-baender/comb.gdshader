shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
// The room behind the ribbons, a fullerene cage of which only the outlines are left: hair-thin
// lines that hang in the dark. Single ones come closer in waves, and with their own part of the
// sound. See _fullerene in main.gd.
const float RADIUS = 9.0;
uniform float clock = 0.0;
const float THIN = 0.004;  // metres to each side
varying vec3 at;
varying flat float own;
varying flat float five;
varying float lift;
varying float hand;
varying float across;
varying float light;
void vertex() {
	vec3 middle = CUSTOM0.xyz, axis = normalize(middle);
	own = COLOR.r;
	five = COLOR.g;
	// Each turns on the spot, once in one to four minutes, half of them the other way round.
	float turn = clock * mix(0.025, 0.10, fract(own * 7.3)) * (own > 0.5 ? 1.0 : -1.0);
	float co = cos(turn), si = sin(turn);
	vec3 r = VERTEX - middle, way = NORMAL;
	r = r * co + cross(axis, r) * si;
	way = way * co + cross(axis, way) * si;
	middle = grab * middle * RADIUS;
	// Two trains of waves run around the room and pass through each other.
	float a = atan(middle.x, -middle.z);
	float one = sin(a * 3.0 + middle.y * 0.55 - a_phase * 1.5 + length(middle.xz) * 0.5);
	float two = sin(a * 2.0 - middle.y * 0.8 + a_phase * 1.05 + length(middle.xz) * 0.7);
	float wave = smoothstep(0.1, 1.0, one) * 0.75 + smoothstep(0.35, 1.0, two) * 0.6;
	float note = spec(0.05 + own * 0.85);
	hand = lit_by_hand(normalize(middle), 14.0);
	lift = wave * (0.55 + 0.9 * a_calm) + 0.25 * five * a_calm;
	float nearer = lift + note * note * 0.55 + a_beat * 0.13 * (0.4 + wave) + five * 0.23 * a_beat + hand * 0.9;
	vec3 p = middle + grab * r * RADIUS;
	p *= 1.0 - nearer * 1.15 / RADIUS;
	at = p;
	// The line faces the eye. Thinner than a pixel it would break up into dots: then it stays
	// about that wide and gives less light instead.
	vec3 eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
	vec3 to = eye - p;
	float pixel = 2.0 * length(to) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float wide = max(THIN, pixel * 1.1);
	light = THIN / wide;
	across = CUSTOM0.w;
	p += normalize(cross(grab * way, to)) * across * wide;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p + a_centre, 1.0)).xyz;
}
void fragment() {
	vec3 colour = mix(pal(0.58 + at.y * 0.035 + a_phase * 0.015) * 0.6 + vec3(0.10, 0.14, 0.34), vec3(1.0, 0.62, 0.40), 0.55 * five);
	float soft = 1.0 - across * across;
	vec3 c = colour * (0.38 + 0.20 * own + 0.42 * smoothstep(0.0, 1.4, lift) + 0.9 * hand) * (0.8 + 0.4 * a_calm);
	ALBEDO = display(c * share_of(at, 0.4)) * soft * light * 1.6;
}

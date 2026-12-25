shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
// The room behind the ribbons, a fullerene cage: nearly black plates that come closer in
// waves. They are seen only by the ribbons' light on their rims and by the molecule that
// shines through the seams. A plate that comes closer shrinks towards the middle of the
// room, so it keeps clear of its neighbours. See _fullerene in main.gd.
varying vec3 at;
varying vec3 normal;
varying flat float lift;
varying flat float own;
varying flat float five;
varying flat float part;
varying flat vec3 middle;
varying flat float hand;
void vertex() {
	middle = grab * CUSTOM0.xyz;
	part = CUSTOM0.w;
	own = COLOR.r;
	five = COLOR.g;
	// Two trains of waves run around the room and pass through each other.
	float a = atan(middle.x, -middle.z);
	float one = sin(a * 3.0 + middle.y * 0.55 - a_phase * 1.5 + length(middle.xz) * 0.5);
	float two = sin(a * 2.0 - middle.y * 0.8 + a_phase * 1.05 + length(middle.xz) * 0.7);
	float wave = smoothstep(0.1, 1.0, one) * 0.75 + smoothstep(0.35, 1.0, two) * 0.6;
	// Single plates answer to their own part of the spectrum.
	float note = spec(0.05 + own * 0.85);
	lift = wave * (0.55 + 0.9 * a_calm) + note * note * 0.55 + a_beat * 0.14 * (0.4 + wave);
	hand = lit_by_hand(normalize(middle), 14.0);
	lift += five * (0.25 * a_calm + 0.25 * a_beat);  // the pentagons move with the kick
	lift += hand * 0.9;  // a plate comes towards the hand that points at it
	vec3 p = grab * VERTEX * (part > 2.5 ? 1.0 : 1.0 - lift * 1.15 / 9.0);
	at = p;
	normal = grab * NORMAL;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p + a_centre, 1.0)).xyz;
}
void fragment() {
	if (mix_side != 0.0 && share_of(at, 0.0) < 0.6) discard;  // solid: it crumbles
	vec3 n = normalize(normal);
	vec3 eye = normalize(CAMERA_POSITION_WORLD - a_centre - at);
	// The ribbons are a tall coloured light in the middle of the room.
	vec3 lamp = vec3(0.0, clamp(at.y, -1.6, 1.6), -2.2) - at;
	float away = length(lamp);
	lamp /= away;
	vec3 colour = pal(0.55 + at.y * 0.05 + a_phase * 0.02) * 0.7 + 0.3 * vec3(0.35, 0.25, 0.9);
	float face = max(dot(n, lamp), 0.0);
	float shine = pow(max(dot(reflect(-lamp, n), eye), 0.0), 24.0);
	float rim = step(0.5, part) * step(part, 1.5), flank = step(1.5, part);
	float near = smoothstep(0.0, 1.4, lift);
	float dimmer = (0.55 + 0.6 * a_calm) * 30.0 / (away * away + 12.0);
	vec3 c = colour * face * (0.030 + 0.050 * near);
	c += colour * rim * (0.045 + 0.17 * near) * (0.35 + face);
	c += colour * shine * (0.05 + 0.12 * near);
	c += vec3(0.30, 0.10, 0.75) * flank * 0.05 * (0.4 + near);
	c *= dimmer * (0.75 + 0.5 * own) * (0.36 + 0.14 * five);
	c += colour * hand * (0.05 + 0.22 * rim + 0.10 * face);
	if (part > 2.5) {
		// The molecule: a current runs along its bonds.
		vec3 glow = pal(0.62 + a_phase * 0.03 + middle.y * 0.03) * 0.6 + vec3(0.08, 0.10, 0.4);
		float front_lit = 0.35 + 0.65 * max(dot(n, eye), 0.0);
		float run = pow(0.5 + 0.5 * sin(dot(at, vec3(0.7, 0.9, 0.5)) - a_phase * 2.2), 6.0);
		c = glow * front_lit * (part > 3.5 ? 0.07 + 0.17 * spec_calm(0.1 + own * 0.8) : 0.028 + 0.12 * run * (0.4 + a_calm)) * (1.0 + 2.5 * hand);
	}
	ALBEDO = c * share_of(at, 1.0);
}

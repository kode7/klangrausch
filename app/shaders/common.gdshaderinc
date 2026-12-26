global uniform float a_bass;
global uniform float a_mid;
global uniform float a_treb;
global uniform float a_beat;
global uniform float a_energy;
global uniform float a_calm;  // slow bass: this for brightness, a_bass for motion
global uniform float a_phase;
// Known before they are heard, see scripts/score.gd. Strokes are over in tenths of a second: for
// motion, never for the light of a large area.
global uniform float a_kick;
global uniform float a_snare;
global uniform float a_hat;
global uniform float a_pad;  // a pad has set in
global uniform float a_tension;  // rises towards a drop
global uniform float a_drop;  // 1 when it falls, gone after seconds
global uniform float a_wide;  // 0 tight and dry, 1 open and spacious
global uniform float a_bright;  // 0 dark, 1 bright
global uniform float a_groove;  // the listener moves along with the beat: may open the picture up, never needed
global uniform float a_mix;  // progress of the blend between two visuals
global uniform vec3 a_centre;
global uniform vec4 a_lamp0;  // where a hand points and how strongly: up to 1 with the trigger, up to 0.5 when it merely moves
global uniform vec4 a_lamp1;
uniform mat3 grab = mat3(1.0);  // how the hands have turned it
uniform float pull = 0.0;  // drawn nearer (1) or pushed away (-1)
uniform float mix_side = 0.0;  // 0 alone, 1 arriving, -1 leaving
#define WHERE ((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre)
global uniform float a_quality;
uniform sampler2D audio_tex : filter_linear, repeat_disable;

// Effect strength on the desktop: 0.6 low, 1 medium, 1.4 ultra. Scales the steps of marched visuals.
float fineness() { return a_quality > 1.5 ? a_quality - 1.0 : 1.0; }
float spec(float x) { return textureLod(audio_tex, vec2(clamp(x, 0.004, 0.996), 0.125), 0.0).r; }
float spec_calm(float x) { return textureLod(audio_tex, vec2(clamp(x, 0.004, 0.996), 0.75), 0.0).r; }
float wav(float x) { return textureLod(audio_tex, vec2(clamp(x, 0.004, 0.996), 0.375), 0.0).r * 2.0 - 1.0; }
vec3 display(vec3 c) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return c;
#else
	return pow(max(c, vec3(0.0)), vec3(2.0));
#endif
}
// Colour as it suits the sound: deep and muted when it is dark, light tints when it is bright.
// Call it on the finished colour, before display(). In between it changes nothing.
// `white` is how much white comes in with bright sounds. Glowing things that lie on top of each
// other add up to white anyway: give them less than the usual 0.17.
// (New names in this file must not occur in any module: theirs would stop compiling.)
vec3 attuned(vec3 c, float white) {
	float b = a_bright * 2.0 - 1.0;
	float grey = dot(c, vec3(0.30, 0.50, 0.20)), top = max(c.r, max(c.g, c.b));
	vec3 deep = mix(c, grey * vec3(0.62, 0.60, 1.15), 0.45) * 0.52;
	vec3 light = mix(c, vec3(top) * vec3(1.0, 0.97, 0.94), white) * 1.2;
	return b < 0.0 ? mix(c, deep, -b) : mix(c, light, b);
}
vec3 attuned(vec3 c) { return attuned(c, 0.17); }
vec3 pal(float t) { return 0.5 + 0.5 * cos(6.28318 * (t + vec3(0.0, 0.33, 0.67))); }
// 1 at x = 0 and gone at 2. Never write it with pow(): of a negative number that is undefined,
// and on AMD whole shapes vanish.
float bump(float x) { return exp(-x * x); }
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(vec2(c, s), vec2(-s, c)); }
float hash1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }
float hash2(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float hash3(vec3 p) { p = fract(p * vec3(0.1031, 0.1030, 0.0973)); p += dot(p, p.yxz + 33.33); return fract((p.x + p.y) * p.z); }
float noise3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 a = vec4(hash3(i), hash3(i + vec3(1, 0, 0)), hash3(i + vec3(0, 1, 0)), hash3(i + vec3(1, 1, 0)));
	vec4 b = vec4(hash3(i + vec3(0, 0, 1)), hash3(i + vec3(1, 0, 1)), hash3(i + vec3(0, 1, 1)), hash3(i + vec3(1, 1, 1)));
	vec4 z = mix(a, b, f.z);
	return mix(mix(z.x, z.y, f.x), mix(z.z, z.w, f.x), f.y);
}
// Two visuals share the space along a winding front. Both evaluate the same field, so
// where one lets go the other is already there. What shines holds on longest and
// breaks through first, so the shapes of both draw the border.
float front(vec3 where) {
	vec3 d = normalize(where) * 1.6 + 20.0;
	d += 0.7 * vec3(noise3(d + 5.0), noise3(d + 9.0), noise3(d + 13.0));
	return clamp((noise3(d) * 0.72 + noise3(d * 3.1) * 0.28 - 0.18) / 0.64, 0.0, 1.0);
}
float glowing(vec3 c) { return clamp(dot(c, vec3(0.45)), 0.0, 1.0); }
const float EDGE = 0.16, HOLD = 0.35;
bool gone(vec3 where) {
	if (mix_side == 0.0) return false;
	float x = a_mix * (1.0 + 2.0 * (EDGE + HOLD)) - EDGE - HOLD - front(where);
	return mix_side > 0.0 ? x < -EDGE - HOLD : x > EDGE + HOLD;
}
float share_of(vec3 where, float light) {
	if (mix_side == 0.0) return 1.0;
	float x = a_mix * (1.0 + 2.0 * (EDGE + HOLD)) - EDGE - HOLD - front(where);
	float m = smoothstep(-EDGE, EDGE, x + HOLD * light * mix_side);
	m = mix_side > 0.0 ? m : 1.0 - m;
	return sqrt(m) * (1.0 + 1.2 * m * (1.0 - m));
}
// Light from the hands on what lies in this direction.
float lit_by_hand(vec3 dir, float sharp) {
	vec3 a = dir - a_lamp0.xyz, b = dir - a_lamp1.xyz;
	return a_lamp0.w * exp(-dot(a, a) * sharp) + a_lamp1.w * exp(-dot(b, b) * sharp);
}
float noise2(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x),
		mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), f.x), f.y);
}

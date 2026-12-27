// Shared by the whole hall: the ornament, the colours, and the light that strokes send through it.
#include "res://shaders/common.gdshaderinc"
uniform vec4 shapes[5];  // per layer: petals, how far out their middles are, those in between, circles per unit
uniform vec4 fresh[5];  // the form that grows out of the middle and takes its place
uniform float grown = 0.0;  // how far it has come, 1 is the rim
uniform vec3 one;
uniform vec3 two;
uniform vec3 three;
uniform vec3 night;
uniform float ground = -1.65;
uniform float flow = 0.0;  // how far the circles have spread
uniform float full = 0.5;
uniform float hush = 0.0;
uniform float joy = 0.0;
uniform vec4 pulses[5];  // metres from the middle of the floor, along it, up the walls and across the ceiling; strength
const float WALL = 7.2;  // metres to the windows
const float TOP = 7.8;  // height of the ceiling

float struck(float way) {
	float sum = 0.0;
	for (int i = 0; i < 5; i++) sum += pulses[i].y * bump((way - pulses[i].x) / 0.8);
	return min(sum, 1.2);
}
// Around every middle of a petal circles spread like rings on water. Where those of two meet they
// end in a cusp. Folding the disc like paper before cutting makes them all alike.
// x: a line, y: its glow, z: number of the circle, w: whose
vec4 rose(vec2 p, vec4 shape, float run, float px, float thin) {
	float r = length(p), part = TAU / shape.x, a = abs(mod(atan(p.y, p.x + 1e-6), part) - 0.5 * part);
	vec2 q = r * vec2(cos(a), sin(a));
	float d1 = length(q - vec2(shape.y, 0.0)), d2 = length(q - shape.z * vec2(cos(0.5 * part), sin(0.5 * part))), d3 = r + 0.10;
	float d = min(min(d1, d2), d3), x = d * shape.w - run, ring = floor(x + 0.5), e = abs(x - ring) / shape.w;
	float chosen = hash1(mod(ring, 61.0) + shape.x), wide = (0.0026 + 0.0040 * chosen) * thin;
	float near = exp(-d * 1.5) * (0.20 + 0.80 * chosen * chosen);
	float line = smoothstep(wide + px, wide - 0.3 * px, e) * min(1.0, 2.0 * wide / px);
	return vec4(line * near, exp(-e * 42.0 / thin) * near, ring, d == d1 ? 0.0 : (d == d2 ? 1.0 : 2.0));
}
// The same with the new form growing over the old one.
vec4 grown_rose(vec2 p, int k, float run, float px, float thin) {
	float r = length(p), edge = grown * 1.15;
	vec4 c = rose(p, r < edge ? fresh[k] : shapes[k], run, px, thin);
	c.xy += vec2(0.5, 0.35) * bump((r - edge) * 26.0) * step(0.001, grown) * (1.0 - grown);
	return c;
}
vec3 tint(float x) {  // around the three colours
	x = fract(x) * 3.0;
	return x < 1.0 ? mix(one, two, smoothstep(0.0, 1.0, x)) : (x < 2.0 ? mix(two, three, smoothstep(1.0, 2.0, x)) : mix(three, one, smoothstep(2.0, 3.0, x)));
}
// What the black glass of the floor gives back, from what lies below it.
float mirror(vec3 at, vec3 eye) {
	float g = 1.0 - abs(normalize(at - eye).y);
	return 0.22 + 0.55 * g * g * g;
}

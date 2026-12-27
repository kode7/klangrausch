// Shared by everything that burns or is lit by it: the noise, and the colours of a flame.
#include "res://shaders/common.gdshaderinc"
uniform sampler3D cloud : filter_linear, repeat_enable;
uniform vec3 salt[4];  // root, tip, body, heart
uniform vec3 fresh[4];  // the colours that climb up from below
uniform float risen = -1.0;  // metres to which they have come
uniform float ground = -1.65;
uniform float power = 0.5;  // how high it all burns, 1 is over the head
uniform float hush = 0.0;
uniform float inside = 0.0;  // the wall closes over the listener

float cloudy(vec3 p) { return textureLod(cloud, p, 0.0).r; }
// What burns is thin: a skin around the hot gas, and only a little of the gas itself.
float skin(float field) {
	float x = (field - 0.20) / 0.15;
	return 0.85 * exp(-x * x) + 0.42 * smoothstep(0.05, 0.9, field);
}
// h: how far up in the flame, dens: how much burns there, y: metres above the floor
vec3 burning(float h, float dens, float y) {
	float n = smoothstep(-0.5, 0.5, risen - y);
	vec3 root = mix(salt[0], fresh[0], n), tip = mix(salt[1], fresh[1], n), body = mix(salt[2], fresh[2], n), heart = mix(salt[3], fresh[3], n);
	float t = dens * (1.0 - 0.55 * h);
	vec3 c = mix(tip, body, smoothstep(0.15, 0.55, t));
	c = mix(c, heart, smoothstep(0.55, 0.95, t));
	return mix(c, root, min(exp(-h * h * 24.0) * 0.92 + 0.6 * hush * exp(-h * 2.0), 1.0));
}
// The floor of black glass gives back what is above it.
float mirror(vec3 at, vec3 eye) {
	float g = 1.0 - abs(normalize(at - eye).y);
	return 0.10 + 0.55 * g * g * g;
}
float dither(vec2 at) { return fract(52.9829189 * fract(dot(at, vec2(0.06711056, 0.00583715)))); }

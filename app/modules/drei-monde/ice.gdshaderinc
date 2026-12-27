// The planet: its sky, its three moons, and how ice looks in their light. Heights from the floor.
const int FLAKES = 54;
const int BALLS = 72;
uniform vec4 feet[FLAKES];  // x, z, height, size
uniform vec4 ways[FLAKES];  // where the flake looks, tone
uniform vec4 heaps[BALLS];  // x, z, size, tone
uniform float grown[FLAKES];
uniform float thick[BALLS];
uniform vec4 steps[6];
uniform vec3 high_up : source_color = vec3(0.01, 0.02, 0.07);
uniform vec3 low_down : source_color = vec3(0.05, 0.3, 0.42);
uniform vec3 ice : source_color = vec3(0.7, 0.9, 1.0);
uniform vec3 glow : source_color = vec3(1.0, 0.3, 0.6);
uniform vec3 moon_a : source_color = vec3(0.8, 0.9, 1.0);
uniform vec3 moon_b : source_color = vec3(1.0, 0.7, 0.8);
uniform vec3 moon_c : source_color = vec3(1.0, 0.9, 0.6);
uniform float hush = 0.0;
uniform float open = 0.0;
uniform float ring = 99.0;
uniform float shake = 0.0;
uniform float joy = 0.0;
uniform float throb = 9.0;
uniform float clock = 0.0;

uniform vec3 at_a = vec3(-0.354, 0.423, -0.834);  // the large one, ahead on the left
uniform vec3 at_b = vec3(0.563, 0.407, -0.720);
uniform vec3 at_c = vec3(0.201, 0.545, -0.814);  // the small one, high between them
uniform vec3 sizes = vec3(0.205, 0.100, 0.066);  // half of how wide each one is, as an angle
const vec3 SUN = vec3(-0.755, 0.352, 0.553);  // far below, it lights the moons

// The sky as the ice sees it: cheap, for it is asked for several times in every pixel.
vec3 around(vec3 d) {
	float h = abs(d.y);
	vec3 c = mix(low_down, high_up, smoothstep(0.0, 0.62, h)) * mix(1.0, 0.35, step(d.y, 0.0));
	vec3 a = vec3(dot(d, at_a), dot(d, at_b), dot(d, at_c));
	vec3 disc = smoothstep(cos(sizes * 1.10), cos(sizes * 0.90), a);
	disc *= smoothstep(vec3(-0.35), vec3(0.65), vec3(dot(d - at_a, SUN), dot(d - at_b, SUN), dot(d - at_c, SUN)) / sizes + 0.15);
	vec3 near = max(a, vec3(0.0));
	near *= near; near *= near; near *= near;  // eighth power
	disc += near * vec3(0.20, 0.13, 0.15) + near * near * 0.15;
	c += moon_a * disc.x * 0.95 + moon_b * disc.y * 0.95 + moon_c * disc.z * 0.95;
	return c;
}

// Clear ice: what it mirrors, what one sees through it, and a light of its own deep inside. Its
// faces catch the moons, its edges part the light into colours.
vec3 clear_ice(vec3 n, vec3 v, float inner, float frost, out float dense) {
	float facing = clamp(-dot(n, v), 0.0, 1.0), edge = 1.0 - facing, f = 0.05 + 0.95 * edge * edge * edge * edge;
	vec3 r = reflect(v, n), c = around(refract(v, n, 0.80)) * ice * 0.55 + around(r) * f * 1.1;
	vec3 to = max(vec3(dot(r, at_a), dot(r, at_b), dot(r, at_c)), vec3(0.0)), sharp = to * to;
	sharp *= sharp; sharp *= sharp;  // eighth power
	vec3 wide = sharp;
	sharp *= sharp; sharp *= sharp; sharp *= sharp;  // sixty-fourth
	c += moon_a * (sharp.x * 1.3 + wide.x * 0.26) + moon_b * (sharp.y * 1.1 + wide.y * 0.16) + moon_c * (sharp.z * 1.0 + wide.z * 0.14);
	vec3 lit = vec3(dot(n, at_a), dot(n, at_b), dot(n, at_c)) * 0.5 + 0.5;
	lit *= lit;
	c += ice * (0.17 + 0.60 * frost) * (moon_a * lit.x + moon_b * lit.y * 0.5 + moon_c * lit.z * 0.4 + 0.25);
	vec3 rainbow = 0.5 + 0.5 * cos(6.2832 * (facing * 1.6 + vec3(0.0, 0.33, 0.67)));
	c += mix(ice, rainbow, 0.40) * edge * edge * 0.34;
	c += mix(ice, glow, 0.70) * inner * (0.45 + 0.55 * edge);
	dense = clamp(0.16 + 0.50 * edge * edge + 0.6 * frost + 0.25 * inner, 0.0, 1.0);
	return c;
}

// Where ice has broken it breaks in straight lines. Gives how far the next crack is.
float crack(vec2 p) {
	vec2 cell = floor(p), q = p - cell;
	float one = 9.0, two = 9.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 c = vec2(float(x), float(y));
		float h = hash2(cell + c + 0.37);
		vec2 d = c + vec2(h, fract(h * 57.31)) - q;
		float l = dot(d, d);
		if (l < one) { two = one; one = l; } else if (l < two) two = l;
	}
	return sqrt(two) - sqrt(one);
}

float trodden(vec2 p) {
	float w = 0.0;
	for (int i = 0; i < 6; i++) if (steps[i].w > 0.0) w += steps[i].w * bump((length(p - steps[i].xy) - 2.6 * steps[i].z) / 0.35) * exp(-steps[i].z * 1.5);
	return w;
}

// The stalk of a flake at the height t from 0 to 1. It stands straight, and only gets longer.
vec3 stalk(int i, float t) {
	return vec3(feet[i].x, -0.05 + feet[i].z * (0.50 + 0.50 * min(grown[i], 1.25)) * t, feet[i].y);
}

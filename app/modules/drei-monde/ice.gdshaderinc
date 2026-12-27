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

const vec3 AT_A = vec3(-0.354, 0.423, -0.834);  // the large one, ahead on the left
const vec3 AT_B = vec3(0.563, 0.407, -0.720);
const vec3 AT_C = vec3(0.201, 0.545, -0.814);  // the small one, high between them
const vec3 SUN = vec3(-0.755, 0.352, 0.553);  // far below, it lights the moons
const float SIZE_A = 0.205;
const float SIZE_B = 0.100;
const float SIZE_C = 0.066;

// The sky as the ice sees it: cheap, for it is asked for several times in every pixel.
vec3 around(vec3 d) {
	float h = abs(d.y);
	vec3 c = mix(low_down, high_up, smoothstep(0.0, 0.62, h)) * mix(1.0, 0.35, step(d.y, 0.0));
	vec3 a = vec3(dot(d, AT_A), dot(d, AT_B), dot(d, AT_C));
	vec3 disc = smoothstep(vec3(cos(SIZE_A * 1.08), cos(SIZE_B * 1.12), cos(SIZE_C * 1.10)), vec3(cos(SIZE_A * 0.92), cos(SIZE_B * 0.88), cos(SIZE_C * 0.90)), a);
	disc *= smoothstep(vec3(-0.35), vec3(0.65), vec3(dot(d - AT_A, SUN) / SIZE_A, dot(d - AT_B, SUN) / SIZE_B, dot(d - AT_C, SUN) / SIZE_C) + 0.15);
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
	vec3 to = max(vec3(dot(r, AT_A), dot(r, AT_B), dot(r, AT_C)), vec3(0.0)), sharp = to * to;
	sharp *= sharp; sharp *= sharp;  // eighth power
	vec3 wide = sharp;
	sharp *= sharp; sharp *= sharp; sharp *= sharp;  // sixty-fourth
	c += moon_a * (sharp.x * 1.3 + wide.x * 0.26) + moon_b * (sharp.y * 1.1 + wide.y * 0.16) + moon_c * (sharp.z * 1.0 + wide.z * 0.14);
	vec3 lit = vec3(dot(n, AT_A), dot(n, AT_B), dot(n, AT_C)) * 0.5 + 0.5;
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

// The stalk of a flake at the height t from 0 to 1. The wind moves it, and the bass makes it shiver.
vec3 stalk(int i, float t) {
	vec4 f = feet[i], w = ways[i];
	float up = f.z * (0.50 + 0.50 * min(grown[i], 1.25)), own = w.w * 40.0;
	vec2 sway = vec2(sin(clock * 0.70 + own), sin(clock * 0.57 + own * 1.7)) * 0.045 * f.z;
	sway += vec2(sin(clock * 17.0 + own), cos(clock * 15.0 + own)) * 0.010 * shake * f.z;
	vec2 lean = (vec2(hash1(own), hash1(own + 3.0)) - 0.5) * 0.45 * f.z;
	return vec3(f.x, -0.05, f.y) + vec3(lean.x * t * t + sway.x * t * t, up * t, lean.y * t * t + sway.y * t * t);
}

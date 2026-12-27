// Knots, waves and colours. Heights are measured from the floor.
const int MOST = 256;
const int FRONTS = 10;
uniform vec4 nodes[MOST];  // where each knot is now, and whether a hand has it or means it
uniform vec4 homes[MOST];  // where it belongs, and what it is: 0 floor, 1 shell, 2 loose
uniform vec4 fronts[FRONTS];  // where a wave started, how far it has come
uniform vec2 hard[FRONTS];  // how strong, how wide
uniform vec4 steps[6];
uniform vec3 low : source_color = vec3(0.1, 0.6, 1.0);
uniform vec3 high : source_color = vec3(0.4, 0.2, 1.0);
uniform vec3 spark : source_color = vec3(1.0, 0.6, 0.3);
uniform vec3 night : source_color = vec3(0.012, 0.02, 0.055);
uniform float hush = 0.0;
uniform float open = 0.0;
uniform float woven = 99.0;
uniform float joy = 0.0;
uniform float clock = 0.0;

// How strongly the waves pass here just now.
float passing(vec3 home) {
	float w = 0.0;
	for (int i = 0; i < FRONTS; i++) if (hard[i].x > 0.0) w += hard[i].x * bump((distance(home, fronts[i].xyz) - fronts[i].w) / hard[i].y);
	return w;
}

// And how far they move it. Under the feet hardly at all.
vec3 pushed(vec3 home, float is_floor) {
	float w = passing(home), r = length(home.xz);
	vec3 up = vec3(0.0, (0.02 + 0.26 * smoothstep(1.8, 3.1, r)) * w, 0.0);
	float dent = 0.0;
	for (int i = 0; i < 6; i++) if (steps[i].w > 0.0) dent += steps[i].w * bump(length(home.xz - steps[i].xy) / 0.38) * exp(-steps[i].z * 2.6) * cos(steps[i].z * 13.0);
	up.y -= 0.045 * dent;
	return mix(normalize(home - vec3(0.0, 1.55, 0.0) + 1e-4) * w * 0.20, up, is_floor);
}

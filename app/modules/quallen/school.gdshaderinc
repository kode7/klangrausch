// What every part of a jellyfish knows about its animal. main.gd fills it in each frame.
const int MOST = 64;
const float TURN = 6.28318;
uniform vec4 place[64];  // middle of the bell as seen from a_centre, and its size
uniform vec4 crown[64];  // where it swims to, and how far the bell is squeezed
uniform vec4 mood[64];  // light, hue, light of a hand, how far the stroke has come
uniform vec4 drag[64];  // how the water bends the threads, and how much of it is there at all
uniform vec3 tone_a = vec3(0.1, 0.6, 1.0);
uniform vec3 tone_b = vec3(0.9, 0.2, 0.8);
uniform float clock = 0.0;

// The bell with its crown upwards and a radius of one; v runs from the crown to the rim.
vec3 bell(float u, float v, float squeeze, float own) {
	float a = u * TURN, f = v * 1.78, w = v * v;
	float r = sin(f) * (1.0 - 0.40 * squeeze * w + 0.14 * (1.0 - squeeze) * w * w);
	float tall = mix(0.55, 1.15, own);
	float y = cos(f) * tall * (1.0 + 0.30 * squeeze) - 0.16 * squeeze * w;
	float lobe = 0.5 + 0.5 * cos(a * 8.0);
	r *= 1.0 + 0.07 * lobe * w * w * w;
	y -= (0.10 * lobe + 0.05 * sin(a * 3.0 + clock * 1.3 + own * 40.0)) * w * w * w;
	return vec3(cos(a) * r, y, sin(a) * r);
}
// The animal's own axes. It never swims far from upwards in the turned water, so this cannot flip.
mat3 stance(vec3 up, mat3 water) {
	vec3 x = normalize(cross(up, water * vec3(0.0, 0.0, 1.0)));
	return mat3(x, up, cross(x, up));
}
vec3 own_tint(float hue, float hand) {
	return mix(mix(tone_a, tone_b, hue), vec3(1.0, 0.72, 0.30), clamp(hand * 1.6, 0.0, 0.85));
}
// The water swallows what is far away, and nothing may stand right in the face.
float haze(float far) { return exp(-far * 0.075) * smoothstep(0.45, 1.6, far); }

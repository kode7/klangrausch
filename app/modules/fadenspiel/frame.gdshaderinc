// The round frame under the listener, and what runs across it: a ring of light from every step,
// and a great one when a drop falls. They go on past the hoop and out along the threads.
const float R = 2.2;  // metres to the pins
const float HOLLOW = 0.86;  // and down to the bottom of the bowl
uniform vec4 steps[6];  // x, z, seconds ago, strength
uniform float burst = 99.0;  // seconds since the last drop
uniform float burst_hard = 0.0;
const float RUNS = 2.3;  // metres per second

// How strongly rings pass a point that lies `beyond` metres farther out than `p`.
float arriving(vec2 p, float wide, float beyond) {
	float l = bump((length(p) + beyond - 4.2 * burst) / (wide * 2.5)) * burst_hard * exp(-burst * 0.9) * smoothstep(0.0, 0.10, burst);
	for (int i = 0; i < 6; i++)
		if (steps[i].w > 0.0) l += steps[i].w * exp(-steps[i].z * 0.95) * smoothstep(0.0, 0.08, steps[i].z) * bump((length(p - steps[i].xy) + beyond - 0.10 - RUNS * steps[i].z) / wide);
	return min(l, 1.6);
}
float arriving(vec2 p, float wide) { return arriving(p, wide, 0.0); }

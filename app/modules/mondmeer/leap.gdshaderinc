// How a dolphin leaps. Its whole body follows the same arc, one point after the other.
uniform vec4 fish[6];  // x and z of its nose, where it swims to, how high the water is there
uniform vec4 leaps[6];  // seconds since it left the water, how long it flies, how high, a number of its own
uniform vec2 paces[6];  // metres per second along its way; 1 for one that leaps across the deck

vec3 ahead(int i) { return vec3(sin(fish[i].z), 0.0, -cos(fish[i].z)); }

float arc(int i, float t) { float x = t / max(leaps[i].y, 0.1); return 4.0 * leaps[i].z * x * (1.0 - x); }

// Where its nose was at the time t, for one who flies along with it.
vec3 leap(int i, float t) { return vec3(fish[i].x, fish[i].w + arc(i, t), fish[i].y); }

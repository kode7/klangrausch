shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "fire.gdshaderinc"
// Embers that rise out of the ring and the whirls and wind upwards.
uniform float lift = 0.0;  // how far they have risen
uniform float jolt = 0.0;  // hi-hats shake them
uniform float turn = 0.0;
uniform vec4 whirls[6];
varying vec3 at;
varying vec2 uv;
varying flat vec2 life;
void vertex() {
	float n = VERTEX.z, a = hash1(n + 0.5) * TAU, t = fract(lift * (0.5 + 0.9 * hash1(n + 3.1)) + hash1(n + 1.7)), y = t * t * 2.0 + t * 7.0;
	bool far = hash1(n + 7.7) > 0.5;
	vec4 one = whirls[int(hash1(n + 5.3) * 5.99)];
	float r = far ? 0.35 * hash1(n + 9.1) : 2.4 + 0.8 * hash1(n + 9.1);
	vec3 root = far ? one.xyz + vec3(0.0, 0.1 + one.w * hash1(n + 6.6), 0.0) : vec3(0.0, 0.1, 0.0);
	float wind = a + (0.5 + hash1(n + 2.2)) * t * 2.4;
	vec3 p = root + vec3(sin(wind) * r, y, cos(wind) * r) + (vec3(noise3(vec3(n, t * 7.0, 0.0)), 0.5, noise3(vec3(0.0, t * 7.0, n))) - 0.5) * 1.3 * t;
	p += jolt * 0.10 * vec3(sin(n * 3.0), cos(n * 5.0), sin(n * 7.0));
	p.xz = p.xz * rot(turn);
	at = p + vec3(0.0, ground, 0.0);
	vec3 to_eye = normalize(INV_VIEW_MATRIX[3].xyz - a_centre - at);
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye) + 1e-5), up = cross(to_eye, side);
	float size = 0.008 + 0.014 * hash1(n + 4.4);
	uv = vec2(VERTEX.x * 2.0 - 1.0, VERTEX.y);
	life = vec2(smoothstep(0.0, 0.08, t) * (1.0 - t), hash1(n + 8.8));
	at += side * uv.x * size + up * uv.y * size * 2.6;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(at + a_centre, 1.0)).xyz;
}
void fragment() {
	if (gone(at)) discard;
	float d = dot(uv, uv);
	vec3 c = mix(salt[1], salt[3], life.y * life.x) * exp(-d * 4.0) * (1.0 - d * 0.5) * life.x * 2.4 * (0.35 + 0.9 * power + inside) * (1.0 - 0.6 * hush);
	c = attuned(max(c, vec3(0.0)), 0.05);
	ALBEDO = display(c * share_of(at, glowing(c)));
}

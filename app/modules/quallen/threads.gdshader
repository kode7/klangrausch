shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "school.gdshaderinc"
// The threads below the bells, the trunks of this forest. The first four of each animal are the
// broad frilled arms in its middle, the others hang from the rim. The water bends them.
uniform float each = 24.0;  // threads per animal
varying vec2 at;
varying float far;
varying float thin;
varying flat vec4 now;
varying flat float there;
varying flat float broad;
varying flat float own;
vec3 path(float t, int i, float k, mat3 body, float len) {
	float s = crown[i].w, size = place[i].w;
	vec3 root = broad > 0.5
		? vec3(cos(k * TURN / 4.0) * 0.16, 0.25, sin(k * TURN / 4.0) * 0.16)
		: bell((k - 4.0) / (each - 4.0), 1.0, s, hash1(float(i) + 3.7));
	float reach = t * len;
	// A wave wanders down, wider towards the end, as in a cloth that is pulled.
	float a = reach * (broad > 0.5 ? 2.4 : 1.5) - clock * 1.5 + own * TURN, b = reach * 0.9 - clock * 0.8 + float(i) * 2.1;
	vec2 sway = vec2(sin(a) * 0.10 + sin(b) * 0.22, cos(a * 0.9) * 0.10 + cos(b * 1.1) * 0.22) * 2.0 * (1.0 - exp(-reach * 0.6));
	root.xz *= 1.0 - 0.45 * smoothstep(0.0, 0.8, t);
	vec3 p = place[i].xyz + body * (root * size + vec3(sway.x, -reach, sway.y) * size);
	return p + drag[i].xyz * t * t;
}
void vertex() {
	float number = floor(VERTEX.z + 0.5);
	int i = int(floor(number / each + 0.001));
	float k = number - float(i) * each;
	at = VERTEX.xy;
	now = mood[i];
	there = drag[i].w;
	own = hash1(number + 0.5);
	broad = k < 3.5 ? 1.0 : 0.0;
	mat3 body = stance(crown[i].xyz, grab);
	float len = broad > 0.5 ? 2.6 + own : (4.5 + 4.0 * own) * mix(0.7, 1.25, hash1(float(i) + 9.1));
	vec3 p = path(at.x, i, k, body, len), next = path(at.x + 0.01, i, k, body, len);
	vec3 look = p - (CAMERA_POSITION_WORLD - a_centre);
	far = length(look);
	vec3 side = normalize(cross(next - p, look));
	float size = place[i].w;
	float wide = broad > 0.5
		? size * 0.16 * (1.0 - at.x * 0.8) * (1.0 + 0.45 * sin(at.x * 40.0 + own * 9.0 - clock * 2.0) * at.y)
		: (0.006 + 0.016 * size) * (1.0 - 0.75 * at.x);
	// Never thinner than about a pixel; what is missing in width is taken from the light.
	float least = far * 0.0016;
	thin = min(wide / least, 1.0);
	VERTEX = p + side * at.y * max(wide, least);
}
void fragment() {
	if (gone(WHERE) || there < 0.004) discard;
	float t = at.x, y = abs(at.y);
	vec3 tint = own_tint(broad > 0.5 ? 1.0 - now.y : now.y, now.z);
	float run = exp(-pow((t + 0.12 - now.w * 1.25) * 6.0, 2.0));
	float lit = 0.75 + 0.85 * now.x + 0.8 * now.z;
	vec3 c;
	if (broad > 0.5) {
		float lace = noise3(vec3(at.y * 2.2, t * 16.0 - clock * 0.12, own * 30.0));
		c = tint * (0.10 + 0.45 * smoothstep(0.45, 0.8, lace) + 0.35 * smoothstep(0.7, 1.0, y) + 0.25 * run);
	} else {
		float bead = pow(0.5 + 0.5 * sin(t * 90.0 + own * 20.0), 6.0);
		c = mix(tint, vec3(1.0), 0.15) * (1.0 - y * y) * (0.34 + 0.22 * bead + 0.75 * run);
	}
	c *= lit * haze(far) * there * thin * pow(max(1.0 - t, 0.0), 0.8);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

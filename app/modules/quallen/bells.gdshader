shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "school.gdshaderinc"
// Glassy bells: real surfaces, brightest where one looks along them, with ribs, a burning rim
// and the four rings that moon jellies carry inside.
varying vec2 at;
varying vec3 out_dir;
varying vec3 where;
varying flat vec4 now;
varying flat float there;
varying flat float own;
void vertex() {
	int i = int(VERTEX.z + 0.5);
	at = VERTEX.xy;
	own = hash1(float(i) + 3.7);
	now = mood[i];
	there = drag[i].w;
	mat3 body = stance(crown[i].xyz, grab);
	float s = crown[i].w;
	vec3 p = bell(at.x, at.y, s, own);
	float v = max(at.y, 0.02);
	vec3 pu = bell(at.x + 0.01, v, s, own), pv = bell(at.x, v + 0.01, s, own), po = bell(at.x, v, s, own);
	out_dir = body * normalize(cross(pv - po, pu - po));
	where = place[i].xyz + body * p * place[i].w;
	VERTEX = where;
}
void fragment() {
	if (gone(WHERE) || there < 0.004) discard;
	vec3 eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
	vec3 look = where - eye;
	float far = length(look);
	float flat_on = abs(dot(normalize(out_dir), look / far));
	float u = at.x, v = at.y;
	float skin = pow(max(1.0 - flat_on, 0.0), 2.2);
	float rib = pow(0.5 + 0.5 * cos(u * TURN * 16.0), 10.0) * smoothstep(0.25, 0.6, v) * (1.0 - 0.5 * v);
	float rim = smoothstep(0.90, 0.99, v);
	vec2 q = vec2((fract(u * 4.0) - 0.5) * 4.0 * v, (v - 0.34) * 1.9);
	float ring = exp(-pow((length(q) - 0.26) * 11.0, 2.0)) * smoothstep(0.02, 0.12, v);
	float grain = noise3(vec3(cos(u * TURN) * v, sin(u * TURN) * v, own * 9.0) * 14.0);
	// A soft light runs from the crown to the rim with every stroke, then on into the threads.
	float run = exp(-pow((v - now.w * 3.2) * 3.0, 2.0));
	vec3 tint = own_tint(now.y, now.z), other = own_tint(1.0 - now.y, now.z);
	float lit = 0.80 + 0.95 * now.x + 0.8 * now.z;
	vec3 c = tint * (0.11 + 0.62 * skin + 0.22 * rib + 0.10 * grain * v + 0.10 * run);
	c += other * (0.55 * ring + 0.45 * rim);
	c += vec3(0.8, 0.9, 1.0) * pow(max(1.0 - flat_on, 0.0), 7.0) * 0.35;
	c *= lit * haze(far) * there;
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

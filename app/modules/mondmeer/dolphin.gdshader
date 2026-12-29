shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "night.gdshaderinc"
#include "leap.gdshaderinc"
// Dolphins drawn with light: a dark wet body, and neon along its outline, its fins and its side.
uniform float throb = 9.0;
varying vec3 at;
varying vec3 nn;
varying vec4 mark;  // from nose to tail 0..1, around the body -1 below .. 1 above, metres to the rim of a fin, 1 on a fin
varying flat float own;

void vertex() {
	int i = int(COLOR.a * 8.0 + 0.5);
	vec4 l = leaps[i];
	own = l.w;
	mark = vec4(UV.x, UV.y, UV2.x, UV2.y);
	float back = VERTEX.z, t = l.x - back * 0.88 / max(paces[i].x, 1.0), x = t / max(l.y, 0.1);
	float flap = 0.075 * back * back * 0.25 * sin(l.x * 11.0 + own * 9.0 - back * 1.2);
	float slope = 4.0 * l.z / max(l.y, 0.1) * (1.0 - 2.0 * x) / max(paces[i].x, 1.0);
	vec3 dir = ahead(i), along = normalize(dir + vec3(0.0, slope, 0.0)), side = normalize(cross(dir, vec3(0.0, 1.0, 0.0))), up = cross(side, along);
	float roll = (own - 0.5) * 0.7;
	vec3 s2 = side * cos(roll) + up * sin(roll), u2 = up * cos(roll) - side * sin(roll);
	vec3 p = vec3(fish[i].x, fish[i].w + arc(i, t) + flap, fish[i].y) - dir * back * 0.88 + s2 * VERTEX.x + u2 * VERTEX.y;
	VERTEX = l.y > 0.0 ? p : vec3(0.0, -500.0, 0.0);
	nn = s2 * NORMAL.x + u2 * NORMAL.y - along * NORMAL.z;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nn = mat3(MODEL_MATRIX) * nn;
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz;
	vec3 v = normalize(at - eye), n = normalize(nn);
	if (dot(n, v) > 0.0) n = -n;
	float facing = clamp(-dot(n, v), 0.0, 1.0), rim = 1.0 - facing;
	vec3 tint = own < 0.5 ? glow : spark, other = own < 0.5 ? spark : glow;
	vec3 r = reflect(v, n);
	vec3 c = mix(night, tint, 0.18) * (0.55 + 0.6 * max(n.y, 0.0)) + sky_colour(r) * 0.5 + moonlight(r) * (0.05 + 0.5 * rim * rim);
	float runs = 0.65 + 0.55 * bump((throb * 0.30 - mark.x) * 4.0);  // with each beat from the nose to the tail
	if (mark.w > 0.5) {
		c += tint * (smoothstep(0.042, 0.012, mark.z) * 1.5 + 0.40 * exp(-mark.z * 9.0)) * runs;
	} else {
		c += tint * (rim * rim * 1.7 + rim * 0.22) * runs;
		float px = max(fwidth(mark.y), 0.001), line = abs(mark.y + 0.10 - 0.16 * sin(mark.x * 5.0));
		c += mix(tint, vec3(1.0), 0.35) * smoothstep(0.085 + px, 0.085, line) * smoothstep(0.13, 0.18, mark.x) * smoothstep(0.90, 0.80, mark.x) * runs * 1.4;
		float belly = abs(mark.y + 0.55);
		c += other * smoothstep(0.065 + px, 0.065, belly) * smoothstep(0.20, 0.30, mark.x) * smoothstep(0.78, 0.66, mark.x) * runs * 1.1;
		c += vec3(1.0) * bump(length(vec2((mark.x - 0.150) * 2.2, (mark.y - 0.12) * 0.17)) / 0.016) * 0.9;  // the eye
	}
	c = attuned(c, 0.08);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

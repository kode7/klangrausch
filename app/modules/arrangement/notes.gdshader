shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "tape.gdshaderinc"
varying vec3 at;
varying vec3 nn;
varying vec3 box;
varying flat vec4 what;

void vertex() {
	what = notes[int(UV.x + 0.5)];
	float t = what.x, z = HEAD - t * speed, lane = what.y;
	int l = int(lane + 0.5);
	bool off = what.z <= 0.0 || (l == 0 && UV.y < 0.0) || z < -57.0 || z > 13.0;
	vec3 inward;
	vec3 p = tunnel(lane * UV.y / 16.0, z, inward);
	vec3 along = vec3(-inward.y, inward.x, 0.0);
	float heard = exp(-max(-t, 0.0) * 5.0) * step(t, 0.0);
	float lift = (0.05 + 0.13 * what.z) * (1.0 + 1.2 * solo[l]) * (1.0 - 0.6 * stepped_back(l)) * (1.0 + 0.5 * open);
	vec3 half_size = vec3(0.50 + 0.10 * what.z, lift, 0.030 + 0.030 * what.z);
	if (l == 0) half_size = vec3(0.16, 0.05 + 0.05 * what.z, 0.075);
	if (l == 1) half_size.xy = vec2(0.56, 0.055 + 0.055 * what.z);
	if (l == 5) half_size = vec3(0.16 + 0.12 * what.z, lift * 0.9, 0.022);
	// Struck, it is pressed flat and wide for a moment.
	half_size *= vec3(1.0 + 0.10 * heard, 1.0 - 0.65 * heard, 1.0 + 1.1 * heard);
	box = VERTEX;
	vec3 q = VERTEX * half_size;
	VERTEX = off ? vec3(0.0, -900.0, 0.0) : p + along * q.x + inward * (q.y + half_size.y + 0.02) + vec3(0.0, 0.0, q.z);
	nn = along * NORMAL.x + inward * NORMAL.y + vec3(0.0, 0.0, NORMAL.z);
	at = VERTEX;
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz;
	vec3 v = at - eye;
	float far = length(v);
	v /= max(far, 0.001);
	vec3 n = normalize(nn);
	if (dot(n, v) > 0.0) n = -n;
	int l = int(what.y + 0.5);
	vec3 own = colour_of(what.y);
	float key = 0.62 + 0.38 * max(dot(n, normalize(vec3(0.25 * sin(clock * 0.2), 0.55, 0.75))), 0.0);
	vec2 e = abs(box.yz) , f = abs(box.xz);
	float edge = max(min(abs(box.x), max(abs(box.y), abs(box.z))), min(abs(box.y), abs(box.z)));
	float line = smoothstep(0.90 - 0.02 * far, 1.0, edge);
	float heard = exp(-max(-what.x, 0.0) * 3.2) * step(what.x, 0.02), near = exp(-max(what.x, 0.0) * 1.6);
	vec3 c = own * key * (0.44 + 0.14 * what.z + 0.06 * near) + mix(own, vec3(1.0), 0.4) * line * 0.24;
	c += mix(own, head, 0.4) * heard * 0.32;
	c *= mix(1.0, 0.45, smoothstep(-0.2, -1.6, what.x));
	c *= 1.0 - 0.72 * stepped_back(l);
	c *= 1.0 - 0.45 * hush * smoothstep(0.0, 3.0, what.x);
	c = mix(c, night * 1.4, smoothstep(9.0, 50.0, far) * 0.96) * smoothstep(13.0, 8.0, at.z);
	c = attuned(c, 0.08);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

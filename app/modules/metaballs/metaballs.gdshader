shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, shadows_disabled, blend_add;
#include "res://shaders/common.gdshaderinc"
#include "march.gdshaderinc"
uniform vec4 balls[16];  // eight of its own, the rest from the hands; those may be anywhere in the room
uniform int many = 8;
float map(vec3 p) {
	float d = 0.0;
	for (int i = 0; i < many; i++) {
		vec3 q = p - balls[i].xyz;
		d += exp2(-9.0 * (length(q) - balls[i].w));
	}
	return -log2(d) / 9.0;
}
uniform bool rays = false;
uniform float form = 0.0;  // where the lamps are in changing their shape
uniform int bounces = 3;
vec3 slope(vec3 p) {
	vec2 e = vec2(0.006, -0.006);
	return normalize(e.xyy * map(p + e.xyy) + e.yyx * map(p + e.yyx) + e.yxy * map(p + e.yxy) + e.xxx * map(p + e.xxx));
}
// A lamp takes other shapes, slowly: a long bar, a bent reed, a round disc, a ring. As wide as it is
// short, so that it always gives about the same light. The two lamps are never in step.
float lamp_shape(vec2 u) {
	float f = form + 2.3 * step(0.0, u.x), slim = 0.5 + 0.5 * cos(f);
	float high = mix(0.62, 2.2, slim), wide = mix(0.70, 0.23, sqrt(slim));
	vec2 q = vec2(abs(u.x) - 0.9 + 0.30 * slim * sin(f * 0.61) * sin(u.y * 1.7 + f * 1.3), u.y);
	q = abs(q) / vec2(wide, high);
	float n = mix(2.0, 5.0, slim), r = pow(pow(q.x, n) + pow(q.y, n), 1.0 / n);
	float hollow = smoothstep(0.55, 0.15, slim) * smoothstep(-0.2, 0.6, sin(f * 0.5 + 0.8));
	return smoothstep(1.25, 0.72, r) * (1.0 - hollow * smoothstep(0.66, 0.28, r));
}
// What chrome likes to stand in: a dark room, two lamps, a glowing horizon, a tiled floor.
vec3 studio(vec3 d) {
	vec3 c = mix(vec3(0.05, 0.01, 0.09), vec3(0.01, 0.03, 0.10), smoothstep(-0.3, 0.8, d.y));
	c += pal(a_phase * 0.04 + 0.55) * exp(-abs(d.y - 0.02) * 9.0) * (0.35 + 0.35 * a_calm);
	if (d.y > 0.05) {
		vec2 u = rot(a_phase * 0.05) * d.xz / d.y;
		c += mix(vec3(1.0), pal(a_phase * 0.05 + 0.2 + 0.2 * sign(u.x)), 0.45) * lamp_shape(u) * (0.9 + 0.3 * a_calm);
	} else if (d.y < -0.05) {
		vec2 u = d.xz / -d.y * 1.6 + vec2(0.0, a_phase * 0.12);
		vec2 w = clamp(fwidth(u), 0.0, 1.0);
		float tile = mod(floor(u.x) + floor(u.y), 2.0);
		c += pal(a_phase * 0.04 + 0.75) * mix(tile, 0.5, smoothstep(0.2, 0.9, max(w.x, w.y))) * 0.42 * exp(-length(u) * 0.10);
	}
	return c;
}
// A pulled trigger holds a soft lamp between the listener and the cluster. `p` as seen from the listener.
float lamp_light(vec3 p, vec3 n, vec4 lamp) {
	vec3 l = lamp.xyz * 1.3 - p;
	float d = dot(l, l);
	return lamp.w * max(0.35 + 0.65 * dot(n, l) / sqrt(d), 0.0) / (1.0 + 2.0 * d);
}
void fragment() {
	if (gone(WHERE)) discard;
	vec3 rd = normalize(vp - ro);
	// Only the stretch of the ray that comes near a ball at all.
	vec2 h = vec2(1e3, -1.0);
	for (int i = 0; i < many; i++) {
		vec2 s = sphere_hit(ro - balls[i].xyz, rd, max(balls[i].w, 0.0) + 0.5);
		if (s.y > 0.0) h = vec2(min(h.x, s.x), max(h.y, s.y));
	}
	bool near = h.y >= 0.0;
	float t = h.x, d = 1.0, glow = 0.0;
	bool hit = false;
	int steps = int(a_quality > 1.5 ? 80.0 * fineness() : mix(16.0, 36.0, a_quality));
	for (int i = 0; near && i < steps; i++) {
		d = map(ro + rd * t);
		glow += exp(-max(d, 0.0) * 9.0);
		if (d < 0.004) { hit = true; break; }
		t += d * 0.95;
		if (t > h.y) break;
	}
	vec3 c = pal(a_phase * 0.05 + 0.6) * glow * 0.012 * (0.3 + a_bass);
	mat3 turn = mat3(MODEL_MATRIX);  // the studio stays where it is when the cluster is turned
	vec3 p = ro + rd * t, n = vec3(0.0);
	if (hit) {
		vec2 e = vec2(0.012, -0.012);
		n = normalize(e.xyy * map(p + e.xyy) + e.yyx * map(p + e.yyx)
			+ e.yxy * map(p + e.yxy) + e.xxx * map(p + e.xxx));
		vec3 rf = reflect(rd, n);
		float fr = pow(max(1.0 - max(dot(-rd, n), 0.0), 0.0), 3.0);
		c = pal(n.y * 0.25 + p.x * 0.18 + a_phase * 0.05) * (0.14 + 0.35 * max(n.y * 0.6 + 0.4, 0.0));
		if (!rays) c += studio(turn * rf) * mix(0.55, 1.6, fr) * (0.75 + 0.4 * a_mid);
		c += pal(a_phase * 0.06 + 0.55) * fr * (0.6 + 0.5 * a_treb);
		c += vec3(pow(max(dot(rf, normalize(vec3(0.4, 0.8, 0.45))), 0.0), 40.0)) * 0.7;
	}
	if (hit && rays) {
		// Real mirror images: the ray bounces between the balls until it finds the open.
		c *= 0.22;
		vec3 o = p, dir = rd, left = vec3(1.0);
		for (int b = 0; b < bounces; b++) {
			vec3 n = slope(o);
			float edge = pow(1.0 - clamp(-dot(dir, n), 0.0, 1.0), 4.0);
			left *= mix(0.62 + 0.38 * pal(dot(o, vec3(0.35, 0.25, 0.2)) + a_phase * 0.04), vec3(1.0), edge) * mix(0.80, 1.0, edge);
			dir = reflect(dir, n);
			o += n * 0.012;
			float far = 0.02, gap = 1.0;
			bool again = false;
			for (int i = 0; i < int(44.0 * fineness()); i++) {
				gap = map(o + dir * far);
				if (gap < 0.004) { again = true; break; }
				far += gap;
				if (far > 3.4) break;
			}
			if (!again) { c += left * studio(turn * dir); left = vec3(0.0); break; }
			o += dir * far;
		}
		c += left * vec3(0.03, 0.02, 0.06);
	}
	if (!hit) {
		// The same room behind them, very dark: a floor below and lamps above.
		vec3 from = (MODEL_MATRIX * vec4(ro, 1.0)).xyz - MODEL_MATRIX[3].xyz, way = turn * rd;
		float high = way.y < 0.0 ? 1.7 : 3.0;
		vec2 spot = from.xz + way.xz * max(high - sign(way.y) * from.y, 0.1) / max(abs(way.y), 0.001);
		vec3 room = studio(normalize(vec3(spot.x, sign(way.y) * high, spot.y)));
		c += room / (1.0 + 2.0 * room) * 0.6;
	}
	if (hit) {
		p = (MODEL_MATRIX * vec4(p, 1.0)).xyz - a_centre;
		n = turn * n;
		c += (c * 0.7 + pal(a_phase * 0.07 + 0.3) * 0.4) * lamp_light(p, n, a_lamp0);
		c += (c * 0.7 + pal(a_phase * 0.07 + 0.75) * 0.4) * lamp_light(p, n, a_lamp1);
	}
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

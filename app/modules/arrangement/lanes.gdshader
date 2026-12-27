shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "tape.gdshaderinc"

varying vec3 at;
varying float u;  // across the lane
varying float t;  // seconds until it is heard
varying flat int lane;
varying flat float number_of;

void vertex() {
	number_of = VERTEX.x;
	lane = int(min(VERTEX.x, 16.0 - VERTEX.x) + 0.5);
	u = VERTEX.y;
	float z = VERTEX.z;
	t = (HEAD - z) / speed;
	vec3 inward;
	vec3 p = tunnel((VERTEX.x + u * 0.5) / 16.0, z, inward);
	float far = abs(z), soft = smoothstep(4.0, 16.0, far), clip = smoothstep(0.35, 0.65, there(lane, t)) * step(abs(u), 0.94);
	float loud = loud_of(lane, t, soft), ridge = max(1.0 - abs(u) / max(loud * 0.86, 0.02), 0.0);
	float heard = bump(t / 0.10);  // it jumps when it passes the playhead
	float high = clip * (0.035 + sqrt(ridge) * loud * (0.16 + 0.10 * float(lane == 8)) * (1.0 + 1.6 * solo[lane] + 0.9 * heard + 0.6 * open) * (1.0 - 0.6 * stepped_back(lane)));
	if (abs(number_of - 8.0) > 6.5) high *= 0.55;  // below the glass there is not much room
	VERTEX = p + inward * high;
	at = VERTEX;
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz;
	vec3 v = at - eye;
	float far = length(v);
	v /= max(far, 0.001);
	vec3 n = normalize(cross(dFdx(at), dFdy(at)));
	if (dot(n, v) > 0.0) n = -n;
	float px = max(fwidth(u), 0.002), pt = max(fwidth(t), 0.0005), soft = smoothstep(0.02, 0.10, pt);
	float clip = smoothstep(0.35, 0.65, there(lane, t)) * inside(abs(u) - 0.945, px);
	float loud = loud_of(lane, t, soft), known = on_tape(3.0, t).w;
	vec3 own = colour_of(float(lane));
	float back = stepped_back(lane), past = smoothstep(0.0, -0.05, t);
	// Bars and beats, thin lines on the bare lane.
	float b = beat_now + t / period, pb = pt / period;
	float beat_line = inside(abs(fract(b + 0.5) - 0.5) - 0.010, pb) * min(0.02 / pb, 1.0), bar_line = inside(abs(fract(b * 0.25 + 0.5) - 0.5) - 0.006, pb * 0.25) * min(0.10 / pb, 1.0);
	float side_line = inside(abs(abs(u) - 0.985) - 0.010, px);
	vec3 c = (night * 2.2 + own * 0.035) * (0.9 + 0.5 * step(0.5, fract(b / 8.0))) + own * (0.17 * beat_line + 0.36 * bar_line + 0.30 * side_line) * mix(0.5, 1.0, sure);
	if (known < 0.5) c += own * 0.22 * inside(length(fract(vec2(t * 4.0, u * 3.0)) - 0.5) - 0.10, 0.05 + pt * 4.0);  // not loaded yet
	// The clip: a body, a stripe along its edge, and the wave.
	float cut = inside(0.02 - abs(fract(b / 32.0 + 0.5) - 0.5) * 32.0 * period, pt);  // cut every eight bars
	float wave = inside(abs(u) - loud * 0.86, px + 0.004), core = inside(abs(u) - loud * 0.40, px + 0.02);
	float key = 0.62 + 0.38 * max(dot(n, normalize(vec3(0.25 * sin(clock * 0.2), 0.55, 0.75))), 0.0);
	float rim = pow(1.0 - max(dot(n, -v), 0.0), 3.0);
	vec3 clip_c = own * (0.30 + 0.06 * step(0.72, abs(u))) + own * wave * 0.24 * key + mix(own, vec3(1.0), 0.30) * core * 0.15 * key + own * rim * 0.10;
	clip_c += own * 0.35 * inside(abs(abs(u) - 0.90) - 0.012, px);
	clip_c *= cut * 0.9 + 0.1;
	c = mix(c, clip_c, clip * mix(1.0, 0.0, 0.0));
	// Behind the playhead it has been played: calmer, and it fades.
	c *= mix(1.0, 0.55, past);
	c *= 1.0 - 0.72 * back;
	c += own * solo[lane] * (0.05 + 0.25 * wave * clip);
	c *= 1.0 - 0.45 * hush * smoothstep(0.0, 3.0, t);
	// The line itself, and how loud each lane is just now.
	float glow = exp(-abs(at.z - HEAD) * 7.0);
	c += mix(own, head, 0.35) * glow * clip * (0.10 + 0.35 * loud_of(lane, 0.0, 1.0));
	// The numbers of the bars lie in the middle of the floor.
	if (lane == 0) {
		float bar = floor(b * 0.25);
		vec2 q = vec2(u * 0.70, (fract(b * 0.25) * 4.0 - 0.30) * period * speed) / 0.17;
		float d = number(q * vec2(1.0, 1.0), mod(bar, 1000.0) + 1.0, 3);
		c += head * inside(d, max(fwidth(q.x), 0.01)) * 0.85 * smoothstep(-6.0, -2.0, t) * mix(0.3, 1.0, sure);
	}
	for (int i = 0; i < 4; i++) if (gates[i].y > 0.0) c += head * exp(-abs(t - gates[i].x) * speed * 1.4) * 0.22;
	c = mix(c, night * 1.4, smoothstep(9.0, 50.0, far) * 0.96);
	c *= smoothstep(13.8, 8.0, at.z);
	c = attuned(c, 0.08);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

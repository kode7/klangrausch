shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
#include "res://shaders/common.gdshaderinc"
#include "web.gdshaderinc"
uniform float far_one = 0.0;  // the same web again, much larger and far out

varying vec3 at;
varying vec3 home;
varying float across;
varying float wide;
varying float along;
varying flat float tone;
varying flat float strain;
varying flat float grip;
varying flat float ground;
varying float wave;
varying flat vec4 from_a;  // how far the lights have to run to its two ends, and how long it is itself
varying flat vec4 from_b;
varying flat float long;

vec3 on_line(float s, vec4 a, vec4 b, vec4 ha, vec4 hb, vec3 u, vec3 w, float amp) {
	vec3 h = mix(ha.xyz, hb.xyz, s);
	vec3 p = mix(a.xyz, b.xyz, s) + pushed(h, mix(step(ha.w, 0.5), step(hb.w, 0.5), s));
	// A string swings most in its middle, with a few overtones.
	float f = 9.0 + 26.0 * tone;
	return p + u * amp * sin(3.14159 * s) * sin(clock * f) + w * amp * 0.6 * sin(6.28318 * s) * sin(clock * f * 1.51 + 1.0);
}

void vertex() {
	int i = int(UV.x + 0.5), j = int(UV.y + 0.5);
	vec4 a = nodes[i], b = nodes[j], ha = homes[i], hb = homes[j];
	if (far_one > 0.5) {
		float c = cos(clock * 0.013), s = sin(clock * 0.013);
		mat3 turn = mat3(vec3(c, 0.0, s), vec3(0.0, 1.0, 0.0), vec3(-s, 0.0, c));
		a.xyz = turn * (a.xyz - vec3(0.0, 1.5, 0.0)) * 3.3;
		b.xyz = turn * (b.xyz - vec3(0.0, 1.5, 0.0)) * 3.3;
	}
	float rest = distance(ha.xyz, hb.xyz), now = distance(a.xyz, b.xyz);
	along = VERTEX.x;
	ground = step(ha.w, 0.5) * step(hb.w, 0.5);
	tone = clamp(1.12 - rest * 0.30 + 0.35 * (hash1(VERTEX.z) - 0.5), 0.03, 0.97);
	strain = far_one > 0.5 ? 0.0 : clamp(now / max(rest, 0.1) - 1.25 - 0.5 * open, 0.0, 1.5);
	grip = max(a.w * (1.0 - along), b.w * along);
	vec3 way = (b.xyz - a.xyz) / max(now, 0.01);
	vec3 u = normalize(cross(way, abs(way.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0))), w = cross(way, u);
	from_a = far_one > 0.5 ? vec4(999.0) : spread[i];
	from_b = far_one > 0.5 ? vec4(999.0) : spread[j];
	long = rest;
	float shaken = running(min(from_a, from_b) + rest * 0.5, 0.7);
	float amp = 0.035 * min(shaken, 1.5) * smoothstep(0.2, 1.2, rest) + (0.004 + 0.055 * spec(tone) * (1.0 + tone)) * (1.0 - 0.8 * ground) * smoothstep(0.2, 1.2, rest) * (1.0 - 0.75 * hush) + 0.010 * hush;
	vec3 p = on_line(along, a, b, ha, hb, u, w, amp), q = on_line(along + 0.02, a, b, ha, hb, u, w, amp);
	home = mix(ha.xyz, hb.xyz, along);
	wave = passing(home);
	at = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	vec4 m = MODELVIEW_MATRIX * vec4(p, 1.0);
	vec3 t = mat3(MODELVIEW_MATRIX) * (q - p);
	wide = max(clamp(-m.z * 0.040, 0.014, 0.050), -m.z * 0.0085) * (1.0 + 1.6 * far_one);
	across = VERTEX.y;
	vec3 side = cross(normalize(t + 1e-5), normalize(m.xyz));
	m.xyz += side / max(length(side), 0.15) * VERTEX.y * wide;
	VERTEX = m.xyz;
	POSITION = PROJECTION_MATRIX * m;
}

void fragment() {
	if (gone(WHERE)) discard;
	float reach = length(home - vec3(0.0, 0.0, 0.0));
	if (reach > woven) discard;
	float far = length(VERTEX), d = abs(across) * wide;
	float px = max(fwidth(across) * wide, 1e-5);
	// A thin bright wire in a wide faint glow.
	float thick = mix(0.0042, 0.0062, ground), w = max(thick, px * 0.85);
	float wire = exp(-(d * d) / (w * w)) * mix(thick / w, 1.0, 0.45);
	float edge = 1.0 - across * across;
	float halo = edge * edge * 0.020 / (0.020 + d * d * 90.0);
	float loud = spec_calm(tone);
	vec3 own = mix(low, high, smoothstep(0.15, 0.85, tone));
	vec3 c = own * (0.24 + 1.10 * loud + 0.25 * a_calm) * mix(1.0, 0.80, ground);
	c *= 1.0 - 0.72 * hush * (1.0 - 0.5 * ground);
	c += mix(own, spark, 0.55) * wave * (1.0 - far_one * 0.6) * 1.35;
	c += spark * (min(strain, 0.8) * 0.55 + grip * 1.1);
	c += spark * bump((reach - woven) * 1.6) * 2.2;
	// Lights that somebody has sent. On the line where one began it runs both ways from there.
	vec4 way = min(from_a + along * long, from_b + (1.0 - along) * long);
	way = mix(way, abs(vec4(along * long) - from_a), step(abs(from_a + from_b - long), vec4(0.004)));
	float run = far_one > 0.5 ? 0.0 : running(way, 0.13);
	c += mix(spark, vec3(1.0), 0.45) * run * 2.6;
	c += own * lit_by_hand(normalize(at - a_centre), 18.0) * 0.6;
	c = c * (wire * 1.25 + halo * 0.42) + vec3(1.0) * wire * wire * dot(c, vec3(0.24)) * 0.55;
	c *= mix(exp(-far * 0.055), 0.20 * exp(-far * 0.012), far_one);
	c *= smoothstep(mix(0.22, 0.08, grip), mix(0.65, 0.25, grip), far);  // nothing in front of the eyes
	c = attuned(c, 0.05);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

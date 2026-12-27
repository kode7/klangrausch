#[compute]
#version 450
// Sand on a sounding sphere around the listener: every grain slides to where the standing
// wave is still. The wave is the classic product of cosines, evaluated by direction, so
// the still places are sheets seen edge-on from the middle, as lines with depth.
layout(local_size_x = 64, local_size_y = 4) in;
layout(set = 0, binding = 0, std140) uniform Params {
	vec4 a;     // dt, frame, kick, flow along the lines
	vec4 b;     // spin, blend from old to new figure, unrest, breath
	vec4 from;  // n, m, l, share of the mirrored half
	vec4 to;
	vec4 c;     // turn from layer to layer, sand in the air, how high it flies, time
	vec4 middle;  // of the figure; beside it one sees the curtains of sand at an angle, not edge-on. And how much one dances
	vec4 hand[8];
} u;
layout(set = 0, binding = 1, rgba32f) uniform image2D pos;   // xyz, age
layout(set = 0, binding = 2, rgba16f) uniform image2D look;  // velocity; whole part: how lately a hand has touched it, 0 to 15, rest: heat
#include "res://compute/hands.glslinc"
const float PI = 3.14159265;
uint s;
uint pcg(uint v) { v = v * 747796405u + 2891336453u; uint w = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u; return (w >> 22u) ^ w; }
float rnd() { s = pcg(s); return float(s >> 8) / 16777216.0; }
float fix(uint id, uint k) { return float(pcg(id * 7u + k) >> 8) / 16777216.0; }
vec3 ball() {
	float z = rnd() * 2.0 - 1.0, a = rnd() * 2.0 * PI;
	return vec3(sqrt(max(1.0 - z * z, 0.0)) * vec2(cos(a), sin(a)), z).xzy;
}
// The wave and its slope.
vec4 wave(vec3 q, vec4 k) {
	vec3 cn = cos(PI * k.x * q), sn = sin(PI * k.x * q), cm = cos(PI * k.y * q), sm = sin(PI * k.y * q), cl = cos(PI * k.z * q), sl = sin(PI * k.z * q);
	float n = k.x, m = k.y, l = k.z, w = k.w;
	float f = cn.x * cm.y * cl.z + cl.x * cn.y * cm.z + cm.x * cl.y * cn.z - w * (cm.x * cn.y * cl.z + cn.x * cl.y * cm.z + cl.x * cm.y * cn.z);
	vec3 g = vec3(
		n * sn.x * cm.y * cl.z + l * sl.x * cn.y * cm.z + m * sm.x * cl.y * cn.z - w * (m * sm.x * cn.y * cl.z + n * sn.x * cl.y * cm.z + l * sl.x * cm.y * cn.z),
		m * cn.x * sm.y * cl.z + n * cl.x * sn.y * cm.z + l * cm.x * sl.y * cn.z - w * (n * cm.x * sn.y * cl.z + l * cn.x * sl.y * cm.z + m * cl.x * sm.y * cn.z),
		l * cn.x * cm.y * sl.z + m * cl.x * cn.y * sm.z + n * cm.x * cl.y * sn.z - w * (l * cm.x * cn.y * sl.z + m * cn.x * cl.y * sm.z + n * cl.x * cm.y * sn.z));
	return vec4(g * -PI, f);
}
// A finger in the sand: what a beam passes over moves aside to its edge. Returns how much this
// grain was touched. A hand has to move for that, or to pull its trigger.
float wiped(inout vec3 x, float dt) {
	float most = 0.0;
	for (int n = 0; n < 2; n++) {
		vec4 a = u.hand[n * 4], b = u.hand[n * 4 + 1];
		if (a.w <= 0.0) continue;
		vec3 way = normalize(b.xyz - a.xyz + 1e-5), d = x - a.xyz;
		float far = dot(d, way);
		if (far < 0.3) continue;
		d -= way * far;
		float r = length(d), rad = (0.12 + 0.12 * far) * (1.0 + 0.5 * b.w);
		float might = max(b.w, smoothstep(0.35, 1.4, length(u.hand[n * 4 + 3].xyz)));
		if (r < rad) x += d / max(r, 1e-3) * (rad - r) * (1.0 - exp(-dt * 13.0 * might));
		most = max(most, might * smoothstep(1.35, 1.0, r / rad));
	}
	return most;
}
void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	uint id = uint(at.y) * 4096u + uint(at.x);
	vec4 p = imageLoad(pos, at), v = imageLoad(look, at);
	float dt = u.a.x, touched = floor(v.w) / 15.0;
	v.w = fract(v.w) / 0.95;
	s = id * 1973u + uint(u.a.y) * 26699u;
	rnd();
	// A few loose shells, and curtains hanging between them.
	float pick = fix(id, 1u), home = 2.3 + 5.2 * pow(fix(id, 2u), 0.8);
	if (pick < 0.50) {
		float shell = floor(fix(id, 3u) * 5.0);
		home = 2.5 + shell * (0.75 + 0.09 * shell) + 0.22 * fix(id, 2u) * fix(id, 4u);
	}
	// Whoever dances sees a second figure step out of the first, nearer and turned.
	float second = float(id & 1u) * u.middle.w;
	home *= 1.0 - 0.24 * second;
	home *= 1.0 + u.b.w * sin(home * 1.7 + fix(id, 4u) * 0.6);
	// A drop throws it off the plates, towards the listener. Some grains fall back sooner than others.
	float fly = smoothstep(0.0, 1.0, u.c.y * 1.6 - 0.6 * fix(id, 6u));
	float high = 0.55 + 0.45 * sin(dot(p.xyz, vec3(0.9, 1.3, -1.1)) + u.c.w);  // whole curtains, not single grains
	home = max(home - u.c.z * fly * mix(high, fix(id, 7u), 0.3), min(home, 1.3));
	if (p.w == 0.0 || rnd() < dt * 0.10) {
		p = vec4(ball() * home, p.w == 0.0 ? 0.01 + 2.0 * rnd() : 0.01);
		v = vec4(0.0);
	}
	p.w += dt;
	float r = max(length(p.xyz), 0.05);
	vec3 out_dir = p.xyz / r;
	// Deeper layers are turned a little further, so the lines lean away into the distance.
	float turn = u.b.x + u.c.x * (r - 4.0) + second * (0.5 + 0.25 * sin(u.c.w * 0.3)), c1 = cos(turn), s1 = sin(turn);
	mat3 spin = mat3(c1, 0.0, -s1, 0.0, 1.0, 0.0, s1, 0.0, c1) * mat3(0.8, 0.36, 0.48, -0.6, 0.48, 0.64, 0.0, -0.8, 0.6);
	float size = 0.80 + 0.22 * u.c.x * (r - 4.0);
	vec3 arm = p.xyz - u.middle.xyz, way = normalize(arm);
	vec3 q = transpose(spin) * way * size;
	vec4 w = mix(wave(q, u.from), wave(q, u.to), u.b.y);
	vec3 g = spin * w.xyz * size / length(arm);
	g -= way * dot(g, way);
	float steep = dot(g, g);
	vec3 slide = -w.w * g / (steep + 0.35);
	slide *= min(1.0, 0.45 / max(length(slide), 1e-4));
	vec3 along = cross(out_dir, g / sqrt(steep + 0.02));
	// The kick makes the sand hop off its plate, towards the listener: the lines gain depth and stay
	// clear. It falls back before the next one.
	v.xyz += (ball() * 0.12 - way * 1.2) * u.a.z * (0.25 + 1.5 * rnd() * rnd());
	v.xyz = swept(p.xyz, v.xyz, dt) * exp(-dt * 5.5);
	slide *= 1.0 - fly;
	// What a hand has wiped away trickles back bit by bit.
	touched = max(touched - dt / 3.5, wiped(p.xyz, dt));
	float lies = smoothstep(0.0, 0.55 + 0.4 * fix(id, 8u), touched);
	slide *= 1.0 - 0.97 * lies;
	along *= 1.0 - lies;
	// Eddies, wide and slow, that never carry everything the same way.
	vec3 e = p.xyz * 1.4 + vec3(0.0, 2.1, 4.2) + u.c.w * 0.5, f = p.zxy * 3.1 - u.c.w * 0.8;
	v.xyz += (vec3(sin(e.z) + cos(e.y), sin(e.x) + cos(e.z), sin(e.y) + cos(e.x)) + 0.4 * sin(f)) * fly * dt * 5.0;
	vec3 move = slide * (1.0 - exp(-dt * 6.5)) + along * u.a.w * (0.4 + 1.2 * fix(id, 5u)) * dt;
	p.xyz += move + v.xyz * dt + ball() * sqrt(dt) * u.b.z * rnd();
	p.xyz += out_dir * (home - r) * (1.0 - exp(-dt * mix(6.0, 2.2, fly)));
	float lost = clamp(length(slide) * 5.0, 0.0, 1.0);  // how far from its line
	v.w = mix(v.w, max(lost, min(length(v.xyz - way * dot(v.xyz, way)) * 0.8, 1.0)), 1.0 - exp(-dt * 5.0));
	v.w = clamp(v.w, 0.0, 1.0) * 0.95 + floor(touched * 15.0 + rnd() * 0.999);  // by chance, or small steps would be lost
	imageStore(pos, at, p);
	imageStore(look, at, v);
}

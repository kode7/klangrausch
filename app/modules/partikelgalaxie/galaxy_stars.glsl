#[compute]
#version 450
layout(local_size_x = 64, local_size_y = 4) in;
layout(set = 0, binding = 0, std140) uniform Params {
	vec4 a;      // dt, time, beat, energy
	vec4 b;      // bass, mid, treble, frame
	vec4 c;      // spiral wave angle, light of the shocks, how quickly stars change their light, dancing
	vec4 bp;     // companion position
	vec4 bv;     // companion velocity
	vec4 sh[4];  // shock radius, strength, 1 if it comes from the companion
	vec4 band[16];
	vec4 hand[8];
	vec4 well[2];   // before each fist: place, how strongly it draws
	vec4 drift[2];  // how fast it moves, in the time of the stars; first: how much has been gathered of late
	vec4 axis[2];   // around which they circle it
} u;
#include "res://compute/hands.glslinc"
layout(set = 0, binding = 1, rgba32f) uniform image2D pos;  // xyz, seconds left
layout(set = 0, binding = 2, rgba32f) uniform image2D vel;  // xyz, luminosity
const float MINE = 0.30;  // share of the stars that follow a fist
const float GMA = 0.12, GMB = 0.06, VA2 = 0.3025, VB2 = 0.09, TAU = 6.2831853;

uint s;
uint pcg(uint v) { v = v * 747796405u + 2891336453u; uint w = ((v >> ((v >> 28u) + 4u)) ^ v) * 277803737u; return (w >> 22u) ^ w; }
float rnd() { s = pcg(s); return float(s >> 8) / 16777216.0; }
float fix(uint id, uint k) { return float(pcg(id * 7u + k) >> 8) / 16777216.0; }

float n3(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	uvec3 q = uvec3(ivec3(i) + 4096);
	float v = 0.0;
	for (uint c = 0u; c < 8u; c++) {
		uvec3 o = uvec3(c & 1u, (c >> 1) & 1u, c >> 2);
		vec3 w = mix(1.0 - f, f, vec3(o));
		v += w.x * w.y * w.z * float(pcg((q.x + o.x) * 73856093u ^ (q.y + o.y) * 19349663u ^ (q.z + o.z) * 83492791u) >> 8) / 16777216.0;
	}
	return v;
}
vec3 pull(vec3 d, float gm, float v2, float reach) {
	float r2 = dot(d, d);
	return -d * (gm * pow(r2 + 0.05, -1.5) + v2 / (r2 + 0.16) * exp(-r2 / reach));
}
vec3 field(vec3 p) { return pull(p, GMA, VA2, 400.0) + pull(p - u.bp.xyz, GMB, VB2, 6.0); }
float swirl(vec3 p) { return 2.0 * (atan(p.z, p.x) + mix(3.0, 1.6, u.c.w) * log(max(length(p.xz), 0.08)) - u.c.x); }
float band(float x) { int i = clamp(int(x * 60.0), 0, 63); return u.band[i / 4][i % 4]; }

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	uint id = uint(at.y) * 4096u + uint(at.x);
	vec4 p = imageLoad(pos, at), v = imageLoad(vel, at);
	float dt = u.a.x, kind = fix(id, 0u);
	bool jet = kind >= 0.955 && kind < 0.985, sky = kind >= 0.985, bulge = kind >= 0.86 && kind < 0.955;
	bool second = !jet && fix(id, 1u) < 0.28;
	s = id * 1973u + uint(u.b.w) * 26699u;
	bool blank = p.w == 0.0 && v == vec4(0.0);
	p.w -= dt;

	if (sky) {
		if (blank) {
			vec3 d = normalize(vec3(rnd(), rnd(), rnd()) * 2.0 - 1.0 + 1e-3);
			// A faint band across the sky, like our own Milky Way.
			if (rnd() < 0.6) d = normalize(d - vec3(0.35, 0.86, 0.37) * dot(d, vec3(0.35, 0.86, 0.37)) * 0.85);
			p.xyz = d * 60.0;
			v = vec4(0.0, 0.0, 0.0, 0.3 + 3.0 * pow(rnd(), 20.0));
		}
		p.w = 50.0;
	} else if (jet) {
		if (p.w <= 0.0) {
			float side = rnd() < 0.5 ? 1.0 : -1.0, a = rnd() * TAU, r = 0.025 * rnd();
			p = vec4(cos(a) * r, side * 0.05, sin(a) * r, (1.2 + 2.4 * rnd()) * (blank ? rnd() : 1.0));
			float power = 0.25 + 1.2 * u.b.x + 1.6 * u.a.z;
			v = vec4(cos(a + 1.4) * 0.05 * rnd(), side * power * (0.7 + 0.5 * rnd()), sin(a + 1.4) * 0.05 * rnd(), 0.10 + 0.9 * u.a.z);
		}
		p.xyz += v.xyz * dt * 1.6;
		v.xz += vec2(-p.z, p.x) * dt * 0.9 - p.xz * dt * 0.5;
	} else {
		if (p.w <= 0.0) {
			float r = bulge ? 0.24 * pow(rnd(), 0.6) / (0.25 + rnd()) : min(-0.62 * log(max(rnd() * rnd(), 1e-5)), 3.4 + rnd() * 0.3);
			if (second) r *= 0.42;
			float a = rnd() * TAU;
			vec3 q, dir;
			if (bulge) {
				q = normalize(vec3(rnd(), rnd(), rnd()) * 2.0 - 1.0 + 1e-3) * r * vec3(1.0, 0.7, 1.0);
				dir = normalize(cross(q, vec3(rnd(), rnd(), rnd()) * 2.0 - 1.0) + 1e-4);
			} else {
				float thick = (kind < 0.5 ? 0.075 : 0.03) * (second ? 0.6 : 1.0);
				q = vec3(cos(a) * r, (rnd() + rnd() - 1.0) * thick, sin(a) * r);
				dir = vec3(-sin(a), (rnd() - 0.5) * 0.05, cos(a));
			}
			vec3 g = second ? pull(q, GMB, VB2, 6.0) : pull(q, GMA, VA2, 400.0);
			vec3 w = dir * sqrt(length(g) * length(q)) * (1.0 + (rnd() - 0.5) * 0.10);
			if (second) {  // the companion's disc is steeply inclined
				mat3 m = mat3(1.0, 0.0, 0.0, 0.0, 0.42, 0.907, 0.0, -0.907, 0.42);
				q = m * q + u.bp.xyz;
				w = m * w + u.bv.xyz;
			}
			p = vec4(q, 25.0 + 50.0 * fix(id, 2u));
			if (blank) p.w *= rnd();
			v = vec4(w, 0.0);
		}
		for (int n = 0; n < 2; n++) {  // stars from the listener's hand
			if (u.hand[n * 4].w * u.hand[n * 4 + 1].w < 0.1 || rnd() > dt * 0.022 * u.hand[n * 4 + 1].w) continue;
			vec3 axis = normalize(u.hand[n * 4 + 1].xyz - u.hand[n * 4].xyz);
			vec3 off = (vec3(rnd(), rnd(), rnd()) - 0.5) * 0.12;
			p = vec4(u.hand[n * 4].xyz + axis * (0.1 + 0.3 * rnd()) + off, 23.5 + 50.0 * fix(id, 2u));
			v = vec4(axis * (0.9 + 0.7 * rnd()) + off * 2.2, 0.5);
		}
		vec3 g = field(p.xyz);
		float r = length(p.xz), psi = swirl(p.xyz);
		float disc = smoothstep(0.35, 0.9, r) * smoothstep(3.8, 2.4, r) * exp(-p.y * p.y * 6.0);
		vec2 er = p.xz / max(r, 0.05), et = vec2(-er.y, er.x);
		if (!bulge) {
			float k = 0.055 * VA2 * disc * sin(psi) / max(r, 0.3);
			g.xz -= er * k * 6.0 + et * k * 2.0;
		}
		float hit = 0.0;
		for (int i = 0; i < 4; i++) {
			float x = (length(p.xyz - u.bp.xyz * u.sh[i].z) - u.sh[i].x) / 0.16;
			float w = exp(-x * x) * u.sh[i].y;
			hit += w;
			g += vec3(er.x, 1.4 * sin(psi * 1.5 + float(i)), er.y) * w * 0.55;
		}
		v.xyz = swept(p.xyz, v.xyz + g * dt, dt);
		// A fist is a mass of its own: three stars in ten follow it, streaming in from metres away, and
		// settle into orbits around it, a small galaxy with two arms. Let go, they fly on, and the galaxies catch them again.
		float taken = 0.0, arm = 0.0;
		for (int n = 0; n < 2; n++) {
			// With two fists each star knows to which it belongs, or all would meet in the middle.
			if (u.well[n].w < 0.01 || fix(id, 14u) > MINE || (u.well[1 - n].w > 0.3 && int(id >> 3) % 2 != n)) continue;
			vec3 d = p.xyz - u.well[n].xyz;
			float near = u.well[n].w * exp(-dot(d, d) * 0.15);
			if (near < 0.02) continue;
			vec3 axis = normalize(u.axis[n].xyz + (vec3(fix(id, 10u), fix(id, 11u), fix(id, 12u)) - 0.5) * 0.45);
			float up = dot(d, axis), ring = 0.10 + 0.90 * pow(fix(id, 9u), 1.4) + 0.08 * u.b.x;
			vec3 out_to = d - axis * up;
			float off = max(length(out_to), 0.03);
			out_to /= off;
			float round = 0.75 / sqrt(off + 0.12);
			// What flies round is carried outwards, or a wide hole gapes around the hand; a small one stays.
			float in_by = min(0.6 * round * round / (6.0 * (off + 0.04)), 1.0);
			vec3 want = u.drift[n].xyz + cross(axis, out_to) * round + out_to * (clamp((ring - off) * 3.5, -1.9, 1.2) - in_by) - axis * clamp(up * 3.5, -1.9, 1.9);
			v.xyz = mix(v.xyz, want, 1.0 - exp(-dt * 6.0 * near));
			float inside = near * smoothstep(1.9, 0.7, off);
			if (inside > taken) {
				vec3 e = normalize(cross(u.axis[n].xyz, vec3(0.31, 0.2, 0.93)));
				float a = atan(dot(d, cross(u.axis[n].xyz, e)), dot(d, e));
				taken = inside;
				arm = (0.5 + 0.5 * cos(2.0 * a + 5.0 * log(off + 0.05) - 1.3 * u.c.x / 0.24)) * mix(0.35, 1.0, smoothstep(0.05, 0.7, off));
			}
		}
		p.xyz += v.xyz * dt;

		// Those around a fist come close and lie thick, so each gives little light.
		float held = min(taken * 1.6, 1.0);
		float lum = (0.05 + 0.36 * arm * arm * arm) * (0.6 + 0.8 * band(fix(id, 9u) * 0.9));
		if (held < 1.0) {
			// Young stars and gas light up on the crest of the wave; dust sits on its inner edge.
			float c1 = cos(u.c.x), s1 = sin(u.c.x);
			vec3 co = vec3(p.x * c1 + p.z * s1, p.y, p.z * c1 - p.x * s1);
			float cloud = n3(co * 5.0) * 0.6 + n3(co * 13.0) * 0.4;
			float crest = mix(0.35, pow(0.5 + 0.5 * cos(psi), 3.0) * 1.6, disc);
			float dust = disc * smoothstep(0.35, 0.95, cos(psi + 0.95)) * smoothstep(0.38, 0.62, cloud);
			float free = kind < 0.5 ? 0.30 : (kind < 0.72 ? 0.15 + 2.2 * crest * smoothstep(0.35, 0.7, cloud) : 3.4 * crest * pow(smoothstep(0.42, 0.78, cloud), 2.0) + 0.05);
			if (bulge) free = 0.55 + 0.9 * u.b.x;
			else free *= (1.0 - 0.85 * dust) * (0.45 + 1.7 * band(clamp(r / 3.2, 0.0, 0.99)));
			free += hit * (bulge ? 0.3 : 1.0) * u.c.y;
			if (u.drift[0].w > 0.01 && fix(id, 14u) < MINE) free *= 1.0 - 0.75 * u.drift[0].w;  // just let go, they still lie thick
			// Star density climbs steeply inwards; without this the core burns out to white.
			float near_core = min(length(p.xyz), length(p.xyz - u.bp.xyz) * 1.6);
			free *= mix(0.035, 1.0, smoothstep(0.05, 1.5, near_core));
			lum = mix(free, lum, held);
		}
		v.w = mix(v.w, lum, 1.0 - exp(-u.a.x * 3.0 * u.c.z));
	}
	imageStore(pos, at, p);
	imageStore(vel, at, v);
}

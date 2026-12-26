#[compute]
#version 450
#include "fluid_common.glslinc"
layout(local_size_x = 64, local_size_y = 4) in;
layout(set = 0, binding = 1) uniform sampler3D vel;
layout(set = 0, binding = 2, rgba32f) uniform image2D pos;   // xyz, seconds left
layout(set = 0, binding = 3, rgba16f) uniform image2D look;  // speed, hue, heat, lifetime
uint s;
float rnd() { s = s * 747796405u + 2891336453u; uint w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u; return float((w >> 22u) ^ w) * 2.3283064e-10; }
vec3 flow(vec3 p) { return textureLod(vel, p / u.c.y + 0.5, 0.0).xyz; }
// Eddies finer than the grid.
vec3 fine(vec3 p, float t) {
	return vec3(sin(p.y * 9.1 + t) + cos(p.z * 13.7 - t * 1.3), sin(p.z * 8.3 - t * 0.9) + cos(p.x * 14.9 + t), sin(p.x * 10.3 + t * 1.1) + cos(p.y * 12.1 - t));
}
// Before a drop the gas gathers in a turning disc, and when it falls a ring runs out from there.
// The flow `v` cannot do that by itself, it keeps its volume.
vec3 driven(vec3 p, vec3 v, out float swept) {
	vec3 d = p - u.core.xyz, n = u.disc.xyz;
	float l = length(d) + 1e-3, off = dot(d, n), x = (l - u.disc.w) / 0.45;
	float close = exp(-x * x);
	v *= 1.0 - 0.8 * max(u.core.w * exp(-l * l * 0.25), min(u.wave.x, 1.0) * close);  // eddies would tear both
	swept = mix(u.wave.x, u.wave.y, smoothstep(0.12, 0.45, abs(off) / l)) * close;
	vec3 w = u.core.w * (-1.2 * d * smoothstep(0.1, 0.8, l) - 1.5 * n * off + 1.7 * exp(-0.6 * l) * cross(n, d) / l)
		+ d / l * swept;
	// Around the listener's head, not through it.
	float r = length(p);
	vec3 away = p / max(r, 0.05);
	return v + w + away * max(-dot(w, away), 0.0) * smoothstep(1.7, 0.9, r);
}
void main() {
	ivec2 i = ivec2(gl_GlobalInvocationID.xy);
	vec4 p = imageLoad(pos, i), k = imageLoad(look, i);
	float dt = u.a.x;
	s = uint(i.x) * 1973u + uint(i.y) * 9277699u + uint(u.c.z) * 26699u;
	rnd();
	p.w -= dt;
	if (float(i.y) >= u.wave.z && k.w > 0.0) p.w = 0.0;  // where it lies is long out of date
	if (p.w <= 0.0 || any(greaterThan(abs(p.xyz), vec3(u.c.y * 0.47)))) {
		bool first = k.w == 0.0;
		float pick = rnd() * u.em[15 * 3 + 1].w;
		int e = 0;
		while (e < 15 && u.em[e * 3 + 1].w < pick) e++;
		float r = sqrt(-2.0 * log(max(rnd(), 1e-6))), th = rnd() * 6.2832, r2 = sqrt(-2.0 * log(max(rnd(), 1e-6)));
		vec3 g = vec3(r * cos(th), r * sin(th), r2 * cos(rnd() * 6.2832));
		p.xyz = u.em[e * 3].xyz + g * u.em[e * 3].w * 0.45;
		k = vec4(0.0, u.em[e * 3 + 2].x + (rnd() - 0.5) * 0.10, u.em[e * 3 + 2].y, 3.0 + 9.0 * rnd() * rnd());
		p.w = k.w * (first ? rnd() : 1.0);
	}
	// A pulled trigger recycles random particles into its nozzle. Heat 3 marks them.
	for (int n = 0; n < 2; n++) {
		if (u.hand[n * 4].w * u.hand[n * 4 + 1].w < 0.1 || rnd() > dt * 0.08 * u.hand[n * 4 + 1].w) continue;
		vec3 axis = normalize(u.hand[n * 4 + 1].xyz - u.hand[n * 4].xyz);
		p.xyz = u.hand[n * 4].xyz + axis * (0.10 + 0.35 * rnd()) + (vec3(rnd(), rnd(), rnd()) - 0.5) * 0.16;
		p.w = 4.0 + 5.0 * rnd();
		k = vec4(2.0, fract(u.a.y * 0.05 + 0.5 * float(n)) * 0.75 + rnd() * 0.08, 3.0, p.w);
	}
	vec3 v = flow(p.xyz);
	v = flow(p.xyz + v * dt * 0.5);
	float sp = length(v);
	v += fine(p.xyz, u.a.y * 0.7) * (0.012 + 0.05 * sp * (0.4 + u.b.z));
	float swept;
	vec3 w = driven(p.xyz, v, swept);
	sp += 0.12 * length(w - v);
	if (k.z < 2.5) k.z = max(k.z, min(1.3 * swept, 2.4));  // the ring glows
	p.xyz += w * dt;
	k.x = mix(k.x, sp, 1.0 - exp(-dt * 0.9));
	imageStore(pos, i, p);
	imageStore(look, i, k);
}

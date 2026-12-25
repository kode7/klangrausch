#[compute]
#version 450
#include "fluid_common.glslinc"
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
layout(set = 0, binding = 1) uniform sampler3D vel;
layout(set = 0, binding = 2) uniform sampler3D curl;
layout(set = 0, binding = 3, rgba16f) writeonly uniform image3D dst;
#include "res://compute/hands.glslinc"
#define C(o) textureLodOffset(curl, uv, 0.0, o).w
void main() {
	ivec3 i = ivec3(gl_GlobalInvocationID);
	vec3 uv = (vec3(i) + 0.5) / u.c.x, x = world(i);
	float dt = u.a.x;
	vec3 v0 = textureLod(vel, uv, 0.0).xyz;
	vec3 mid = uv - v0 * dt * 0.5 / u.c.y;
	vec3 v = textureLod(vel, uv - textureLod(vel, mid, 0.0).xyz * dt / u.c.y, 0.0).xyz;
	// Vorticity confinement returns the small eddies the grid would smear out.
	vec3 g = vec3(C(ivec3(1,0,0)) - C(ivec3(-1,0,0)), C(ivec3(0,1,0)) - C(ivec3(0,-1,0)), C(ivec3(0,0,1)) - C(ivec3(0,0,-1)));
	v += u.c.w * H * dt * cross(g / (length(g) + 1e-4), textureLod(curl, uv, 0.0).xyz);
	for (int k = 0; k < 16; k++) {
		vec4 p = u.em[k * 3];
		vec3 d = x - p.xyz;
		v += u.em[k * 3 + 1].xyz * exp(-dot(d, d) / (p.w * p.w)) * dt;
	}
	v = swept(x, v, dt);
	float r = length(x);
	// Leave a calm pocket around the listener's head and die out before the walls.
	v += x / max(r, 0.05) * smoothstep(1.1, 0.4, r) * 5.0 * dt;
	v += vec3(-x.z, 0.0, x.x) * 0.05 * dt;
	v *= exp(-dt * 0.22) * smoothstep(0.5, 0.42, max(max(abs(uv.x - 0.5), abs(uv.y - 0.5)), abs(uv.z - 0.5)));
	float s = length(v);
	imageStore(dst, i, vec4(v * min(1.0, 7.0 / max(s, 1e-3)), 0.0));
}

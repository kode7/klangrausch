#[compute]
#version 450
#include "fluid_common.glslinc"
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
layout(set = 0, binding = 1) uniform sampler3D prs;
layout(set = 0, binding = 2) uniform sampler3D dvg;
layout(set = 0, binding = 3, r32f) writeonly uniform image3D dst;
#define P(o) texelFetch(prs, clamp(i + o, ivec3(0), ivec3(int(u.c.x) - 1)), 0).x
void main() {
	ivec3 i = ivec3(gl_GlobalInvocationID);
	float s = P(ivec3(1,0,0)) + P(ivec3(-1,0,0)) + P(ivec3(0,1,0)) + P(ivec3(0,-1,0)) + P(ivec3(0,0,1)) + P(ivec3(0,0,-1));
	imageStore(dst, i, vec4((s - texelFetch(dvg, i, 0).x) / 6.0));
}

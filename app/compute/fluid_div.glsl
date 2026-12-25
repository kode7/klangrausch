#[compute]
#version 450
#include "fluid_common.glslinc"
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
layout(set = 0, binding = 1) uniform sampler3D vel;
layout(set = 0, binding = 2, r32f) writeonly uniform image3D dst;
#define V(o) textureLodOffset(vel, uv, 0.0, o)
void main() {
	ivec3 i = ivec3(gl_GlobalInvocationID);
	vec3 uv = (vec3(i) + 0.5) / u.c.x;
	float d = V(ivec3(1,0,0)).x - V(ivec3(-1,0,0)).x + V(ivec3(0,1,0)).y - V(ivec3(0,-1,0)).y + V(ivec3(0,0,1)).z - V(ivec3(0,0,-1)).z;
	imageStore(dst, i, vec4(d * 0.5 * H));
}

#[compute]
#version 450
#include "fluid_common.glslinc"
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
layout(set = 0, binding = 1) uniform sampler3D vel;
layout(set = 0, binding = 2, rgba16f) writeonly uniform image3D dst;
#define V(o) textureLodOffset(vel, uv, 0.0, o).xyz
void main() {
	ivec3 i = ivec3(gl_GlobalInvocationID);
	vec3 uv = (vec3(i) + 0.5) / u.c.x;
	vec3 x0 = V(ivec3(-1,0,0)), x1 = V(ivec3(1,0,0)), y0 = V(ivec3(0,-1,0)), y1 = V(ivec3(0,1,0)), z0 = V(ivec3(0,0,-1)), z1 = V(ivec3(0,0,1));
	vec3 w = vec3((y1.z - y0.z) - (z1.y - z0.y), (z1.x - z0.x) - (x1.z - x0.z), (x1.y - x0.y) - (y1.x - y0.x)) * 0.5 / H;
	imageStore(dst, i, vec4(w, length(w)));
}

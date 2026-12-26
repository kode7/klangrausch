#[compute]
#version 450
#include "fluid_common.glslinc"
// The same flow on another grid.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 8) in;
layout(set = 0, binding = 1) uniform sampler3D from;
layout(set = 0, binding = 2, rgba16f) writeonly uniform image3D to;
void main() {
	ivec3 i = ivec3(gl_GlobalInvocationID);
	imageStore(to, i, textureLod(from, (vec3(i) + 0.5) / vec3(imageSize(to)), 0.0));
}

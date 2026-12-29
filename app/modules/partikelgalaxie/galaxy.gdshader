shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, skip_vertex_transform;
#include "res://shaders/common.gdshaderinc"
uniform float burst = 0.0;
uniform float groove = 0.0;
uniform vec4 wells[2];  // before each fist: place, how much it has gathered
varying vec3 tint;
varying vec2 corner;
void vertex() {
	float id = VERTEX.x, r1 = VERTEX.y, r2 = VERTEX.z;
	corner = UV;
	float r = 0.35 + pow(r1, 1.25) * 6.0 - 0.3;
	float arm = floor(hash1(id * 91.7) * 4.0) * TAU / 4.0;
	float a = arm + log(r + 0.4) * mix(2.3, 1.2, groove) + (r2 - 0.5) * 0.9 + a_phase * 0.55 / (0.5 + r * 0.45);
	float s = spec(clamp(r / 7.5, 0.0, 0.9));
	float thick = (hash1(id * 37.1) - 0.5);
	vec3 p = vec3(cos(a) * r, thick * thick * thick * 5.0 * exp(-r * 0.3) + thick * 0.35, sin(a) * r);
	p.y += s * 0.9 * sin(a * 2.0 + r * 1.7 - a_phase * 2.0);
	vec3 out_dir = normalize(p + vec3(0.0, (r2 - 0.5) * 2.5, 0.0) + 1e-4);
	p += out_dir * burst * smoothstep(0.0, 1.5, r) * (0.3 + 1.6 * hash1(id * 11.3));
	for (int n = 0; n < 2; n++) {
		if (wells[n].w < 0.002) continue;
		float ring = 0.15 + 0.75 * r2 * hash1(id * 7.7), turn = r1 * 47.0 + TIME * (n == 0 ? 1.0 : -1.0) * 0.9 / sqrt(ring + 0.1);
		vec3 there = wells[n].xyz + ring * vec3(cos(turn), 0.35 * sin(turn), 0.93 * sin(turn));
		p = mix(p, there, smoothstep(0.0, 1.0, wells[n].w * smoothstep(4.5, 1.5, distance(p, wells[n].xyz)) * step(hash1(id * 3.3), 0.6)));
	}
	float size = (0.012 + 0.030 * hash1(id * 5.7) * hash1(id * 3.1)) * (0.8 + 1.6 * s);
	VERTEX = (MODELVIEW_MATRIX * vec4(p, 1.0)).xyz;
	size *= smoothstep(0.25, 0.9, -VERTEX.z) + 0.0;
	VERTEX.xy += corner * size;
	tint = mix(pal(0.55 + r * 0.07 + arm * 0.05 + (r2 - 0.5) * 0.353), vec3(1.0, 0.85, 0.65), exp(-r * 0.9)) * (0.45 + 1.1 * s) * mix(0.28, 1.0, smoothstep(0.0, 1.8, r));
	tint = mix(tint, mix(mix(vec3(1.0, 0.60, 0.15), vec3(1.0, 0.20, 0.45), smoothstep(0.5, 2.2, r)), vec3(0.05, 0.80, 0.75), smoothstep(2.2, 4.5, r)) * dot(tint, vec3(0.45)), 0.75 * groove);
}
void fragment() {
	float d = max(1.0 - length(corner), 0.0);
	ALBEDO = display(attuned(tint) * d * d * share_of(WHERE, glowing(tint)));
}

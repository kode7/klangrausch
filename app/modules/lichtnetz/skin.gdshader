shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
#include "res://shaders/common.gdshaderinc"
#include "web.gdshaderinc"
varying vec3 home;
varying vec3 at;

void vertex() {
	home = vec3(VERTEX.x, 0.0, VERTEX.z);
	VERTEX = home + pushed(home, 1.0) + vec3(0.0, 0.06 * smoothstep(1.6, 2.4, length(home.xz)) - 0.004, 0.0);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// The cloth one dances on: hardly there, until somebody steps on it.
void fragment() {
	if (gone(WHERE)) discard;
	float r = length(home.xz);
	if (r > 2.35) discard;
	vec2 weave = abs(fract(home.xz * mat2(vec2(0.966, 0.259), vec2(-0.259, 0.966)) * 22.0) - 0.5);
	float far = length(VERTEX), fine = smoothstep(5.0, 1.5, far);
	float thread = mix(0.35, smoothstep(0.40, 0.48, max(weave.x, weave.y)), fine);
	float light = 0.0;
	for (int i = 0; i < 6; i++) if (steps[i].w > 0.0) {
		float d = length(home.xz - steps[i].xy), t = steps[i].z;
		light += steps[i].w * (bump(d / 0.20) * exp(-t * 1.8) * 0.9 + bump((d - 1.7 * t) / 0.13) * exp(-t * 2.0));
	}
	vec3 c = mix(low, high, r / 2.35) * (0.035 + 0.05 * a_calm) * (0.4 + 1.6 * thread) * (1.0 - 0.6 * hush);
	c += low * passing(home) * thread * 0.35;
	c += mix(spark, low, 0.25) * light * (0.12 + 0.75 * thread);
	c *= smoothstep(2.35, 1.7, r);
	c = attuned(c, 0.05);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

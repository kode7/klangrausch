shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_premul_alpha;
#include "res://shaders/common.gdshaderinc"
#include "ice.gdshaderinc"
varying vec3 at;
varying vec3 nn;
varying float along;
varying float far_out;
varying flat float big;
varying flat float tone;
varying flat float fresh;

void vertex() {
	int i = int(UV.x + 0.5);
	float g = grown[i];
	tone = ways[i].w;
	// It grows as snow does: a needle starts when the arm it stands on has come that far.
	vec3 p = VERTEX;
	vec2 base = CUSTOM0.xy;
	float reach = clamp((g - CUSTOM0.z) / CUSTOM0.w, 0.0, CUSTOM0.z == 0.0 ? 1.35 : 1.15);
	p = vec3(base, 0.0) + (p - vec3(base, 0.0)) * vec3(reach, reach, min(1.0, reach * 2.0));
	fresh = bump((reach - 0.6) * 2.5);
	along = length(VERTEX.xy - base);
	far_out = length(p.xy);
	big = feet[i].w;
	vec3 z = normalize(ways[i].xyz), x = normalize(cross(vec3(0.0, 1.0, 0.0), z)), y = cross(z, x);
	float a = clock * 0.05 * (tone - 0.5) + tone * 6.0;
	vec3 xx = x * cos(a) + y * sin(a), yy = y * cos(a) - x * sin(a);
	// The arms bend forward a little, like the petals of a flower.
	p.z += 0.22 * far_out * far_out * (0.4 + 0.6 * open);
	p.z += 0.05 * shake * far_out * sin(clock * 31.0 + tone * 90.0 + UV.y * 2.1);  // and quiver with the bass drum
	VERTEX = reach <= 0.0 ? vec3(0.0, -900.0, 0.0) : stalk(i, 1.0) + (xx * p.x + yy * p.y + z * p.z) * big;
	nn = xx * NORMAL.x + yy * NORMAL.y + z * NORMAL.z;
	at = VERTEX;
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz;
	vec3 v = at - eye;
	float far = length(v);
	v /= max(far, 0.001);
	vec3 n = normalize(nn);
	if (dot(n, v) > 0.0) n = -n;
	float loud = spec_calm(0.03 + 0.90 * tone), dense;
	float inner = (0.55 * loud * (1.0 - smoothstep(0.0, 0.55, far_out)) + 0.45 * fresh * smoothstep(0.4, 1.0, far_out) + 0.25 * open) * (1.0 - 0.7 * hush);
	vec3 c = clear_ice(n, v, inner, 0.05, dense);
	c += ice * lit_by_hand(normalize((MODEL_MATRIX * vec4(at, 1.0)).xyz - a_centre), 26.0) * 0.45;
	float alpha = dense * smoothstep(0.35, 0.9, far);
	c = mix(c, around(vec3(v.x, 0.04, v.z)), smoothstep(8.0, 40.0, far) * 0.5);
	c = attuned(c, 0.06);
	float s = share_of(WHERE, glowing(c));
	ALBEDO = display(c * s) * smoothstep(0.35, 0.9, far);
	ALPHA = alpha * s;
}

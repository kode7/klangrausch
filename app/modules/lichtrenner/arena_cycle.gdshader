shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "arena_rays.gdshaderinc"
// Black shell with a thin bright outline; the wheels' rims and the seams glow.
uniform float burning = 0.0;
instance uniform vec3 tint : source_color = vec3(1.0, 0.4, 0.05);
varying vec3 at;
varying vec3 normal;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
	normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
void fragment() {
	float share = share_of(at, 0.2);
	if (mix_side != 0.0 && share < 0.6) discard;
	vec3 eye = normalize(at - ((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre));
	vec3 n = normalize(normal);
	if (dot(n, eye) > 0.0) n = -n;
	float fresnel = 0.05 + 0.95 * pow(max(1.0 - max(dot(-eye, n), 0.0), 0.0), 4.0);
	vec3 r = reflect(eye, n);
	// Black lacquer: it shows the sky, the sun, the glowing horizon and two long lamps above.
	vec3 around = haze(r) * 1.6 + sunlight(r).rgb * 1.2 + vec3(0.10, 0.45, 0.75) * exp(-abs(r.y - 0.02) * 26.0) * 0.8;
	if (rays && burning < 0.5) around = mirrored(at, eye, n, true) * 1.5;
	around += vec3(0.55, 0.75, 1.0) * smoothstep(0.05, 0.0, abs(abs(r.x) - 0.38) - 0.05) * smoothstep(0.35, 0.8, r.y) * 0.8;
	vec3 shell = vec3(0.006, 0.007, 0.010) + around * (0.10 + 0.9 * fresnel) + tint * 0.05 * (0.4 + 0.6 * max(-n.y, 0.0));
	shell += tint * fresnel * 0.20;
	ALBEDO = mix(shell, tint * 1.25 + 0.12, burning) * share * in_view(VERTEX);
}

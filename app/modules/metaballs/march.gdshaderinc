varying vec3 ro;
varying vec3 vp;
void vertex() {
	// EYE_OFFSET makes the ray origin correct for each eye in multiview.
	ro = (inverse(MODELVIEW_MATRIX) * vec4(EYE_OFFSET, 1.0)).xyz;
	vp = VERTEX;
}
vec2 sphere_hit(vec3 o, vec3 d, float r) {
	float b = dot(o, d), c = dot(o, o) - r * r, h = b * b - c;
	if (h < 0.0) return vec2(-1.0);
	h = sqrt(h);
	return vec2(max(-b - h, 0.0), -b + h);
}

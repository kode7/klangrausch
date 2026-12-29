shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
// The body of the listener: dark limbs whose edges glow. Every limb is a capsule that is thicker at
// one end; COLOR holds both radii, the length and how much it is lit.
uniform vec3 color : source_color = vec3(0.2, 0.9, 1.0);
uniform vec3 color2 : source_color = vec3(1.0, 0.3, 0.8);
uniform float shine = 0.6;  // follows the music slowly
uniform float run = 0.0;  // light that runs from the heart to hands and feet, metres
uniform vec3 heart = vec3(0.0);
varying flat vec4 limb;
varying float along;
varying vec3 out_of;
void vertex() {
	limb = INSTANCE_CUSTOM;
	bool top = VERTEX.y > 0.0;
	vec3 round_end = VERTEX - vec3(0.0, top ? 1.0 : -1.0, 0.0);
	VERTEX = round_end * (top ? limb.y : limb.x) + vec3(0.0, top ? limb.z : 0.0, 0.0);
	along = distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, heart);
	out_of = normalize(mat3(MODEL_MATRIX) * NORMAL);
}
void fragment() {
	float near = length(VERTEX);
	if (near < 0.13) discard;  // nothing inside the head
	float face = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = (1.0 - face) * (1.0 - face);
	float wave = 0.5 + 0.5 * cos((along - run) * 5.0);
	vec3 tone = mix(color, color2, smoothstep(0.75, 0.10, along));
	tone -= 0.8 * min(tone.r, min(tone.g, tone.b));  // no grey where the two meet
	// Lit like hands and arms, see hand.gdshader.
	vec3 o = normalize(out_of);
	float above = clamp(dot(o, normalize(vec3(0.35, 0.85, 0.30))) * 0.6 + 0.4, 0.0, 1.0), below = clamp(dot(o, normalize(vec3(-0.5, -0.7, 0.2))), 0.0, 1.0);
	vec3 c = tone * (0.012 + 0.085 * above * above + rim * rim * (0.34 + 0.40 * shine) + rim * (0.07 + 0.13 * wave * shine)) + color2 * 0.030 * below;
	c += mix(tone, vec3(1.0), 0.25) * limb.w * (0.10 + 0.55 * rim);
	c = c * smoothstep(0.13, 0.22, near);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	c = sqrt(max(c, vec3(0.0)));  // it shows the numbers as they are, see display() in common.gdshaderinc
#endif
	ALBEDO = c;
}

shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;
// Hand and arm of the listener, see hand.gd: dark and smooth like the rest of the body. Two soft lights
// show how it is shaped, its edges glow, and what it does lights it from within.
uniform vec4 bones[60];  // three rows for each of the 20
uniform vec3 color : source_color = vec3(0.2, 0.9, 1.0);
uniform vec3 color2 : source_color = vec3(1.0, 0.3, 0.8);
uniform float shine = 0.6;  // follows the music slowly
uniform float run = 0.0;  // light that runs from the heart to the hands, metres
uniform vec3 heart = vec3(0.0);
uniform float pinch = 0.0;
uniform float fist = 0.0;
uniform float sleeve = 0.0;  // 1: an arm follows, 0: the hand ends in rings of light
uniform bool arm = false;
varying vec3 rest;  // where this spot is on a hand at rest
varying float along;
varying vec3 out_of;  // normal in the room

void vertex() {
	rest = VERTEX;
	vec3 v = vec3(0.0), n = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		int b = int(CUSTOM0[i] * 255.0 + 0.5) * 3;
		vec4 p = vec4(VERTEX, 1.0);
		v += CUSTOM1[i] * vec3(dot(bones[b], p), dot(bones[b + 1], p), dot(bones[b + 2], p));
		n += CUSTOM1[i] * vec3(dot(bones[b].xyz, NORMAL), dot(bones[b + 1].xyz, NORMAL), dot(bones[b + 2].xyz, NORMAL));
	}
	VERTEX = v / max(CUSTOM1.x + CUSTOM1.y + CUSTOM1.z + CUSTOM1.w, 0.01);
	NORMAL = normalize(n);
	out_of = normalize(mat3(MODEL_MATRIX) * NORMAL);
	along = distance((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, heart);
}

void fragment() {
	float near = length(VERTEX);
	if (near < 0.05) discard;
	// Behind the wrist it goes over into rings, thinner and thinner.
	float gone = arm ? 0.0 : (1.0 - sleeve) * smoothstep(0.006, 0.058, rest.z), ring = abs(fract(rest.z * 95.0) - 0.5) * 2.0;
	if (gone > 0.0 && ring > 1.02 - gone) discard;
	if (sleeve > 0.5 && !arm && rest.z > 0.012) discard;
	vec3 n = normalize(NORMAL), v = normalize(VIEW), o = normalize(out_of);
	float face = clamp(dot(n, v), 0.0, 1.0), rim = (1.0 - face) * (1.0 - face);
	float wave = 0.5 + 0.5 * cos((along - run) * 5.0);
	vec3 tone = mix(color, color2, smoothstep(0.75, 0.10, along));
	tone -= 0.8 * min(tone.r, min(tone.g, tone.b));  // no grey where the two meet
	// One light from above, a weak one in the other colour from below.
	float above = clamp(dot(o, normalize(vec3(0.35, 0.85, 0.30))) * 0.6 + 0.4, 0.0, 1.0), below = clamp(dot(o, normalize(vec3(-0.5, -0.7, 0.2))), 0.0, 1.0);
	vec3 up = normalize((VIEW_MATRIX * vec4(0.25, 0.9, 0.30, 0.0)).xyz);
	float gloss = pow(clamp(dot(reflect(-v, n), up), 0.0, 1.0), 26.0);
	vec3 c = tone * (0.012 + 0.085 * above * above) + color2 * 0.030 * below;
	c += tone * (rim * rim * (0.34 + 0.40 * shine) + rim * (0.07 + 0.13 * wave * shine));
	c += mix(tone, vec3(1.0), 0.35) * gloss * 0.10;
	// Nails, a little brighter, with a rim.
	float nail = length(max(abs(UV) - vec2(0.42, 0.45), vec2(0.0))) / 0.55, soft = fwidth(nail) + 0.02;
	float plate = 1.0 - smoothstep(1.0 - soft, 1.0 + soft, nail), edge = plate * smoothstep(0.62, 1.0, nail);
	c += mix(tone, vec3(1.0), 0.30) * (plate * (0.035 + 0.16 * gloss) + edge * 0.10);
	// What it does: a pinch lights thumb and index finger from their tips, a fist the whole palm.
	float inside = arm ? 0.0 : 1.0;
	float tip = smoothstep(-0.095, -0.175, rest.z) * smoothstep(0.012, 0.030, rest.y) + smoothstep(-0.050, -0.105, rest.z) * smoothstep(0.046, 0.060, rest.y);
	float hold = smoothstep(-0.02, 0.022, rest.x) * smoothstep(0.0, -0.05, rest.z);
	c += inside * mix(tone, vec3(1.0), 0.25) * (min(tip, 1.0) * pinch * (0.16 + 0.55 * rim) + hold * fist * 0.14 + fist * rim * 0.35);
	if (gone > 0.0) c += tone * gone * (0.10 + 0.25 * shine) * (1.0 - gone);
	c = c * smoothstep(0.05, 0.14, near);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	c = sqrt(max(c, vec3(0.0)));  // it shows the numbers as they are, see display() in common.gdshaderinc
#endif
	ALBEDO = c;
}

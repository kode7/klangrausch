shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "night.gdshaderinc"
const int STEPS = 6;
uniform vec4 steps[STEPS];  // x, z, age, strength: where the feet have been
uniform float throb = 9.0;
uniform float joy = 0.0;
uniform float thrust = 0.5;

varying vec3 body;  // on the glider
varying vec3 at;
varying vec3 nn;
varying vec4 mark;  // metres to the rim, -1 below .. 1 on top, along the wing 0..1, along the chord 0..1

void vertex() {
	body = VERTEX;
	mark = vec4(UV2.x, UV2.y, abs(UV.x), UV.y);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	nn = mat3(MODEL_MATRIX) * NORMAL;
}

// How bright the light is that runs from the nose to the tips of the wings.
float pulse_at(float t, float s) {
	float run = t * 0.42 - s;
	return bump(run * 6.0) + 0.45 * smoothstep(0.0, 0.9, run) * exp(-max(run, 0.0) * 2.2);
}

float line(float x, float wide) {
	float w = fwidth(x);
	return smoothstep(wide + w, wide, abs(x)) * clamp(wide / max(w, 1e-5) * 1.4, 0.0, 1.0);
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz;
	vec3 v = normalize(at - eye), n = normalize(nn);
	if (dot(n, v) > 0.0) n = -n;
	vec3 r = reflect(v, n);
	float fresnel = 0.05 + 0.95 * pow(clamp(1.0 + dot(v, n), 0.0, 1.0), 5.0);
	vec2 p = body.xz;
	float top = step(0.0, mark.y), rim = mark.x, s = mark.z;
	// Plates of dark metal with seams between them, rougher where one stands.
	float ribs = abs(fract(s * 7.0) - 0.5) - 0.5, chord = abs(fract((mark.w + s * 0.35) * 5.0) - 0.5) - 0.5;
	float seams = max(line(ribs, 0.012), line(chord, 0.014) * smoothstep(0.17, 0.20, s));
	float plate = hash2(floor(vec2(s * 7.0 + 0.5, (mark.w + s * 0.35) * 5.0 + 0.5)) + sign(p.x) * 3.0) * smoothstep(0.17, 0.20, s) + 0.5 * smoothstep(0.20, 0.17, s);
	vec2 hex = p * 21.0;
	hex.x += 0.5 * mod(floor(hex.y), 2.0);
	float grip = bump(length(fract(hex) - 0.5) * 4.0) * smoothstep(1.35, 1.05, length(p)) * top * smoothstep(6.0, 1.5, length(at - eye));
	vec3 c = mix(night * 1.3, vec3(0.34, 0.38, 0.46), 0.50) * (0.60 + 0.30 * plate + 0.45 * grip + 0.18 * noise2(p * vec2(3.0, 60.0))) * (1.0 - 0.80 * seams);
	c *= 0.62 + 0.38 * n.y + 0.85 * max(dot(n, moon), 0.0) * lit;
	c += glow * seams * top * (0.05 + 0.20 * pulse_at(throb, s)) * smoothstep(1.2, 0.0, s);
	vec3 h = normalize(moon - v);
	c += mix(glow, vec3(1.0), 0.6) * pow(max(dot(n, h), 0.0), 60.0) * 0.5 * lit;
	c += sky_colour(r) * fresnel * 0.9 + moonlight(r) * fresnel * 0.35;
	// Light runs along the rim, from the nose to the tips of the wings with every beat.
	float pulse = pulse_at(throb, s);
	float edge = line(rim - 0.030, 0.012) + 0.55 * exp(-rim * 26.0);
	c += glow * edge * (0.50 + 0.75 * pulse * (1.0 - 0.8 * hush));
	c += spark * (line(rim - 0.21, 0.0045) * 0.75 + line(rim - 0.25, 0.0025) * 0.45) * top * (0.45 + 0.35 * a_calm + 0.6 * pulse);
	// Vents over the engines.
	vec2 vent = (vec2(abs(p.x), p.y) - vec2(0.62, 0.86)) / vec2(0.13, 0.20);
	float slots = step(0.5, fract(vent.y * 2.5)) * smoothstep(1.0, 0.9, max(abs(vent.x), abs(vent.y)));
	c += spark * slots * top * (0.12 + 0.55 * thrust);
	// The deck answers the feet, and dancing sends rings over it.
	float trod = 0.0;
	for (int i = 0; i < STEPS; i++) {
		vec4 t = steps[i];
		if (t.w <= 0.0) continue;
		float d = length((p - t.xy) * vec2(1.35, 1.0));
		trod += t.w * smoothstep(1.6, 0.1, t.z) * (exp(-d * d * 50.0) * 0.5 + bump((d - 0.10 - 0.55 * t.z) * 22.0) * 0.7);
	}
	trod += joy * bump((length(p) - throb * 0.9) * 9.0) * exp(-throb * 0.6) * 0.9;
	c += mix(glow, vec3(1.0), 0.2) * trod * top * (0.30 + 0.80 * grip);
	c += spark * exp(-rim * 5.0) * (1.0 - top) * (0.20 + 0.3 * thrust);
	c += lit_by_hand(normalize(at - a_centre), 16.0) * glow * 0.12;
	c = attuned(c, 0.08);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

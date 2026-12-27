shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "ice.gdshaderinc"
varying vec3 at;

float drift(vec2 p) {
	float r = length(p);
	return smoothstep(9.0, 34.0, r) * (noise2(p * 0.06 + 4.0) * 3.4 - 1.0) + smoothstep(45.0, 130.0, r) * 9.0 * noise2(p * 0.035);
}

void vertex() {
	at = VERTEX;
	at.y = max(drift(VERTEX.xz), 0.0);
	VERTEX = at;
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz;
	vec3 v = at - eye;
	float far = length(v), r = length(at.xz);
	v /= max(far, 0.001);
	float fine = 1.0 / (1.0 + far * far * 0.012), snow = smoothstep(0.02, 0.5, at.y) + 0.8 * smoothstep(0.50, 0.68, noise2(at.xz * 0.55 + 9.0)) * smoothstep(2.2, 5.0, r);
	snow = clamp(snow, 0.0, 1.0);
	vec2 e = vec2(0.03, 0.0);
	float h0 = noise2(at.xz * 3.0), hx = noise2(at.xz * 3.0 + vec2(0.1, 0.0)), hz = noise2(at.xz * 3.0 + vec2(0.0, 0.1));
	vec3 n = normalize(vec3((h0 - hx) * (0.10 + 0.7 * snow), 1.0, (h0 - hz) * (0.10 + 0.7 * snow)) * vec3(fine, 1.0, fine) + vec3(0.0, 0.0001, 0.0));
	vec3 rough = n + (vec3(noise2(at.xz * 9.0), 0.5, noise2(at.xz * 9.0 + 17.0)) - 0.5) * vec3(0.05, 0.0, 0.16);
	vec3 mirror = reflect(v, normalize(rough));
	mirror.y = abs(mirror.y);
	float f = 0.04 + 0.96 * pow(clamp(1.0 + dot(v, n), 0.0, 1.0), 5.0);
	// Down into the clear ice, layer by layer. Light from below shines through the cracks.
	vec3 deep = low_down * 0.10 + high_up * 0.6;
	vec2 slide = v.xz / max(-v.y, 0.18);
	float wave = trodden(at.xz) + joy * 0.7 * bump((r - 3.6 * throb) / 0.4) * exp(-throb * 1.8);
	float burst = bump((r - ring) / 2.2) * open;
	// Each crack is a sheet that goes down: the same line again and again, paler the deeper.
	vec2 bent = at.xz + 0.10 * vec2(noise2(at.xz * 2.1), noise2(at.xz * 2.1 + 7.0));
	for (int i = 0; i < 4; i++) {
		float z = 0.02 + 0.075 * float(i) * float(i), pale = exp(-float(i) * 0.75), wide = (0.014 + 0.026 * float(i) + 0.0022 * far) * (0.35 + 1.3 * noise2(at.xz * 0.9 + 31.0));
		float w = smoothstep(wide, 0.0, crack((bent + slide * z) * 0.62)) * pale;
		if (i == 0) w = max(w, 0.45 * smoothstep(0.030 + 0.004 * far, 0.0, crack((bent + slide * 0.05) * 1.9 + 5.0)) * smoothstep(0.45, 0.65, noise2(at.xz * 0.7)));
		deep += ice * w * (0.20 + 0.10 * a_calm);
		deep += mix(glow, ice, 0.15) * w * (0.10 * a_calm + 1.4 * wave + 1.6 * burst) * (1.0 - 0.6 * hush);
		// Bubbles, frozen on their way up.
		if (i > 1) continue;
		vec2 g = (at.xz + slide * (0.10 + 0.22 * float(i))) * 7.0 + float(i) * 3.7, cell = floor(g);
		float who = hash2(cell), size = 0.08 + 0.16 * fract(who * 91.0), l = length(fract(g) - 0.5);
		if (who > 0.86) deep += ice * smoothstep(size + 0.03, size, l) * (0.15 + smoothstep(size * 0.5, size, l)) * pale * 0.26 * fine;
	}
	// A star of cracks under each step.
	for (int i = 0; i < 6; i++) if (steps[i].w > 0.0) {
		vec2 d = at.xz - steps[i].xy;
		float l = length(d), a = atan(d.x, d.y), own = floor(steps[i].x * 40.0);
		float turn = a * 1.7507 + own * 0.37, ray = floor(turn), luck = hash1(mod(ray - floor(own * 0.37), 11.0) + own), long = 0.14 + 0.50 * luck;
		// It bends once or twice, but between the bends it runs straight.
		ray = abs(turn - ray - 0.5 + 0.55 * (luck - 0.5) + (abs(fract(l * (2.2 + 2.0 * luck) + luck) - 0.5) - 0.25) * 0.55 * smoothstep(0.02, 0.2, l));
		float out_to = long * smoothstep(0.0, 0.16, steps[i].z);
		float line = smoothstep(0.011 / max(l, 0.03) * (1.2 - l / long * 0.8), 0.0, ray) * smoothstep(out_to, out_to - 0.05, l);
		deep += mix(glow, vec3(1.0), 0.35) * steps[i].w * exp(-steps[i].z * 1.4) * (line * 1.3 + bump(l / 0.13) * 0.5);
	}
	vec3 c = deep * (1.0 - f) + around(mirror) * f * 1.1 + around(mirror) * 0.05;
	// Snow lies where the wind has left it.
	vec3 lit = vec3(max(dot(n, at_a), 0.0), max(dot(n, at_b), 0.0), max(dot(n, at_c), 0.0));
	vec3 white = (moon_a * lit.x * 0.85 + moon_b * lit.y * 0.30 + moon_c * lit.z * 0.18 + low_down * 0.30) * mix(ice, vec3(1.0), 0.4);
	white += step(0.988, hash2(floor(at.xz * 60.0))) * 0.6 * fine * (0.5 + 0.5 * sin(clock * 2.0 + hash2(floor(at.xz * 60.0)) * 700.0));
	c = mix(c, white * 0.72 * (0.8 + 0.4 * h0), snow * 0.85);
	c += glow * burst * 0.25;
	c += ice * lit_by_hand(normalize((MODEL_MATRIX * vec4(at, 1.0)).xyz - a_centre), 26.0) * 0.14;
	c = mix(c, around(vec3(v.x, 0.02, v.z)), smoothstep(14.0, 95.0, far) * 0.92);
	c = attuned(c, 0.06);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

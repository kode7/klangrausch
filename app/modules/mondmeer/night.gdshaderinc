// What stands in the sky, shared by the sky and by the water that mirrors it.
uniform vec3 moon = vec3(0.0, 0.2, -1.0);  // the way to it
uniform float large = 0.135;  // its radius, as an angle
uniform float lit = 1.0;
uniform float slip = 0.0;  // how far its picture is out of joint
uniform float seed = 0.0;
uniform float phase = 0.0;
uniform float clock = 0.0;
uniform float hush = 0.0;
uniform float torn = 0.0;  // after a drop
uniform vec3 night : source_color = vec3(0.03, 0.06, 0.17);
uniform vec3 glow : source_color = vec3(0.1, 0.8, 1.0);
uniform vec3 spark : source_color = vec3(1.0, 0.16, 0.6);

// The place on its disc, in radii.
vec2 on_moon(vec3 dir) {
	vec3 side = normalize(cross(moon, vec3(0.0, 1.0, 0.0)));
	vec3 up = cross(side, moon);
	return vec2(dot(dir, side), dot(dir, up)) / max(dot(dir, moon), 0.05) / large;
}

float craters(vec2 p, float many) {
	vec2 i = floor(p * many), f = fract(p * many);
	float c = 0.0;
	for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
		vec2 k = vec2(float(x), float(y)), h = i + k;
		float size = 0.16 + 0.30 * hash2(h + 3.7);
		float r = length(k + vec2(hash2(h + 1.3), hash2(h + 9.1)) * 0.8 + 0.1 - f) / size;
		c += (bump((r - 1.0) * 5.0) * 0.55 - (1.0 - smoothstep(0.55, 1.0, r)) * 0.35) * step(0.62, hash2(h + 5.5));
	}
	return c;
}

// How bright it is there: seas, craters, and the shadow that wanders over it within minutes.
float face(vec2 p) {
	float r = dot(p, p);
	if (r > 1.0) return 0.0;
	vec3 n = vec3(p, sqrt(max(1.0 - r, 0.0)));
	vec3 m = n * 1.7 + 0.9 * vec3(noise3(n * 2.3 + 1.0), noise3(n * 2.3 + 21.0), noise3(n * 2.3 + 41.0));
	float seas = noise3(m + 4.0) * 0.55 + noise3(m * 2.7 + 9.0) * 0.28 + noise3(m * 6.9 + 5.0) * 0.17;
	float c = mix(1.0, 0.40, smoothstep(0.40, 0.60, seas));
	vec2 q = p * (1.0 + 0.35 * r);
	c *= 1.0 + craters(q + 7.0, 2.7) * 0.24 + craters(q + 3.0, 6.1) * 0.16;
	c *= 0.80 + 0.24 * noise2(p * 17.0 + 5.0) + 0.14 * noise2(p * 43.0);
	vec3 sun = normalize(vec3(sin(phase) * 1.15, 0.25, 0.85));
	c *= 0.05 + 0.95 * smoothstep(-0.12, 0.42, dot(n, sun));
	return c * 0.92 * (1.0 - smoothstep(0.975, 1.0, sqrt(r)));
}

// The picture slips like that of a broken screen: rows go sideways, blocks jump.
vec2 out_of_joint(vec2 p) {
	if (slip < 0.02) return p;
	float row = floor(p.y * 5.5 + hash1(seed) * 9.0), thin = floor(p.y * 24.0);
	p.x += step(1.0 - 0.75 * slip, hash2(vec2(row, seed + 0.5))) * (hash2(vec2(row + 7.3, seed + 1.7)) - 0.5) * 1.7 * slip;
	p.x += step(1.0 - 0.35 * slip, hash2(vec2(thin + 31.0, seed + 2.5))) * (hash2(vec2(thin + 2.0, seed)) - 0.5) * 0.9 * slip;
	vec2 b = floor(p * vec2(2.2, 4.4));
	if (hash3(vec3(b + 40.0, seed)) > 1.0 - 0.30 * slip) p += (vec2(hash3(vec3(b, seed + 3.0)), hash3(vec3(b, seed + 8.0))) - 0.5) * 0.9 * slip;
	return p;
}

vec3 moonlight(vec3 dir) {
	if (dot(dir, moon) < 0.2) return vec3(0.0);
	vec2 p = on_moon(dir);
	float r = length(p);
	vec3 c = mix(glow, vec3(0.8, 0.9, 1.0), 0.45) * (0.26 * exp(-r * 0.75) + 0.09 * exp(-r * 0.22)) * smoothstep(0.8, 1.05, r);
	if (r < 2.4) {
		vec2 q = out_of_joint(p);
		vec2 apart = vec2(0.16 * slip, 0.0);
		c += face(q + apart) * vec3(0.80, 0.13, 0.42) + face(q - apart) * vec3(0.16, 0.82, 0.68);
	}
	return c * lit;
}

vec3 sky_colour(vec3 dir) {
	float up = max(dir.y, 0.0);
	vec3 c = night * (0.30 + 1.15 * exp(-up * 5.5));
	c += glow * 0.10 * exp(-up * 13.0) * (0.55 + 0.45 * lit);
	return c * (1.0 - 0.45 * hush);
}

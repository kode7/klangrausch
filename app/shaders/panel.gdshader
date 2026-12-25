shader_type spatial;
// A pane of the menu. The 2D content arrives as a texture; this draws what it sits on:
// piano lacquer that mirrors a train's ceiling lights, or a pane framed by neon tubes.
render_mode unshaded, blend_premul_alpha, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D tex : filter_linear, repeat_disable;
uniform vec2 px = vec2(1180.0, 136.0);  // size of the content
uniform float metres = 0.0012;          // per pixel
uniform float height = 136.0;           // only this much is unfolded, counted from the bottom
uniform float fade = 1.0;
uniform bool neon = false;
uniform vec3 lit : source_color = vec3(1.0, 0.18, 0.58);
uniform vec3 lit2 : source_color = vec3(0.13, 0.9, 1.0);
global uniform float a_calm;

uniform mat3 room = mat3(1.0);  // the carriage around the menu; it tilts along when one lies down

varying vec2 at;
varying vec3 world;
varying vec3 side;  // to the right along the pane
varying float across;  // how far along it

void vertex() {
	at = vec2(VERTEX.x / metres + px.x * 0.5, px.y - VERTEX.y / metres);
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	side = normalize(MODEL_MATRIX[0].xyz);
	across = dot(world - MODEL_MATRIX[3].xyz, side);
	side = side * room;
}

float pane(vec2 p) {
	vec2 b = vec2(px.x, height) * 0.5;
	vec2 q = p - vec2(px.x * 0.5, px.y - b.y);
	if (neon) {
		// Two opposite corners are cut off.
		float s = q.x * q.y > 0.0 ? 30.0 : 8.0;
		vec2 a = abs(q) - b;
		return max(max(a.x, a.y), (a.x + a.y + s) * 0.7071);
	}
	vec2 a = abs(q) - b + 16.0;
	return length(max(a, 0.0)) + min(max(a.x, a.y), 0.0) - 16.0;
}

// The texture holds colours already multiplied by their opacity, in sRGB.
vec4 ink(vec2 p) {
	vec2 uv = p / px;
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y > 1.0 || p.y < px.y - height) {
		return vec4(0.0);
	}
	vec4 c = textureLod(tex, uv, 0.0);
	vec3 rgb = c.rgb / max(c.a, 0.001);
	return vec4(pow(rgb, vec3(2.2)) * c.a, c.a);
}

vec3 tubes(vec2 p, float d) {
	float run = p.x / px.x + 0.25 * p.y / px.y + 0.07 * sin(TIME * 0.21);
	vec3 col = mix(lit, lit2, smoothstep(0.2, 0.85, run));
	float t = abs(d + 7.0);
	float power = 0.85 + 0.3 * a_calm;
	vec3 sum = col * (0.55 * exp(-t / 5.0) + 0.16 * exp(-t / 26.0)) * power;
	sum += mix(col, vec3(1.0), 0.65) * 1.5 * smoothstep(2.6, 1.2, t) * power;
	float inner = abs(d + 17.0);
	return sum + mix(lit2, lit, smoothstep(0.2, 0.85, run)) * 0.3 * smoothstep(1.6, 0.4, inner);
}

// The ceiling of a train carriage, seen in the lacquer: two long rows of lamps, and the
// pale panel between them. It stands still in the room, so it glides as the head moves.
float ceiling(vec3 r) {
	if (r.y < 0.03) {
		return 0.0;
	}
	vec3 h = r * (1.5 / r.y);
	float x = dot(h, side) + across;
	float z = dot(h, cross(side, vec3(0.0, 1.0, 0.0)));
	float soft = 0.015 * length(h);
	float row = smoothstep(0.13 + soft, 0.13 - soft, abs(abs(x) - 1.25));
	float gap = smoothstep(0.02, 0.02 + soft, abs(fract(z / 1.8) - 0.5));
	float panel = smoothstep(0.9 + soft, 0.9 - soft, abs(x));
	return (row * gap + 0.10 * panel) * exp(-length(h) * 0.10);
}

void fragment() {
	float d = pane(at);
	float aa = max(fwidth(d), 0.5);
	float body = smoothstep(aa, -aa, d);
	// Four samples per pixel: the picture is finer than the headset, and has no mipmaps.
	vec2 dx = dFdx(at) * 0.25;
	vec2 dy = dFdy(at) * 0.25;
	vec4 c = 0.25 * body * (ink(at + dx * 0.5 + dy * 1.5) + ink(at - dx * 0.5 - dy * 1.5)
		+ ink(at + dx * 1.5 - dy * 0.5) + ink(at - dx * 1.5 + dy * 0.5));
	vec3 back;
	float solid;
	vec3 extra = vec3(0.0);
	float down = (at.y - (px.y - height)) / height;
	if (neon) {
		back = mix(lit2 * 0.010, lit * 0.016, down) + vec3(0.006, 0.003, 0.016);
		solid = 0.92;
		extra = tubes(at, d) * (d > 0.0 ? 1.0 : 0.9);
		// Light runs out before the quad does.
		vec2 rim = max(abs(at - px * 0.5) - px * 0.5, 0.0);
		extra *= smoothstep(88.0, 30.0, max(rim.x, rim.y));
	} else {
		vec3 n = normalize(NORMAL);
		vec3 r = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, n), 0.0)).xyz * room;
		float graze = pow(1.0 - clamp(abs(dot(VIEW, n)), 0.0, 1.0), 3.0);
		back = mix(vec3(0.017, 0.018, 0.021), vec3(0.005, 0.0055, 0.007), smoothstep(0.0, 0.9, down));
		back += vec3(0.92, 0.96, 1.0) * ceiling(r) * (0.13 + 0.6 * graze);
		solid = 0.93;
		// A polished edge catches the light, mostly from above.
		float edge = smoothstep(2.6, 0.6, abs(d + 1.5));
		back += vec3(0.9, 0.95, 1.0) * edge * mix(0.30, 0.03, smoothstep(0.0, 0.25, down));
	}
	vec3 rgb = c.rgb * (neon ? 1.45 : 1.15) + back * solid * body * (1.0 - c.a) + extra;
	ALBEDO = rgb * fade;
	ALPHA = (c.a + solid * body * (1.0 - c.a)) * fade;
}

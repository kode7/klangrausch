shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "studio.gdshaderinc"

varying vec3 at;  // in the studio
varying vec2 face;  // metres from the middle of the front
varying vec3 right;
varying vec3 up;
varying float back;
varying flat vec2 half_size;
varying flat vec4 own;
varying flat float x;  // its part of the music
varying flat float loud;
varying flat int kind_a;
varying flat int kind_b;
varying flat float melt;
varying flat float outward;

// Kinds: 0 loudspeaker, 1 knobs, 2 faders, 3 lamps in a grid, 4 pads, 5 scope, 6 slots, 7 needle, 8 blank
int kind_of(float age, vec2 size, float luck) {
	float h = hash1(luck * 91.7 + age * 3.17 + size.x);
	if (size.x == size.y && size.x > 1.5) return h < 0.44 ? 0 : (h < 0.62 ? 1 : (h < 0.80 ? 4 : (h < 0.92 ? 3 : 5)));
	if (size.x > 2.5) return h < 0.30 ? 5 : (h < 0.60 ? 3 : (h < 0.82 ? 2 : 1));
	if (size.x > size.y) return h < 0.30 ? 7 : (h < 0.50 ? 5 : (h < 0.70 ? 6 : 1));
	if (size.y > size.x) return h < 0.60 ? 2 : (h < 0.80 ? 3 : 1);
	return h < 0.28 ? 1 : (h < 0.48 ? 0 : (h < 0.66 ? 6 : (h < 0.82 ? 8 : 4)));
}

void vertex() {
	own = COLOR;
	float field = 6.2831853 / 48.0, r0 = 4.7 * (1.0 - 0.34 * hush + 0.10 * (spread - 0.5));
	float height = 0.10 + UV.y * 0.56, angle = (UV.x - 24.0) * field;
	// The wall leans inwards towards the top.
	float lean = smoothstep(1.6, 5.4, height) * 0.85;
	float r = r0 - 1.9 * smoothstep(1.4, 5.4, height) * smoothstep(1.4, 5.4, height);
	vec3 way = vec3(sin(angle), 0.0, -cos(angle));
	right = vec3(cos(angle), 0.0, sin(angle));
	vec3 n = normalize(-way * cos(lean) - vec3(0.0, sin(lean), 0.0));
	up = cross(right, n) * -1.0;
	up *= sign(up.y);
	x = clamp(part_of(angle) + 0.05 * (own.r - 0.5), 0.0, 1.0);
	loud = mix(spec_calm(x), spec(x), 0.35) * (0.8 + 0.7 * x);
	float g = gain_of(x);
	outward = 0.10 * own.g + loud * g * (0.30 + 0.75 * own.b) * smoothstep(4.8, 2.2, height) * (1.0 - hush);
	outward += 0.16 * hit(abs(angle) * 2.4 + abs(height - 1.6)) * (0.4 + own.r) * min(g, 1.4);
	// After a drop it all flies apart, each piece in its own way.
	float away = open * (0.35 + 1.25 * own.a);
	half_size = UV2 * 0.5 * vec2(field * r, 0.56 / max(cos(lean), 0.6) * 0.92) - 0.012;
	float inset = 0.014;
	vec3 local = vec3(VERTEX.xy * (half_size - (VERTEX.z < 0.5 ? inset : 0.0)), VERTEX.z < 0.5 ? 0.0 : (VERTEX.z < 2.5 ? -inset : -0.75));
	face = VERTEX.xy * half_size;
	back = -local.z;
	float t = away * (own.r - 0.5) * 1.6, t2 = away * (own.g - 0.5) * 1.2;
	mat3 tip = mat3(vec3(cos(t), 0.0, -sin(t)), vec3(0.0, 1.0, 0.0), vec3(sin(t), 0.0, cos(t))) * mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(t2), sin(t2)), vec3(0.0, -sin(t2), cos(t2)));
	mat3 base = mat3(right, up, n) * tip;
	vec3 middle = way * (r + away * 3.4) + vec3(0.0, height + away * (own.b - 0.35) * 1.6, 0.0) + n * min(outward, r - 2.35);
	VERTEX = middle + base * local;
	right = base[0]; up = base[1];
	at = VERTEX;
	// Every eighth of a bar some of them turn into something else.
	float age = bars * 0.125 + own.r * 1.0;
	kind_b = kind_of(floor(age), UV2, own.b);
	kind_a = kind_of(floor(age) - 1.0, UV2, own.b);
	melt = smoothstep(0.0, 0.055, fract(age));
}

struct Face { float high; float black; vec3 glow; };

// What is on the front: how high it stands out in metres, how dark it is, what shines.
Face front_of(int kind, vec2 p, vec2 s, float px) {
	Face f = Face(0.0, 0.0, vec3(0.0));
	float m = min(s.x, s.y);
	if (kind == 0) {
		float R = m * 0.84, r = length(p) / R;
		float cone = inside(r - 0.90, 0.02 + px / R);
		f.high = 0.020 * bump((r - 0.965) / 0.045);
		f.high -= cone * (0.34 * R * smoothstep(0.80, 0.18, r) - 0.12 * R * a_bass * smoothstep(0.86, 0.6, r) * (1.0 - hush));
		f.high += 0.022 * R * bump((r - 0.83) / 0.05);
		f.high += 0.10 * R * sqrt(max(1.0 - r * r / 0.09, 0.0));
		f.black = cone * mix(0.80, 0.93, smoothstep(0.74, 0.80, r)) * (1.0 - 0.25 * inside(r - 0.30, px / R));
		f.black -= cone * 0.05 * sin(r * 70.0) * smoothstep(0.30, 0.35, r) * smoothstep(0.78, 0.74, r) * smoothstep(0.03, 0.01, px / R);
		f.black = max(f.black, 0.55 * inside(abs(r - 0.965) - 0.05, px / R));
		f.glow = lamp * inside(abs(r - 1.06) - 0.008, px / R) * (0.25 + 1.6 * loud);
	} else if (kind == 1) {
		vec2 n = max(round(s * 2.0 / 0.27), vec2(1.0)), c = s * 2.0 / n, q = p + s;
		vec2 id = clamp(floor(q / c), vec2(0.0), n - 1.0);
		q -= (id + 0.5) * c;
		float R = min(c.x, c.y) * 0.29, r = length(q);
		float v = spec_calm(clamp(x + (id.x + id.y * n.x) / (n.x * n.y) * 0.12 - 0.06, 0.0, 1.0));
		float turn = mix(-2.35, 2.35, clamp(v * 1.3, 0.0, 1.0)), a = atan(q.x, q.y);
		f.high = 0.050 * smoothstep(R + 0.004, R - 0.010, r) + 0.004 * inside(r - R * 1.18, px);
		f.black = inside(r - R, px) * 0.92;
		vec2 hand = vec2(sin(turn), cos(turn));
		float along = dot(q, hand), off = abs(q.x * hand.y - q.y * hand.x);
		f.black *= 1.0 - inside(max(off - 0.0055, max(R * 0.25 - along, along - R * 0.92)), px);
		float ring = inside(abs(r - R * 1.42) - 0.0045, px) * step(abs(a), 2.4);
		f.glow = mix(lamp2, lamp, clamp(v * 1.4, 0.0, 1.0)) * ring * (a < turn ? 1.4 : 0.06);
		f.black = max(f.black, ring * 0.8);
	} else if (kind == 2) {
		float n = max(round(s.x * 2.0 / 0.15), 1.0), c = s.x * 2.0 / n, i = clamp(floor((p.x + s.x) / c), 0.0, n - 1.0);
		vec2 q = vec2(p.x + s.x - (i + 0.5) * c, p.y);
		float v = clamp(spec_calm(clamp(x + (i / n - 0.5) * 0.14, 0.0, 1.0)) * 1.25, 0.0, 1.0), long = s.y * 0.76;
		float slot = inside(max(abs(q.x) - 0.006, abs(q.y) - long), px);
		vec2 k = q - vec2(0.0, mix(-long, long, v) * 0.90);
		float d = rounded(k, vec2(c * 0.30, 0.036), 0.008);
		f.high = -0.012 * slot + (0.040 + 0.010 * smoothstep(0.004, 0.030, abs(k.y))) * smoothstep(0.004, -0.008, d);
		f.black = max(slot, inside(d, px) * 0.92) * (1.0 - inside(max(abs(k.y) - 0.0035, d + 0.004), px));
		float mark = inside(abs(fract((q.y / long * 0.5 + 0.5) * 10.0) - 0.5) - 0.46, 0.02 + px * 8.0);
		f.black = max(f.black, (1.0 - mark) * step(c * 0.16, abs(q.x)) * step(abs(q.x), c * 0.30) * step(abs(q.y), long) * 0.5 * (1.0 - inside(d, px)));
		f.glow = lamp * inside(max(abs(q.x) - 0.004, abs(q.y + long * (1.0 - v * 0.9)) - long * v * 0.9), px) * (1.0 - inside(d, px)) * 0.9;
	} else if (kind == 3) {
		vec2 b = s - 0.035;
		float glass = inside(rounded(p, b, 0.014), px);
		f.high = -0.010 * glass;
		f.black = glass;
		vec2 n = floor(b * 2.0 / 0.042), q = (p + b) / (b * 2.0) * n, id = floor(q);
		float v = spec_calm(clamp((id.x + 0.5) / n.x * 0.9 + 0.03, 0.0, 1.0)) * (0.75 + 0.6 * id.x / n.x) * 1.1, y = (id.y + 0.5) / n.y;
		float dot_of = inside(rounded(fract(q) - 0.5, vec2(0.36), 0.10), 0.04 + px / 0.042);
		f.glow = glass * dot_of * (y < v ? mix(lamp2, lamp, smoothstep(0.35, 0.8, y)) * 1.15 : vec3(0.018));
	} else if (kind == 4) {
		vec2 n = max(round(s * 2.0 / 0.20), vec2(2.0)), c = (s * 2.0 - 0.05) / n, q = p + s - 0.025;
		vec2 id = clamp(floor(q / c), vec2(0.0), n - 1.0);
		q -= (id + 0.5) * c;
		float d = rounded(q, c * 0.41, 0.014), i = id.x + (n.y - 1.0 - id.y) * n.x, many = n.x * n.y;
		float set = step(0.62, hash1(i * 3.7 + own.g * 50.0 + floor(bars * 0.25)));
		float now = mod(floor(bars * 16.0), many), since = mod(now - i + many, many) / 16.0 + fract(bars * 16.0) / 16.0;
		float lit = set * exp(-since * 9.0) * smoothstep(0.0, 0.02, since);
		f.high = (0.020 - 0.012 * lit) * smoothstep(0.004, -0.010, d);
		f.black = inside(d, px) * 0.55;
		f.glow = mix(lamp, lamp2, step(0.5, hash1(i + own.a * 30.0))) * inside(d, 0.02) * (0.035 + 0.10 * set + 0.85 * lit * (1.0 - hush));
	} else if (kind == 5) {
		vec2 b = s - 0.040;
		float glass = inside(rounded(p, b, 0.030), px);
		f.high = -0.012 * glass;
		f.black = glass;
		float y = curve(0.5 + 0.46 * p.x / b.x) * b.y * 0.85 * (1.0 - 0.7 * hush), slope = (curve(0.5 + 0.46 * p.x / b.x + 0.004) * b.y * 0.85 * (1.0 - 0.7 * hush) - y) / (0.004 / 0.46 * b.x);
		float d = abs(p.y - y) / sqrt(1.0 + slope * slope);
		vec2 g = abs(fract((p / b * 0.5 + 0.5) * vec2(8.0 * round(b.x / b.y), 6.0)) - 0.5);
		float net = max(smoothstep(0.46, 0.5, g.x), smoothstep(0.46, 0.5, g.y));
		f.glow = glass * (lamp2 * (inside(d - 0.004, px) * 1.3 + 0.10 * exp(-d * 45.0)) + lamp2 * net * 0.035);
	} else if (kind == 6) {
		vec2 b = s - 0.05;
		float row = abs(fract((p.y + p.x * 0.35) / 0.052) - 0.5) * 0.052;
		float d = max(row - 0.013, rounded(p, b, 0.02));
		f.high = -0.030 * smoothstep(0.004, -0.006, d);
		f.black = inside(d, px) * 0.96;
		f.glow = lamp * inside(d + 0.004, px + 0.004) * (0.03 + 0.55 * loud * loud) * smoothstep(b.x, -b.x, p.x);
	} else if (kind == 7) {
		vec2 b = s - 0.040;
		float pane = inside(rounded(p, b, 0.020), px);
		f.high = -0.014 * pane;
		vec2 q = p + vec2(0.0, b.y * 0.95);
		float r = length(q), a = atan(q.x, q.y), v = mix(-0.85, 0.85, clamp(loud * 1.2, 0.0, 1.0));
		float scale = inside(abs(r - b.y * 1.45) - 0.0035, px) * step(abs(a), 0.86);
		float ticks = inside(abs(r - b.y * 1.52) - 0.018, px) * inside(abs(fract(a * 6.5) - 0.5) - 0.46, 0.03) * step(abs(a), 0.88);
		vec2 hand = vec2(sin(v), cos(v));
		float needle = inside(max(abs(q.x * hand.y - q.y * hand.x) - 0.004, max(r - b.y * 1.62, -dot(q, hand))), px);
		f.black = pane * (needle * 0.95 + (scale + (1.0 - ticks) * step(abs(r - b.y * 1.52), 0.018) * step(abs(a), 0.88)) * 0.6);
		f.glow = pane * (1.0 - needle) * (mix(above, lamp, 0.25) * 0.20 * (0.4 + 0.6 * a_calm) + lamp * scale * smoothstep(0.40, 0.45, a) * 0.8);
	} else {
		float label = inside(rounded(p - vec2(-s.x * 0.35, s.y * 0.62), vec2(s.x * 0.35, 0.007), 0.002), px);
		label = max(label, inside(rounded(p - vec2(-s.x * 0.48, s.y * 0.50), vec2(s.x * 0.22, 0.0035), 0.001), px));
		f.black = label * 0.7;
		f.glow = lamp * inside(length(p - vec2(s.x * 0.62, s.y * 0.62)) - 0.010, px) * (0.3 + 1.2 * loud);
	}
	// A screw in every corner.
	float d = length(abs(p) - s + 0.026);
	f.high -= 0.004 * inside(d - 0.009, 0.002);
	f.black = max(f.black, 0.55 * inside(d - 0.009, px));
	return f;
}

Face mixed(vec2 p, float px) {
	Face b = front_of(kind_b, p, half_size, px);
	if (melt > 0.999) return b;
	Face a = front_of(kind_a, p, half_size, px);
	return Face(mix(a.high, b.high, melt), mix(a.black, b.black, melt), mix(a.glow, b.glow, melt));
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz;
	vec3 v = at - eye;
	float far = length(v);
	v /= max(far, 0.001);
	vec3 n = normalize(cross(dFdx(at), dFdy(at)));
	if (dot(n, v) > 0.0) n = -n;
	vec3 c;
	float px = max(length(fwidth(face)) * 0.6, 0.0004);
	if (back < 0.004) {
		vec3 nz = normalize(cross(right, up));
		if (dot(nz, v) > 0.0) nz = -nz;
		// What stands out hides what is behind it: look along the ray once.
		vec3 slant = vec3(dot(v, right), dot(v, up), dot(v, nz));
		vec2 shift = slant.xy / max(-slant.z, 0.25);
		vec2 p = face;
		float h = mixed(p, px).high;
		h = mixed(p - shift * h, px).high;
		p -= shift * h;
		Face f = mixed(p, px);
		float e = max(0.0022, px);
		vec2 slope = (vec2(mixed(p + vec2(e, 0.0), px).high, mixed(p + vec2(0.0, e), px).high) - f.high) / e;
		slope = clamp(slope, vec2(-3.0), vec2(3.0));
		n = normalize(nz - right * slope.x - up * slope.y);
		vec3 paint = mix(shell * (0.92 + 0.16 * own.g), dark, f.black);
		float edge = min(half_size.x - abs(p.x), half_size.y - abs(p.y));
		float shade = (0.55 + 0.45 * smoothstep(0.0, 0.05, edge)) * clamp(1.0 + f.high * 3.5, 0.35, 1.15);
		c = paint * light_on(at, n, v, mix(0.8, 0.35, f.black)) * shade;
		c += f.glow * (1.0 - 0.75 * hush) * (0.75 + 0.5 * clamp(gain_of(x), 0.0, 2.0)) * 1.05;
	} else {
		c = shell * light_on(at, n, v, 0.7) * exp(-back * 2.6) * 0.8;
		// Between the pieces it glows from behind.
		c += mix(lamp, lamp2, step(0.55, own.b)) * smoothstep(0.06, 0.7, back) * (0.25 + 0.75 * loud + 0.45 * open) * (1.0 - 0.8 * hush);
	}
	c += shell * lit_by_hand(normalize((MODEL_MATRIX * vec4(at, 1.0)).xyz - a_centre), 16.0) * above * 0.35;
	c = attuned(c, 0.08);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

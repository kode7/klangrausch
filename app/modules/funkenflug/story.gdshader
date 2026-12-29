shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
// A little story in the manner of the old 64K demos, all of it computed in here: a spark
// falls into black water, crystals grow where it sank, the world rolls up into a geode,
// at its end waits a dark heart, the spark lights it, and it bursts into stars, one of
// which is the next spark. Visuals._step_story directs; this only draws the moment.
uniform float radius = 200.0;  // the ground is the inside of a tube, at first a very wide one
uniform float down = 1.6;  // from the listener to the ground
uniform float lot = 1.07;  // width of one crystal's place
uniform float around = 1000.0;  // places around the tube
uniform float closed = 0.0;
uniform float grow = 0.0;  // how far growth has spread from the place where the spark sank
uniform float tall = 1.0;
uniform float ground = 1.0;  // light on ground and crystals
uniform float travel = 0.0;  // in lengths of a place
uniform float ripple = 9.0;  // seconds since the drop
uniform vec4 spark = vec4(0.0, 0.0, -2.0, 1.0);
uniform vec4 trail[12];
uniform vec4 heart = vec4(30.0, 2.0, 0.0, 0.0);  // distance, size, light, burst
uniform float tight = 0.0;  // before a drop its plates close and it glows through them
uniform float stars = 0.0;
uniform float ember = 0.0;  // they are embers rather than stars
uniform float fall = 0.0;
uniform vec3 cool = vec3(0.3, 0.6, 1.0);
uniform vec3 warm = vec3(1.0, 0.7, 0.3);
uniform bool rays = false;
uniform float long_lot = 1.07;  // and its length
uniform vec2 beats = vec2(9.0);  // seconds since the last beat and the one before
uniform float sink = 6.0;  // how fast the crystals shrink after it
uniform float leap = 0.0;  // how much they follow the beat at all
const float SPOT = 2.6;  // where it sinks, ahead of the listener
varying vec3 at;
varying flat vec3 eye;
varying flat vec3 leaps;  // hop() for near, farther and far crystals
varying flat vec3 tower;  // how tall they are for a beat: at rest, what a full leap adds, and the tallest of this moment
const float LATE = 0.09;  // seconds until the far ones follow
// With every beat the crystals shoot up, those farther away a moment later, and sink until the next.
float hop(float late) {
	vec2 s = beats - late;
	vec2 up = smoothstep(vec2(0.0), vec2(0.07), s) * exp(-max(s - 0.07, vec2(0.0)) * sink);
	return max(up.x, up.y);
}
void vertex() {
	leaps = vec3(hop(0.0), hop(LATE * 0.5), hop(LATE));
	tower.xy = vec2(1.0 - 0.50 * leap, mix(1.10, 0.85, closed) * leap);
	tower.z = tower.x + tower.y * (beats.x > 0.07 && beats.x < 0.07 + LATE ? 1.0 : max(leaps.x, leaps.z));
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - a_centre;
	eye = (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz - a_centre;
}
vec3 middle() { return vec3(0.0, 0.25, -heart.x); }

vec3 three(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yxz + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}
// Quartz: six sides, a tip, leaning a little. `info`: own number, height on it 0..1, its height, how far it has leapt.
float crystals(vec3 p, out vec4 info) {
	vec2 q = vec2(p.x, p.y + down - radius);
	float r = length(q), h = radius - r, squeeze = r / radius;
	float most = mix(4.4, 0.42 * radius, closed) * tall;
	info = vec4(0.0);
	most *= tower.z;
	// Low along the way, higher to the sides: nothing to look for above that.
	most = min(most, mix(1.35 * tower.z * tall * clamp(abs(p.x) * 0.55 + 1.1, 0.3, 4.2), most, closed));
	if (h > most + 0.3) return (h - most) * 0.86;
	vec2 c = vec2(atan(q.x, -q.y) * radius / lot, p.z / long_lot - travel);
	vec2 base = floor(c - 0.5);
	float best = 0.38 * min(lot, long_lot);
	for (int i = 0; i < 4; i++) {
		vec2 id = base + vec2(float(i & 1), float(i >> 1));
		// Counted from below to both sides: while the world rolls up only the top may be dealt anew.
		float half_way = floor(around * 0.5);
		vec2 key = vec2(mod(id.x + half_way, around) - half_way, mod(id.y, 512.0)) + 0.37;
		vec3 own = three(key);
		float a = own.x, b = own.y, k = own.z, up = 1.0;
		vec2 place = vec2((id.x + 0.5) * lot, (id.y + 0.5) * long_lot);
		if (grow < 60.0) {
			float age = grow - length(place + vec2(0.0, SPOT)) - 0.8 * a;
			if (age <= 0.0) continue;
			up = smoothstep(0.0, 2.4, age) * (1.0 + 0.22 * sin(age * 2.4) * exp(-age * 0.7));
		}
		float high = mix(clamp(abs(place.x) * 0.55 + 0.10, 0.30, 4.0), 0.30 * radius, closed) * mix(0.35, 1.0, b * b);
		high *= up * tall * (0.86 + 0.30 * a_calm * abs(fract(k * 7.0 + a_phase * 0.1) - 0.5) * 2.0);
		if ((h - high * tower.z) * 0.555 > best) continue;  // far below, whatever it looks like
		float late = min((abs(place.x) + abs(place.y + travel * long_lot)) / 9.0, 1.0) * 2.0;
		float jump = mix(mix(leaps.x, leaps.y, min(late, 1.0)), leaps.z, max(late - 1.0, 0.0)) * mix(0.7, 1.0, a), size = tower.x + tower.y * jump;
		high *= size;
		if (high < 0.02) continue;
		vec2 d = (c - id - 0.5 - (vec2(a, k) - 0.5) * 0.5) * vec2(lot * squeeze, long_lot) - (vec2(k, b) - 0.5) * 0.55 * h / max(size, 1.0);  // however tall, the tip stays above the same spot
		vec2 e = normalize(own.xz - 0.4987);
		d = abs(vec2(dot(d, e), d.y * e.x - d.x * e.y));
		float hex = max(d.x * 0.866 + d.y * 0.5, d.y);
		float wide = mix(0.13, 0.34, k) * lot * min(up, 1.0);
		float s = max(hex - wide * (1.0 - 0.18 * h / high), (hex * 1.5 + h - high) * 0.555);
		if (s < best) { best = s; info = vec4(k, clamp(h / high, 0.0, 1.0), high, jump * leap); }
	}
	return best;
}
float slits() { return mix(0.16, 0.62 - 0.36 * tight, heart.z); }
float shell(vec3 p, out float kind) {
	vec3 q = p - middle();
	float l = length(q), size = heart.y;
	kind = 0.0;
	if (l > size * 1.12 + 0.4) return l - size * 1.12;
	float f = 6.8 / size, open = slits() + 0.80 * heart.w;
	vec3 k = q * f + vec3(0.0, a_phase * 0.15, 0.0);
	float plates = (open - abs(dot(sin(k), cos(k.zxy)))) / (f * 1.8);
	float d = max(abs(l - size * 0.90) - size * 0.11 * (1.0 - 0.8 * heart.w), plates);
	float core = l - size * 0.46 * smoothstep(0.0, 0.3, heart.z) * (1.0 - smoothstep(0.10, 0.62, heart.w));
	kind = core < d ? 1.0 : 0.0;
	return min(core, d);
}
// 1 ground, 2 crystal, 3 shell of the heart, 4 its core. `near`: this ray passes the heart at all.
float scene(vec3 p, bool near, out vec4 info, out float what) {
	float d = radius - length(vec2(p.x, p.y + down - radius));
	what = 1.0;
	float k;
	float c = grow > 0.0 && tall > 0.01 ? crystals(p, info) : 1e3;
	if (c < d) { d = c; what = 2.0; }
	if (near) {
		float s = shell(p, k);
		if (s < d) { d = s; what = 3.0 + k; }
	}
	return d;
}
bool passes_heart(vec3 o, vec3 rd) {
	if (heart.x > 26.0 || heart.w > 0.98) return false;
	vec3 v = middle() - o;
	float b = max(dot(v, rd), 0.0), size = heart.y * 1.13;
	return dot(v, v) - b * b < size * size;
}
// In the hall nothing stands around the listener: the first metres are one single step, up to where
// the tallest crystal could begin or the heart.
float first_step(vec3 o, vec3 rd, bool near) {
	if (closed < 0.999) return 0.0;
	float free = radius - 0.42 * radius * tall * tower.z - 0.3;
	vec2 q = vec2(o.x, o.y + down - radius);
	float c = dot(q, q) - free * free;
	if (free <= 0.0 || c >= 0.0) return 0.0;
	float a = max(dot(rd.xy, rd.xy), 1e-6), b = dot(q, rd.xy), t = (sqrt(b * b - a * c) - b) / a;
	if (near) {
		vec3 v = middle() - o;
		t = min(t, max(length(v) - heart.y * 1.13, 0.0));
	}
	return t;
}
float march(vec3 o, vec3 rd, float t, float reach, int steps, out vec4 info, out float what) {
	bool near = passes_heart(o, rd);
	float pace = mix(0.86, near ? 0.90 : 0.97, step(0.999, closed));  // rolled up, the ground is no slope any more
	t = max(t, first_step(o, rd, near));
	for (int i = 0; i < steps; i++) {
		if (t > reach) break;
		vec3 p = o + rd * t;
		float d = scene(p, near, info, what);
		if (d < 0.0009 * t + 0.0004) return t;
		t += d * pace;
	}
	what = 0.0;
	return reach;
}
// Only of what was hit, and the bare wall needs no asking at all.
float skin_of(vec3 p, float what) {
	vec4 i;
	float w;
	return what > 2.5 ? shell(p, w) : crystals(p, i);
}
vec3 slope(vec3 p, float what, float e) {
	if (what < 1.5) return normalize(vec3(-p.x, radius - down - p.y, 0.0));
	vec2 k = vec2(e, -e);
	return normalize(k.xyy * skin_of(p + k.xyy, what) + k.yyx * skin_of(p + k.yyx, what) + k.yxy * skin_of(p + k.yxy, what) + k.xxx * skin_of(p + k.xxx, what));
}
// Light in the air: the spark, its tail, and the lit heart.
vec3 air(vec3 o, vec3 rd, float t) {
	vec3 c = vec3(0.0);
	if (trail[0].w + trail[11].w > 0.001) for (int i = 0; i < 12; i++) {
		vec3 v = trail[i].xyz - o;
		float b = clamp(dot(v, rd), 0.0, t);
		float d2 = dot(v - rd * b, v - rd * b);
		c += mix(warm, cool, float(i) / 12.0) * trail[i].w * 0.0011 / (d2 + 0.0032) * (1.0 - float(i) / 12.0);
	}
	vec3 v = spark.xyz - o;
	float b = dot(v, rd);
	if (b > 0.0 && b < t + 0.15) {
		float d2 = dot(v - rd * b, v - rd * b);
		c += (mix(warm, vec3(1.0), 0.6) * 0.0022 / (d2 + 0.0008) + warm * 0.050 / (d2 + 0.14)) * spark.w;
	}
	v = middle() - o;
	b = clamp(dot(v, rd), 0.0, t);
	float d2 = dot(v - rd * b, v - rd * b);
	c += mix(warm, vec3(1.0), 0.25) * heart.z * (1.0 + 0.9 * tight) * (1.0 - heart.w) * 0.55 * heart.y * heart.y / (d2 * 2.2 + 2.0 * heart.y * heart.y) * 0.6;
	return c;
}
vec3 surface(vec3 o, vec3 rd, float t, vec4 info, float what, vec3 n) {
	vec3 p = o + rd * t;
	float face = clamp(-dot(n, rd), 0.0, 1.0), rim = pow(1.0 - face, 3.0);
	vec3 l = spark.xyz - p;
	float near = 1.9 * spark.w / (1.0 + dot(l, l) * 0.13);
	l = normalize(l);
	vec3 h = middle() - p;
	float glow = heart.z * (1.0 - 0.9 * heart.w) * 60.0 / (24.0 + dot(h, h));
	h = normalize(h);
	float shine = pow(max(dot(reflect(rd, n), l), 0.0), 40.0) * near + pow(max(dot(reflect(rd, n), h), 0.0), 24.0) * glow * 0.6;
	if (what > 3.5) {
		// A small sun: it boils, and burns away in patches when the heart bursts.
		vec3 q = normalize(p - middle()) * 3.2 + vec3(0.0, a_phase * 0.12, 0.0);
		float boil = noise3(q) * 0.6 + noise3(q * 2.3 + 7.0) * 0.4;
		vec3 c = mix(warm * vec3(1.0, 0.45, 0.25), vec3(1.0, 0.93, 0.75), smoothstep(0.30, 0.68, boil)) * (0.55 + 0.45 * face) + warm * rim * 0.8;
		return c * (0.85 + 0.35 * a_calm) * (1.0 + heart.w);
	}
	if (what > 2.5) {
		// Dark stone, wet at the edges, with veins that already pulse before it is lit.
		vec3 q = (p - middle()) * 6.8 / heart.y + vec3(0.0, a_phase * 0.15, 0.0);
		float vein = smoothstep(0.30, 0.0, abs(abs(dot(sin(q), cos(q.zxy))) - slits()) - 0.05);
		vec3 c = vec3(0.060, 0.030, 0.060) * (0.4 + face) + mix(cool, warm, 0.4 + 0.6 * tight * heart.z) * (0.55 * rim + vein * (0.20 + 0.45 * a_calm + 0.9 * tight * heart.z)) + warm * near * (0.10 + 0.5 * max(dot(n, l), 0.0));
		float inside = smoothstep(heart.y * 1.0, heart.y * 0.78, length(p - middle()));
		return (c + warm * inside * heart.z * 0.9 + vec3(1.0) * shine * 0.6 + mix(cool, warm, 0.5) * rim * 0.25 * heart.z) * (1.0 - heart.w);
	}
	if (what > 1.5) {
		// Light enters the quartz and comes out at its edges and its tip.
		vec3 own = mix(cool, warm, smoothstep(0.35, 0.95, info.x));
		float soft = 0.5 + 0.5 * dot(n, l), other = 0.5 + 0.5 * dot(n, h);
		vec3 c = own * (0.10 + near * (0.10 + 0.55 * soft * soft) + glow * (0.05 + 0.40 * other * other) * mix(vec3(1.0), warm, 0.5).r);
		c += own * rim * (0.10 + 0.55 * near + 0.25 * glow);
		c += mix(own, vec3(1.0), 0.3) * info.y * info.y * (0.14 + 0.85 * spec_calm(0.05 + 0.8 * info.x)) * (1.0 + 0.8 * info.w) * mix(0.7, 1.0, closed);
		return (c + vec3(shine * 0.9)) * ground;
	}
	// Black water.
	vec3 c = mix(cool, warm, 0.3) * near * 0.10 * max(dot(n, l), 0.0) + mix(warm, vec3(1.0), 0.4) * shine * 0.45 * (1.0 - closed) + cool * 0.035;
	return c * ground;
}
// Rings run out from where the drop fell, small swells everywhere.
vec3 water(vec3 p) {
	vec2 w = p.xz + vec2(0.0, SPOT);
	float d = length(w), front = 1.5 * ripple;
	float ring = cos((d - front) * 7.0) * bump((d - front) * 0.55) * 0.30 / (1.0 + 0.6 * ripple) * step(0.0, ripple);
	vec2 s = vec2(noise2(p.xz * 1.6 + a_phase * 0.2), noise2(p.zx * 1.6 - a_phase * 0.17)) - 0.5;
	return normalize(vec3(-w.x / max(d, 0.05) * ring + s.x * 0.025, 1.0, -w.y / max(d, 0.05) * ring + s.y * 0.025));
}
void fragment() {
	if (gone(WHERE)) discard;
	vec3 rd = normalize(at - eye);
	vec4 info;
	float what, reach = mix(24.0, 30.0, closed);
	float t = march(eye, rd, 0.25, reach, int(64.0 * fineness()), info, what);
	vec3 c = air(eye, rd, t), haze = mix(cool, warm, 0.35 + 0.3 * closed) * (0.16 + 0.10 * a_calm) * ground * mix(exp(-abs(rd.y + 0.02) * 5.0), 0.8, closed);
	float fog = exp(-t * t * mix(0.0045, 0.0030, closed));
	if (what > 0.5) {
		vec3 p = eye + rd * t, n = what < 1.5 && closed < 0.5 ? water(p) : slope(p, what, 0.0015 * t + 0.001);
		vec3 s = surface(eye, rd, t, info, what, n);
		float mirror = what < 1.5 ? mix(0.22 + 0.70 * pow(1.0 - clamp(-dot(n, rd), 0.0, 1.0), 4.0), 0.0, closed) : 0.0;
		if (rays && what > 1.5 && what < 3.5) mirror = 0.10 + 0.6 * pow(1.0 - clamp(-dot(n, rd), 0.0, 1.0), 3.0);
		// What would hardly be seen is not asked for: far away, or looked at straight.
		mirror *= smoothstep(0.045, 0.085, mirror * fog);
		if (mirror > 0.01) {
			// The mirror image: with ray tracing everything, without only the lights.
			vec3 r = reflect(rd, n), o = p + n * 0.02;
			float far = reach, kind = 0.0;
			vec4 i2;
			bool full = rays || (what < 1.5 && grow > 0.0);
			if (full) far = march(o, r, 0.03, rays ? 12.0 : 9.0, int((rays ? 26.0 : 20.0) * fineness()), i2, kind);
			vec3 m = air(o, r, far);
			if (kind > 0.5) m += surface(o, r, far, i2, kind, slope(o + r * far, kind, 0.003 * far + 0.002)) * exp(-far * far * 0.006);
			s += m * mirror * (what < 1.5 ? ground : 0.9);
		}
		c += s * fog;
	}
	// Under the dark stretches lies a bed of embers.
	haze += vec3(0.34, 0.085, 0.02) * ember * stars * (0.45 + 0.75 * noise3(rd * 3.0 + vec3(0.0, a_phase * 0.12, 0.0))) * exp(-abs(rd.y + 0.10) * 4.0);
	c += haze * (1.0 - fog);
	if (stars > 0.0) {
		// Seeds of light in real space, drifting down.
		for (float j = 0.0; j < 9.0; j++) {
			vec3 q = eye + rd * (1.3 + j * j * 0.17 + j * 0.55);
			q.y += fall;
			vec3 id = floor(q / 1.3);
			float a = hash3(id + 7.0);
			if (a < 0.45) continue;
			vec3 s = (id + 0.2 + 0.6 * vec3(fract(a * 57.0), fract(a * 131.0), fract(a * 311.0))) * 1.3;
			s.y -= fall;
			vec3 v = s - eye;
			float b = dot(v, rd);
			if (b < 0.6) continue;
			float d2 = dot(v - rd * b, v - rd * b);
			vec3 seed = mix(mix(mix(cool, warm, fract(a * 23.0)), vec3(1.0), 0.35), vec3(1.0, 0.34, 0.07) * (1.0 + 0.5 * sin(a * 900.0 + a_phase * 1.5)), ember);
			c += seed * 0.00060 / (d2 + 0.00022 + b * b * 0.000006)
				* stars * smoothstep(0.6, 1.4, b) * (0.45 + 0.8 * spec_calm(fract(a * 71.0) * 0.8)) * smoothstep(0.45, 0.55, a);
		}
	}
	ALBEDO = display(c / (1.0 + c * 0.45) * share_of(WHERE, glowing(c)));
}

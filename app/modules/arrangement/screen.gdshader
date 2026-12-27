shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "tape.gdshaderinc"
varying vec3 q;
varying vec3 nn;

void vertex() { q = VERTEX; nn = NORMAL; }

// The transport: bar and beat, time, tempo, how far through the track.
void fragment() {
	if (gone(WHERE)) discard;
	vec3 c = mix(night * 2.0, vec3(0.05), 0.5);
	if (nn.z > 0.5) {
		vec2 p = q.xy;
		float px = max(fwidth(p.x), 0.0002);
		c *= 0.8;
		c += head * inside(abs(rounded(p, vec2(0.612, 0.077), 0.012)) - 0.0012, px) * 0.35;
		float high = 0.058, s = px / high, bar = floor(beat_now * 0.25) + 1.0, beat = mod(floor(beat_now), 4.0) + 1.0;
		float d = number((p - vec2(-0.375, 0.012)) / high, mod(bar, 1000.0), 3);
		d = min(d, number((p - vec2(-0.262, 0.012)) / high, beat, 1));
		d = min(d, number((p - vec2(0.020, 0.012)) / high, mod(times.x, 100.0), 2));
		d = min(d, number((p - vec2(0.140, 0.012)) / high, floor(times.y), 2));
		c += head * inside(d, max(s, 0.012)) * 0.95 * mix(0.5, 1.0, sure);
		float t = number((p - vec2(0.440, 0.012)) / high, floor(times.z + 0.5), 3);
		c += mix(head, vec3(1.0), 0.3) * inside(t, max(s, 0.012)) * 0.95 * mix(0.3, 1.0, sure);
		float points = min(length(p - vec2(-0.297, -0.012)), min(length(p - vec2(0.080, 0.026)), length(p - vec2(0.080, -0.002)))) - 0.0040;
		c += head * inside(points, px) * 0.9;
		// Play, and the red lamp that says that steps are being recorded.
		vec2 k = p - vec2(-0.545, 0.012);
		c += ca * inside(max(-k.x - 0.016, abs(k.y) - (0.020 - k.x) * 0.62), px) * (0.55 + 0.45 * a_calm);
		float rec = 0.35;
		for (int i = 0; i < 6; i++) rec = max(rec, steps[i].w * exp(-steps[i].z * 1.5));
		c += vec3(1.0, 0.08, 0.06) * inside(length(p - vec2(-0.488, 0.012)) - 0.014, px) * rec;
		float w = 0.58, along = (p.x + w) / (2.0 * w), row = abs(p.y + 0.056) - 0.0035;
		c += head * inside(row, px) * step(abs(p.x), w) * (times.w < 0.0 ? 0.10 : (along < times.w ? 0.75 : 0.10));
	}
	c = attuned(c, 0.05);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

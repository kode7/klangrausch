shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "studio.gdshaderinc"
varying vec3 at;
varying vec3 nn;
varying vec2 mark;

void vertex() { at = VERTEX; nn = NORMAL; mark = UV; }

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz;
	vec3 v = at - eye;
	float far = length(v);
	v /= max(far, 0.001);
	vec3 n = normalize(nn);
	if (dot(n, v) > 0.0) n = -n;
	float px = max(length(fwidth(at)) * 0.6, 0.0003), r = mark.y;
	vec3 paint = shell, glow = vec3(0.0);
	float shade = 1.0;
	if (mark.x < 5.0) {
		float ch = mark.x / EACH + float(CHANNELS) * 0.5;
		int i = clamp(int(floor(ch)), 0, CHANNELS - 1);
		float q = (fract(ch) - 0.5) * EACH * r, l = level[i], a = aim[i];
		bool there = ch > 0.0 && ch < float(CHANNELS);
		if (there && at.y > -0.004 && r < 1.302) {
			float seam = inside(0.5 * EACH * r - abs(q) - 0.0016, px);
			float slot = inside(max(abs(q) - 0.0042, abs(r - 1.05) - 0.165), px);
			paint = mix(paint, dark, max(seam * 0.85, slot));
			// Marks beside the slot.
			float t = (r - 0.90) / 0.30, tick = inside(abs(fract(t * 10.0 + 0.5) - 0.5) * 0.030 - 0.0010, px) * inside(abs(abs(q) - 0.045) - 0.010, px) * step(-0.02, t) * step(t, 1.02);
			paint = mix(paint, dark, tick * 0.75);
			// The meter: a row of lamps.
			vec2 m = vec2(q - 0.092, (r - 0.895) / 0.31);
			float cell = floor(m.y * 18.0), in_cell = inside(max(abs(m.x) - 0.011, (abs(fract(m.y * 18.0) - 0.5) - 0.34) * 0.0172), px) * step(0.0, m.y) * step(m.y, 1.0);
			paint = mix(paint, dark * 0.6, inside(max(abs(m.x) - 0.015, abs(r - 1.05) - 0.162), px));
			float on = step((cell + 0.5) / 18.0, l);
			glow += mix(lamp2, lamp, smoothstep(0.55, 0.80, cell / 18.0)) * in_cell * (0.05 + 1.35 * on);
			// Whoever is touched gets a frame of light.
			glow += lamp * a * inside(abs(rounded(vec2(q, r - 1.05), vec2(0.5 * EACH * r - 0.010, 0.195), 0.02)) - 0.0018, px + 0.0012) * 1.3;
			glow += lamp * a * 0.05;
			shade = 1.0 - 0.45 * bump((r - mix(0.90, 1.20, l)) / 0.035) * bump(q / 0.045);
		} else if (there && at.y > 0.0 && r > 1.302 && r < 1.44) {
			// The upright strip at the back: the wave of the music, all along.
			float s = (r - 1.312) / 0.108;
			float glass = inside(abs(s - 0.5) - 0.42, px * 9.0);
			paint = mix(paint, dark * 0.4, glass);
			float w = 0.5 + 0.40 * curve(0.1 + 0.55 * ch / float(CHANNELS)) * (1.0 - 0.7 * hush);
			glow += glass * lamp2 * (inside(abs(s - w) - 0.028, px * 9.0) * 1.2 + 0.10 * exp(-abs(s - w) * 9.0));
			glow += glass * lamp * 0.10 * step(fract(ch * 4.0), 0.04);
		}
	}
	vec3 p = at + vec3(0.0, 0.93, 0.0);
	vec3 c = paint * light_on(p, n, v, 0.55) * shade * (n.y < -0.1 ? 0.35 : 1.0);
	// A line of light under the edge, so that one sees the desk in the dark.
	c += lamp * bump((at.y + 0.078) / 0.007) * step(r, 0.9) * (0.35 + 0.5 * a_calm);
	c += glow * (1.0 - 0.6 * hush);
	c = attuned(c, 0.08);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "studio.gdshaderinc"
varying vec3 at;
varying vec3 nn;
varying vec3 own;
varying flat vec2 what;
varying flat float turned;

void vertex() {
	int i = int(UV.x + 0.5);
	what = UV;
	own = VERTEX;
	float a = (UV.x + 0.5 - float(CHANNELS) * 0.5) * EACH, l = level[i];
	vec3 p = VERTEX, n = NORMAL;
	float r;
	turned = 0.0;
	if (UV.y < 0.5) {
		r = mix(0.90, 1.20, l);
		p *= vec3(0.031, 0.026 + 0.006 * aim[i], 0.017);
		p.y -= 0.004 * (1.0 - smoothstep(0.0, 0.012, abs(p.z))) * step(0.02, p.y);
		n = normalize(n * vec3(0.6, 1.0, 1.2));
	} else {
		r = 1.345 + 0.034 * (UV.y - 2.0) * 0.0;
		float v = spec_calm(clamp((UV.x + (UV.y - 1.0) / 3.0) / float(CHANNELS), 0.0, 1.0)) * 1.3;
		turned = mix(-2.35, 2.35, clamp(v, 0.0, 1.0));
		float c = cos(turned), s = sin(turned);
		mat3 spin = mat3(vec3(c, 0.0, s), vec3(0.0, 1.0, 0.0), vec3(-s, 0.0, c));
		p = spin * p * vec3(0.0165, 0.024, 0.0165);
		n = spin * n;
		p.x += (UV.y - 2.0) * 0.092;
		r = 1.262;
	}
	vec3 way = vec3(sin(a), 0.0, -cos(a)), right = vec3(cos(a), 0.0, sin(a));
	VERTEX = way * r + right * p.x + vec3(0.0, p.y, 0.0) - way * p.z;
	nn = right * n.x + vec3(0.0, n.y, 0.0) - way * n.z;
	at = VERTEX;
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 eye = (inverse(MODEL_MATRIX) * vec4((INV_VIEW_MATRIX * vec4(EYE_OFFSET, 1.0)).xyz, 1.0)).xyz;
	vec3 v = normalize(at - eye), n = normalize(nn);
	if (dot(n, v) > 0.0) n = -n;
	int i = int(what.x + 0.5);
	vec3 paint = what.y < 0.5 ? mix(dark, shell, 0.06) : dark * 1.4, glow = vec3(0.0);
	float px = max(length(fwidth(own)) * 0.7, 0.001);
	if (what.y < 0.5) {
		float line = inside(abs(own.z) - 0.10, px);
		paint = mix(paint, vec3(0.9), line);
		glow = lamp * line * (0.25 + 1.3 * aim[i]);
	} else {
		float line = inside(max(abs(own.x) - 0.10, 0.15 + own.z), px) * step(0.5, own.y);
		paint = mix(paint, vec3(0.9), line);
		glow = lamp2 * line * 0.6;
	}
	vec3 c = paint * light_on(at + vec3(0.0, 0.93, 0.0), n, v, 0.4) + glow * (1.0 - 0.6 * hush);
	c = attuned(c, 0.08);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

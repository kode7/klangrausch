shader_type canvas_item;
// What panel.gdshader draws around the menu in the headset, for the window: glass that blurs the
// visual behind it, framed by neon tubes. The content lies on top as ordinary controls.
render_mode unshaded, blend_premul_alpha;
#define GLASS  // PaneFlat.glass() takes this out for weak computers, the picture need not be copied then

#ifdef GLASS
uniform sampler2D stage : hint_screen_texture, repeat_disable, filter_linear_mipmap;
#endif
uniform vec2 px = vec2(1360.0, 316.0);  // with the margin all around
uniform float margin = 90.0;
uniform float fade = 1.0;
uniform bool bar = false;  // over the whole width: only the upper edge glows
uniform vec3 lit : source_color = vec3(1.0, 0.18, 0.58);
uniform vec3 lit2 : source_color = vec3(0.13, 0.9, 1.0);
global uniform float a_calm;

float pane(vec2 p) {
	vec2 b = px * 0.5 - margin;
	vec2 q = p - px * 0.5;
	float s = q.x * q.y > 0.0 ? 30.0 : 8.0;  // two opposite corners are cut off
	vec2 a = abs(q) - b;
	return max(max(a.x, a.y), (a.x + a.y + s) * 0.7071);
}

void fragment() {
	vec2 p = UV * px;
	float d = bar ? margin - p.y : pane(p);
	float aa = max(fwidth(d), 0.5);
	float body = smoothstep(aa, -aa, d);
	float run = p.x / px.x;
	vec3 col = mix(lit, lit2, smoothstep(0.2, 0.85, run + 0.07 * sin(TIME * 0.21)));
	float t = abs(d + (bar ? 1.5 : 7.0));
	float power = 0.85 + 0.3 * a_calm;
	vec3 tube = col * (0.35 * exp(-t / 5.0) + 0.10 * exp(-t / 26.0)) * power;
	tube += mix(col, vec3(1.0), 0.65) * smoothstep(2.6, 1.2, t) * power;
	// Light runs out before the rectangle does.
	vec2 rim = max(abs(p - px * 0.5) - px * 0.5 + margin, 0.0);
	tube *= smoothstep(88.0, 30.0, bar ? rim.y : max(rim.x, rim.y));
	vec3 back = vec3(0.030, 0.016, 0.070);
#ifdef GLASS
	back += textureLod(stage, SCREEN_UV, 5.0).rgb * 0.18;
#endif
	COLOR = vec4(back * body + tube, max(body, clamp(max(tube.r, max(tube.g, tube.b)) * 0.5, 0.0, 1.0))) * fade * COLOR.a;  // COLOR comes with the modulate of all parents
}

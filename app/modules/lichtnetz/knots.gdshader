shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never, blend_add;
#include "res://shaders/common.gdshaderinc"
#include "web.gdshaderinc"
varying vec2 spot;
varying vec3 home;
varying flat vec4 knot;
varying flat float kind;
varying float px;
varying flat float run;

void vertex() {
	int i = int(VERTEX.z + 0.5);
	knot = nodes[i];
	home = homes[i].xyz;
	kind = homes[i].w;
	spot = vec2(VERTEX.x * 2.0 - 1.0, VERTEX.y);
	vec3 p = knot.xyz + pushed(home, step(kind, 0.5));
	vec4 m = MODELVIEW_MATRIX * vec4(p, 1.0);
	float size = (kind > 1.5 ? 0.075 : (kind > 0.5 ? 0.062 : 0.040)) * (1.0 + 0.5 * passing(home) + 1.1 * knot.w);
	run = min(running(spread[i], 0.35), 1.5);
	size = max(min(size * (1.0 + 0.5 * run), -m.z * 0.16), -m.z * (0.010 + 0.016 * knot.w));
	m.xy += spot * size;
	px = 1.0 / max(size, 0.001);
	VERTEX = m.xyz;
	POSITION = PROJECTION_MATRIX * m;
}

void fragment() {
	if (gone(WHERE) || length(home) > woven) discard;
	float d = length(spot), far = length(VERTEX);
	if (d > 1.0) discard;
	float core = exp(-d * d * 26.0), halo = (1.0 - d) * (1.0 - d) * 0.30;
	// A knot that is meant or held gets a ring around it.
	float ring = bump((d - 0.62 - 0.10 * sin(clock * 5.0) * knot.w) / 0.07) * knot.w;
	vec3 own = mix(low, high, hash1(home.x * 7.0 + home.z));
	vec3 c = own * (core * 1.6 + halo) * (0.35 + 0.9 * a_calm + 1.3 * passing(home)) * (1.0 - 0.6 * hush);
	c += vec3(0.8) * core * (0.25 + 0.5 * a_calm) * (1.0 - 0.7 * hush);
	c += spark * (ring * 1.5 + knot.w * (core + halo) * 1.6);
	c += mix(spark, vec3(1.0), 0.4) * (core * 2.0 + halo) * run;
	c *= exp(-far * 0.055) * smoothstep(mix(0.22, 0.08, knot.w), mix(0.60, 0.25, knot.w), far);
	c = attuned(c, 0.05);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
#include "res://shaders/common.gdshaderinc"
#include "tape.gdshaderinc"
uniform float lane = 0.0;  // -1: the title of the track
uniform float side = 1.0;
varying vec3 nn;
varying vec3 at;

void vertex() {
	nn = NORMAL;
	if (lane >= 0.0) {
		vec3 inward;
		vec3 p = tunnel(lane * side / 16.0, HEAD - 0.02, inward);
		// Readable from inside: on the walls it lies along the wall, overhead it is turned round.
		vec3 up = inward, right = vec3(inward.y, -inward.x, 0.0);
		if (lane > 4.5) { up = -inward; right = -right; p += inward * 0.30; }
		VERTEX = p + right * VERTEX.x + up * (VERTEX.y + (lane < 3.5 ? 0.33 : 0.20)) + vec3(0.0, 0.0, VERTEX.z);
		nn = right * NORMAL.x + up * NORMAL.y + vec3(0.0, 0.0, NORMAL.z);
	}
	at = VERTEX;
}

void fragment() {
	if (gone(WHERE)) discard;
	vec3 own = lane < 0.0 ? mix(head, vec3(1.0), 0.4) : mix(colour_of(lane), vec3(1.0), 0.45);
	int l = int(max(lane, 0.0) + 0.5);
	float face = smoothstep(0.5, 0.9, abs(nn.z));
	vec3 c = own * mix(0.28, 0.85, face);
	if (lane >= 0.0) c *= (0.55 + 0.75 * loud_of(l, 0.0, 1.0) + (lane < 0.5 ? 0.3 : 0.0) + 0.6 * solo[l]) * (1.0 - 0.75 * stepped_back(l));
	c = attuned(c, 0.05);
	ALBEDO = display(c * share_of(WHERE, glowing(c)));
}

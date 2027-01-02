shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Light on a part that was just selected and can't be lit in its own paint, see flash.gd. It
// adds what the paint gains, as well as that can be known from outside.
#include "res://client/models/light.gdshaderinc"
uniform float glow = 0.0;
// Above this there is no wall yet, in metres.
uniform float top = 1000.0;
varying float tall;
varying float up;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tall = at.y;
	up = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
	// In front of the walls, or it loses half of every tie with them.
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at + INV_VIEW_MATRIX[2].xyz * 0.05, 1.0));
}

void fragment() {
	if (tall > top) {
		discard;
	}
	// A roof has more sun than a wall.
	ALBEDO = (brightened(COLOR.rgb, glow) - COLOR.rgb) * mix(0.55, 0.95, clamp(up, 0.0, 1.0));
}

shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, skip_vertex_transform;
// Light on a building that was just selected, see flash.gd. It adds the building's own paint
// once more, and a little white, so that walls, roofs and stripes stay what they are.
// Concrete is nearly white already and gets less of it.
uniform float glow = 0.0;
// Above this there is no building yet, in metres.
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
	float pale = dot(COLOR.rgb, vec3(0.30, 0.59, 0.11));
	ALBEDO = mix(COLOR.rgb, vec3(1.0), 0.15) * (1.0 - 0.72 * pale) * mix(0.45, 0.70, clamp(up, 0.0, 1.0)) * glow;
}

shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
stencil_mode write, compare_always, 7;
// The body of a building that somebody is in. It marks where the building is, so
// that grip_edge.gdshader can draw around it, and adds the thinnest wash of colour.
// An investigator also passes a band of light over it.
uniform vec3 tint : source_color;
uniform float wash = 0.0;
uniform float scan = 0.0;
uniform float top = 1.0;
uniform float clock;
varying float tall;
varying float steep;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tall = at.y;
	steep = 1.0 - abs(normalize(mat3(MODEL_MATRIX) * NORMAL).y);
	// In front of the walls, or it loses half of every tie with them. It also has to
	// reach further out than the edge does, or the edge fills in whatever stands close
	// to a wall or comes up through the floor.
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at + INV_VIEW_MATRIX[2].xyz * 0.08, 1.0));
}

void fragment() {
	float at = fract(clock * 0.28) * 1.5 - 0.2;
	float behind = at - tall / top;
	// Walls catch the light. A flat yard would flash all at once.
	float band = scan * steep * (exp(-pow(behind * 26.0, 2.0)) + 0.28 * step(0.0, behind) * exp(-behind * 7.0));
	ALBEDO = tint * (wash + band * 0.65);
	ALPHA = clamp(wash * 0.5 + band * 0.25, 0.0, 1.0);
}

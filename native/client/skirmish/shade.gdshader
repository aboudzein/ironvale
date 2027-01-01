shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
// The soft shadow straight below an aircraft, in the shape of its kind. The patch
// lies on the ground and its nose points along +X. INSTANCE_CUSTOM.w is how high
// the aircraft is, in metres: the higher, the larger, softer and fainter.
uniform float outline;
varying vec2 spot;
varying flat float high;
// The lowest aircraft cruises above this, and every roof ends below it.
const float ROOFS = 1.62;

void vertex() {
	high = INSTANCE_CUSTOM.w;
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// The patch is twice as wide as the shape, which leaves room for a soft edge.
	spot = (UV * 2.0 - 1.0) * 2.0 / (1.0 + 0.16 * high);
	// Drawn in front of roofs and walls, or it would vanish over a base. Never in
	// front of anything that flies.
	vec3 eye = INV_VIEW_MATRIX[2].xyz;
	at += eye * (min(ROOFS, high * 0.8) / max(eye.y, 0.2));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

float wing(vec2 p, vec2 nose, vec2 tip, float tail) {
	// A triangle from the nose to both tips, closed by a straight edge at the tail.
	vec2 way = tip - nose;
	float side = dot(p - nose, normalize(vec2(way.y, -way.x)));
	return max(side, tail - p.x);
}

void fragment() {
	vec2 p = vec2(spot.x, abs(spot.y));
	float d;
	if (outline < 0.5) {
		d = min(wing(p, vec2(0.34, 0.0), vec2(-0.34, 0.62), -0.36), max(p.y - 0.10, abs(p.x) - 0.70));
	} else if (outline < 1.5) {
		d = min(max(p.y - 0.13, abs(p.x) - 0.66), min(length(p - vec2(0.06, 0.52)) - 0.27, max(abs(p.x - 0.06) - 0.08, p.y - 0.5)));
	} else {
		d = min(length(vec2(abs(spot.x), p.y) - vec2(0.42)) - 0.22, length(spot) - 0.24);
	}
	float soft = 0.05 + 0.055 * high;
	ALBEDO = vec3(0.012, 0.018, 0.030);
	ALPHA = (1.0 - smoothstep(-soft, soft, d)) * (0.68 - 0.055 * high);
}

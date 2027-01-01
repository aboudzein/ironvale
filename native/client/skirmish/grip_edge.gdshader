shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
stencil_mode read, compare_not_equal, 7;
// A line around the whole building and nothing inside it. Its width is in pixels.
//
// For the owner it blinks. How often follows from how far the break-in is, so a
// paused or loaded game shows the same moment. For the hacker it climbs the
// building as the break-in completes and then stands still.
uniform vec3 tint : source_color;
uniform float wide = 2.2;
uniform float work = 1.0;
uniform float top = 1.0;
uniform float clock;
// 0 climbs, 1 stands, 2 blinks faster and faster, 3 beats slowly.
uniform int way = 0;
varying float tall;
varying float strength;

void vertex() {
	vec4 at = MODEL_MATRIX * vec4(VERTEX, 1.0);
	tall = at.y;
	// Toward the eye a little, or the ground hides the lower edge.
	vec3 eye = INV_VIEW_MATRIX[2].xyz;
	vec4 seen = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at.xyz + eye * 0.05, 1.0));
	vec2 out_ = (VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * NORMAL, 0.0)).xy;
	// This renderer may draw upside down.
	out_.y *= sign(PROJECTION_MATRIX[1][1]);
	float long_ = length(out_);
	seen.xy += out_ / max(long_, 0.0001) * smoothstep(0.0, 0.15, long_) * wide * 2.0 / VIEWPORT_SIZE * seen.w;
	POSITION = seen;
	strength = 1.0;
	if (way == 2) {
		float turn = 11.0 * (work + 1.9 * work * work);
		strength = mix(0.16, 1.0, smoothstep(0.30, 0.42, abs(fract(turn) - 0.5) * 2.0));
	} else if (way == 3) {
		strength = 0.78 + 0.22 * sin(clock * 3.2);
	}
}

void fragment() {
	float solid = strength;
	if (way == 0) {
		float front = work * top * 1.05;
		solid = smoothstep(0.02, -0.02, tall - front) * 0.9;
		solid = max(solid, 0.20);
	}
	ALBEDO = tint;
	ALPHA = solid;
}

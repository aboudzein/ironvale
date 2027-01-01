shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// Burnt, broken ground where something exploded. It glows for a moment, stays
// dark for a while and fades.
//   column 0  birth, life, radius      column 1  seed, how hot it starts
//   column 3  where
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float clock;
varying flat vec4 mark;

void vertex() {
	vec3 timing = MODEL_MATRIX[0].xyz;
	mark = vec4(clock - timing.x, timing.y, MODEL_MATRIX[1].xy);
	if (mark.x < 0.0 || mark.x >= mark.y) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz + VERTEX * timing.z, 1.0);
	}
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float turn = atan(p.y, p.x);
	float rough = texture(grain, UV * 0.55 + mark.z).r;
	float fine = texture(grain, UV * 2.1 + mark.z * 1.7).g;
	float rays = sin(turn * 9.0 + mark.z * 40.0) * 0.06 + sin(turn * 5.0 - mark.z * 23.0) * 0.08;
	float r = length(p) + (rough - 0.5) * 0.55 + rays;
	float burn = 1.0 - smoothstep(0.18, 0.78, r);
	float pit = 1.0 - smoothstep(0.05, 0.34, r);
	float fade = 1.0 - smoothstep(0.55, 1.0, mark.x / mark.y);
	ALBEDO = mix(vec3(0.085, 0.068, 0.052), vec3(0.030, 0.026, 0.024), pit) + fine * 0.03;
	float hot = mark.w * exp(-mark.x * 2.6) * pit * smoothstep(0.35, 0.7, fine + rough * 0.5);
	ALBEDO += vec3(1.0, 0.32, 0.06) * hot;
	ALPHA = clamp(burn * (0.45 + 0.35 * fine + pit * 0.25), 0.0, 0.88) * fade;
}

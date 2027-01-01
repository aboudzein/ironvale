shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled;
// The edge of what a Veil Tower hides: a low curtain of dark haze with a faint
// gleam along its foot. Its owner sees where it ends and is not disturbed by it.
// UV.x runs around the circle and UV.y up.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float clock;
uniform float show = 1.0;
uniform float around = 30.0;

void fragment() {
	float s = UV.x * around;
	float y = UV.y;
	float slow = texture(grain, vec2(floor(around) * UV.x * 0.10 + clock * 0.013, y * 0.16 - clock * 0.021)).r;
	float fine = texture(grain, vec2(floor(around) * UV.x * 0.34 - clock * 0.030, y * 0.45 - clock * 0.055)).r;
	float tongue = smoothstep(0.0, 0.55, slow * 0.9 + fine * 0.7 - y * 0.95);
	float foot = smoothstep(0.16, 0.0, y);
	float solid = (tongue * 0.72 * (1.0 - y) + foot * 0.42) * show;
	// The gleam travels, so the eye can follow the circle.
	float gleam = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(s * 0.9 - clock * 0.8), 3.0);
	vec3 light = vec3(0.42, 0.30, 0.74) * (foot * 0.75 * gleam + tongue * (1.0 - y) * 0.16);
	light += vec3(0.62, 0.55, 0.95) * smoothstep(0.07, 0.0, y) * gleam * 0.80;
	ALBEDO = light * show + vec3(0.020, 0.016, 0.040) * solid;
	ALPHA = clamp(solid, 0.0, 1.0);
}

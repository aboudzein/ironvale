shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_back, skip_vertex_transform, shadows_disabled;
// A Shield Array catching a hit: a shell of light around the building that
// brightens where the round struck and lets a ring run away from it.
//   column 0  birth, life, radius      column 1  the way the round came from
//   column 3  middle of the building
uniform float clock;
varying vec3 shell;
varying vec3 glance;
varying flat vec3 struck;
varying flat float u;

void vertex() {
	vec3 timing = MODEL_MATRIX[0].xyz;
	float age = clock - timing.x;
	u = age / max(timing.y, 0.0001);
	struck = MODEL_MATRIX[1].xyz;
	shell = VERTEX;
	glance = INV_VIEW_MATRIX[2].xyz;
	if (timing.y <= 0.0 || u < 0.0 || u >= 1.0) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		float size = timing.z * (0.94 + 0.06 * smoothstep(0.0, 0.25, u));
		vec3 at = MODEL_MATRIX[3].xyz + VERTEX * vec3(size, size * 0.92, size);
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
	}
}

float cells(vec2 p) {
	p.x *= 1.1547;
	p.y += mod(floor(p.x), 2.0) * 0.5;
	p = abs(fract(p) - 0.5);
	return abs(max(p.x * 1.5 + p.y, p.y * 2.0) - 1.0);
}

void fragment() {
	vec3 n = normalize(shell);
	float rim = pow(1.0 - clamp(dot(n, glance), 0.0, 1.0), 2.4);
	float away = acos(clamp(dot(n, struck), -1.0, 1.0));
	float fade = (1.0 - u) * (1.0 - u);
	float ring = exp(-pow((away - u * 2.9) * 7.0, 2.0));
	float spot = exp(-away * away * 7.0) * (1.0 - smoothstep(0.0, 0.5, u));
	vec2 wrap = vec2(atan(n.z, n.x) * 3.2, n.y * 5.0);
	float mesh = 1.0 - smoothstep(0.02, 0.14, cells(wrap));
	float glow = rim * 0.55 + ring * 0.75 + spot * 1.1 + mesh * (ring + spot + 0.12) * 0.55;
	vec3 color = mix(vec3(0.16, 0.62, 1.0), vec3(0.80, 0.98, 1.0), clamp(spot + ring * 0.5, 0.0, 1.0));
	ALBEDO = color * glow * fade;
	ALPHA = clamp(glow * 0.28 * fade, 0.0, 1.0);
}

shader_type spatial;
render_mode unshaded, blend_mix, depth_prepass_alpha, cull_back, shadows_disabled;
// A building that is not there yet: a tinted drawing of it, with enough light
// and shade to tell which one it is.
uniform vec3 tint : source_color = vec3(0.3, 1.0, 0.7);
uniform vec3 dusk : source_color = vec3(0.05, 0.25, 0.25);
varying vec3 facing;
varying vec3 stain;

void vertex() {
	facing = mat3(MODEL_MATRIX) * NORMAL;
	stain = COLOR.rgb;
}

void fragment() {
	vec3 n = normalize(facing);
	// Roofs, fronts and far sides need clearly different tones on one flat colour.
	float sun = clamp(0.30 + 0.62 * max(n.y, 0.0) + 0.24 * n.z - 0.20 * n.x, 0.0, 1.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float body = dot(stain, vec3(0.3, 0.6, 0.1));
	vec3 color = mix(dusk, tint, clamp(sun * sun * (0.55 + 1.1 * body), 0.0, 1.0)) + tint * rim * 0.18;
	ALBEDO = color;
	ALPHA = 0.72 + 0.2 * rim;
}

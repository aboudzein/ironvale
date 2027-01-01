shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// A soft patch under each soldier of a squad. It spreads when one falls.
varying float shown;

void vertex() {
	float fell = INSTANCE_CUSTOM.z;
	shown = INSTANCE_CUSTOM.w;
	if (abs(INSTANCE_CUSTOM.y - 5.0) < 0.5) {
		// The trolley stands behind whoever pulls it.
		VERTEX = VERTEX * vec3(1.5, 1.0, 1.1) + vec3(-0.165, 0.0, 0.0);
	} else if (fell >= 0.0) {
		VERTEX.xz *= 1.0 + 0.5 * smoothstep(0.1, 0.6, fell);
	}
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(0.028, 0.034, 0.040);
	ALPHA = (1.0 - smoothstep(0.15, 1.0, r)) * 0.55 * shown;
}

shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Light and glass that only add to what is behind them. COLOR.a picks the kind:
// 1 is plain light, 0.5 is a window pane and 0.25 a body seen by its outline.

// Clock in seconds, and strength from 0 to 1.
instance uniform vec2 pulse = vec2(0.0, 1.0);

varying float height;

void vertex() {
	height = VERTEX.y;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	vec3 c = COLOR.rgb;
	if (COLOR.a > 0.8) {
		c *= 1.25;
	} else if (COLOR.a > 0.4) {
		// Sky lies across the panes in slanted bands.
		float slant = fract(UV.x * 0.9 + UV.y * 0.55);
		float band = smoothstep(0.20, 0.24, slant) * (1.0 - smoothstep(0.42, 0.46, slant))
			+ 0.6 * smoothstep(0.50, 0.53, slant) * (1.0 - smoothstep(0.57, 0.60, slant));
		c *= 0.055 + 0.085 * band + 0.16 * pow(1.0 - facing, 3.0);
	} else {
		float line = 0.72 + 0.28 * sin(height * 210.0 - pulse.x * 9.0);
		float sweep = exp(-pow((height - 0.03 - fract(pulse.x * 0.4) * 0.34) * 34.0, 2.0));
		c *= (0.55 + 1.25 * pow(1.0 - facing, 1.4)) * line + sweep * 1.2;
	}
	ALBEDO = c * pulse.y;
}

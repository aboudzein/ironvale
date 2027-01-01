shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// The lights a hacker leaves behind, one small shape each.
//   0  a lamp: a hard core with a halo, turned to the eye, that flashes
//   1  a ring on the ground with turning dashes
//   2  coins that rise from the roof and go out
uniform int shape = 0;
uniform vec3 tint : source_color;
uniform float clock;
uniform float pace = 1.0;
uniform float shift = 0.0;
varying vec2 spot;

void vertex() {
	spot = UV * 2.0 - 1.0;
	if (shape == 1) {
		POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * (MODEL_MATRIX * vec4(VERTEX, 1.0)));
	} else {
		vec3 at = MODEL_MATRIX[3].xyz + INV_VIEW_MATRIX[2].xyz * 0.25;
		vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
		vec3 off = INV_VIEW_MATRIX[0].xyz * spot.x * size.x - INV_VIEW_MATRIX[1].xyz * spot.y * size.y;
		POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at + off, 1.0));
	}
}

void fragment() {
	vec3 light = vec3(0.0);
	float solid = 0.0;
	if (shape == 0) {
		float r = length(spot);
		float beat = 0.35 + 0.65 * smoothstep(0.25, 0.55, sin((clock * pace + shift) * TAU) * 0.5 + 0.5);
		float core = smoothstep(0.24, 0.16, r);
		float halo = pow(max(0.0, 1.0 - r), 2.2);
		light = (tint * halo * 0.9 + mix(tint, vec3(1.0), 0.35) * core) * beat;
		solid = max(core * 0.95, halo * 0.25 * beat);
	} else if (shape == 1) {
		float r = length(spot);
		float wide = fwidth(r);
		float turn = atan(spot.y, spot.x) / TAU + clock * 0.06 * pace;
		float dash = smoothstep(0.02, 0.06, abs(fract(turn * 8.0) - 0.5) - 0.07);
		float line = smoothstep(wide * 1.6, 0.0, abs(r - 0.955) - 0.014) * dash;
		float inner = smoothstep(wide * 1.5, 0.0, abs(r - 0.87) - 0.002);
		float wash = smoothstep(0.55, 0.96, r) * step(r, 0.96) * 0.14;
		solid = max(line * 0.9, max(inner * 0.5, wash));
		light = tint * max(line, max(inner * 0.5, wash));
	} else {
		// Three lanes of coins, each at its own time.
		float lane = floor((spot.x * 0.5 + 0.5) * 3.0);
		float x = fract((spot.x * 0.5 + 0.5) * 3.0) - 0.5;
		float up = 0.5 - spot.y * 0.5;
		float t = up * 2.0 - clock * 0.62 * pace + lane * 0.37;
		float y = fract(t) - 0.5;
		float fade = smoothstep(0.0, 0.12, up) * (1.0 - smoothstep(0.55, 1.0, up));
		float flip = abs(cos(floor(t) * 2.0 + clock * 4.0));
		float r = length(vec2(x / max(flip, 0.25), y * 1.45));
		float coin = smoothstep(0.30, 0.22, r);
		float rim = smoothstep(0.42, 0.30, r);
		light = tint * (coin * (0.75 + 0.35 * step(r, 0.12))) * fade;
		solid = rim * 0.85 * fade;
	}
	ALBEDO = light;
	ALPHA = clamp(solid, 0.0, 1.0);
}

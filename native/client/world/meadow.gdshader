shader_type canvas_item;
render_mode unshaded;

// Lock fine grass detail to terrain coordinates, then fade it out before it
// aliases when the camera pulls back to the strategic view.
float grain(vec2 p) {
	vec3 g = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	g += dot(g, g.yzx + 33.33);
	return fract((g.x + g.y) * g.z);
}

void fragment() {
	vec2 at = UV * vec2(3840.0, 2560.0);
	float detail = 1.0 - smoothstep(0.88, 2.9, fwidth(at).x);
	float moss = smoothstep(0.025, 0.18, COLOR.g - COLOR.b);
	float blade = grain(floor(at * vec2(1.0, 0.79))) - 0.5;
	float fleck = max(0.0, grain(floor(at * 0.39)) - 0.94);
	COLOR.rgb += (vec3(blade * 0.078) + vec3(1.1, 0.96, 0.42) * fleck)
	               * detail * (0.23 + 0.77 * moss);
}

shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;

uniform bool paved = false;
uniform bool vehicle = false;

float gravel(vec2 p) {
	vec3 hash = fract(vec3(p.xyx) * vec3(0.1031, 0.11369, 0.13787));
	hash += dot(hash, hash.yzx + 19.19);
	return fract((hash.x + hash.y) * hash.z);
}

void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;
	float r = paved ? mix(max(p.x, p.y), length(p), 0.2) : length(p);
	if (vehicle) {
		ALBEDO = vec3(0.028, 0.034, 0.048);
		ALPHA = (1.0 - smoothstep(0.28, 0.95, r)) * 0.60;
	} else {
		float noise = gravel(floor(UV * 103.0));
		float dust = gravel(floor(UV * 39.0)) * 0.16 + noise * 0.21;
		float soil = 1.0 - smoothstep(0.64, 1.03, r + dust - 0.1);
		float occlusion = 1.0 - smoothstep(0.43, 0.71, r);
		ALBEDO = mix(vec3(0.34, 0.255, 0.14) + dust * 0.6, vec3(0.05, 0.05, 0.04), occlusion);
		ALPHA = max(occlusion * 0.75, soil * (0.34 + 0.26 * noise));
	}
}

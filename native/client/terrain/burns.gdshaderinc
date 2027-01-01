// Where a missile or a reactor has burnt the land. burns.gd keeps one small picture of the
// whole map, so ten scars cost the same single look as none:
//   r  how badly, 0 to 1     g  how much of it is glazed, which only a reactor does
//   b, a  the way the blast went, as 0 to 1
// Whatever lies on the ground can include this and call scorched() on its colour.
// burns.gd's dress(material) sets both uniforms.
uniform sampler2D burns : filter_linear, repeat_disable, hint_default_black;
uniform vec2 burn_span = vec2(100.0);

vec4 burnt(vec2 at) {
	return textureLod(burns, at / burn_span, 0.0);
}

// `at` is the place in metres, `rough` any noise around 0 and `fine` any from 0 to 1.
// `glaze` comes back as how much of the surface has melted.
vec3 scorched(vec3 shade, vec2 at, float rough, float fine, sampler2D noise, out float glaze) {
	glaze = 0.0;
	vec4 burn = burnt(at);
	if (burn.r < 0.004) {
		return shade;
	}
	// Soot was blown outward, so the edge of a scar has rays.
	vec2 way = normalize(burn.ba * 2.0 - 1.0 + 0.0001);
	float ray = textureLod(noise, way * 0.47 + burn.g, 1.5).g - 0.5;
	float scar = burn.r + (rough * 0.46 + ray * 0.46) * smoothstep(0.0, 0.12, burn.r) * (1.0 - 0.6 * burn.r);
	float singed = smoothstep(0.05, 0.26, scar);
	float coal = smoothstep(0.22, 0.90, scar);
	float grey = dot(shade, vec3(0.30, 0.59, 0.11));
	shade = mix(shade, vec3(0.27, 0.205, 0.130) * (0.35 + 1.9 * grey), singed * 0.68);
	vec3 ash = mix(vec3(0.040, 0.035, 0.032), vec3(0.165, 0.155, 0.146), smoothstep(0.42, 0.85, fine + rough * 0.45));
	shade = mix(shade, ash, coal * 0.90);
	// The heart of a reactor's scar has run together like dark glass.
	glaze = burn.g * smoothstep(0.62, 0.86, scar + (fine - 0.5) * 0.2);
	return mix(shade, vec3(0.020, 0.040, 0.046) + 0.035 * fine, glaze * 0.85);
}

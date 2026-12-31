shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;

// UV.x >= 0 is a needle spray from the atlas, around -1 is bark and around
// -2 is a blade of grass. One draw call covers a whole tree.
uniform sampler2D sprays : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D macro : filter_linear_mipmap, repeat_enable;
varying vec3 crown;
varying vec3 local;
varying float kind;

void vertex() {
	kind = UV.x < -1.5 ? 2.0 : (UV.x < -0.5 ? 1.0 : 0.0);
	vec3 root = MODEL_MATRIX[3].xyz;
	local = VERTEX;
	crown = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	// Alpha carries how freely each vertex moves in the wind.
	float gust = sin(TIME * 1.15 + root.x * 0.9 + root.z * 0.6) + 0.45 * sin(TIME * 2.9 + root.z * 2.3 + VERTEX.x * 9.0);
	VERTEX.xz += vec2(0.8, 0.5) * gust * 0.011 * (1.0 - COLOR.a);
}

void fragment() {
	vec3 shade = COLOR.rgb;
	if (kind < 0.5) {
		vec4 spray = texture(sprays, UV);
		vec2 grad = fwidth(UV * 1024.0);
		float mip = max(0.0, 0.5 * log2(max(dot(grad, grad), 1.0)));
		// Preserve crown density when a spray shrinks to a few pixels.
		if (spray.a * (1.0 + mip * 0.07) < 0.44) {
			discard;
		}
		shade *= spray.rgb;
	} else if (kind < 1.5) {
		float a = atan(local.z, local.x);
		float bark = texture(macro, vec2(a * 0.75, local.y * 0.55 + local.x * 0.4)).b;
		shade *= mix(vec3(0.045, 0.034, 0.026), vec3(0.23, 0.175, 0.13), smoothstep(0.25, 0.75, bark));
	}
	ALBEDO = shade;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(crown), 0.0)).xyz);
	ROUGHNESS = 0.82;
	SPECULAR = 0.14;
}

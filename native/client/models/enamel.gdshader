shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 body_pos;

void vertex() {
	body_pos = VERTEX;
}

// The project uses sRGB for Compatibility. The other rendering methods
// require linear color. Alpha is the mask for light lenses, never opacity.
void fragment() {
	vec3 tint = COLOR.rgb;
	float grain = fract(dot(fract(floor(body_pos * 92.0) * vec3(0.103, 0.272, 0.357)), vec3(6.7, 3.1, 9.2)));
	float shade = mix(0.75, 1.0, smoothstep(-0.08, 0.24, body_pos.y));
	float wear = mix(1.0, 0.94 + grain * 0.12, 1.0 - smoothstep(0.006, 0.024, length(fwidth(body_pos))));
	vec3 paint = tint * (shade * wear * 0.69);
	if (!OUTPUT_IS_SRGB) {
		paint = pow((paint + 0.055) / 1.055, vec3(2.4));
	}
	ALBEDO = paint;
	METALLIC = 0.2;
	ROUGHNESS = 0.53;
	EMISSION = tint * (1.0 - COLOR.a) * 0.73;
}

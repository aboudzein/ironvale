shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Every lookout on the map in one call: a stone post and the pennant over it. UV.x
// tells the two apart, and the instance says who holds the post.
uniform vec3 wash : source_color = vec3(0.70, 0.72, 0.75);
uniform vec3 open : source_color = vec3(0.98039, 0.60392, 0.07843);
uniform vec3 held : source_color = vec3(0.12941, 0.47059, 1.0);
varying float cloth;
varying float mine;

vec3 linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	cloth = UV.x;
	mine = INSTANCE_CUSTOM.x;
}

void fragment() {
	vec3 tint = COLOR.rgb;
	if (cloth > 0.5) {
		// Pennant vertices only store how much paler than the cloth they are.
		tint = mix(mine > 0.5 ? vec3(0.12941, 0.47059, 1.0) : vec3(0.98039, 0.60392, 0.07843), vec3(1.0), COLOR.r);
		EMISSION = (mine > 0.5 ? held : open) * 0.16;
	}
	ALBEDO = wash * (OUTPUT_IS_SRGB ? tint : linear(tint));
	METALLIC = cloth > 0.5 ? 0.04 : 0.1;
	ROUGHNESS = cloth > 0.5 ? 0.90 : 0.84;
}

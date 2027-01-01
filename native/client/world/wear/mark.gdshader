shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// Burnt ground under a ruin or a wreck. One plane mesh, scaled to fit.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
// twin.gd hands it over with each row.
varying flat float strength;
varying vec3 at;

void vertex() {
	strength = INSTANCE_CUSTOM.x;
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float rough = texture(grain, at.xz * 0.42).r * 0.6 + texture(grain, at.xz * 1.5).g * 0.4;
	float scorch = 1.0 - smoothstep(0.30, 1.0, r + (rough - 0.5) * 0.75);
	ALBEDO = mix(vec3(0.16, 0.135, 0.105), vec3(0.045, 0.038, 0.034), smoothstep(0.15, 0.75, scorch));
	ALPHA = scorch * 0.86 * strength * (1.0 - smoothstep(0.88, 1.0, r));
}

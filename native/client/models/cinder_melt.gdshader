shader_type spatial;
render_mode unshaded, shadows_disabled;
// Molten slag under a drifting crust. Heat falls to zero when the plant dies.

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 drift;
instance uniform float heat = 1.0;
varying vec3 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float broad = texture(grain, at.xz * 0.62 + drift).r;
	float fine = texture(grain, at.xz * 1.9 - drift.yx * 1.7).g;
	float cool = broad * 0.62 + fine * 0.38;
	vec3 glow = mix(vec3(1.0, 0.69, 0.23), vec3(1.0, 0.27, 0.035), smoothstep(0.34, 0.53, cool));
	glow = mix(glow, vec3(0.20, 0.028, 0.010), smoothstep(0.54, 0.68, cool));
	ALBEDO = mix(vec3(0.018, 0.015, 0.014), glow, heat);
}

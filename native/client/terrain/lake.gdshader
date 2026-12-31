shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec2 cells;
uniform float padding;
uniform vec2 region;
uniform sampler2D depth_map : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec2 point;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 uv = (point / region * cells + padding + 0.5) / (cells + 2.0 * padding + 1.0);
	float deep = texture(depth_map, uv).r;
	float swell = texture(grain, point * vec2(0.027,0.071) + vec2(TIME * 0.005,0.0)).r;
	float wave = texture(grain, point * vec2(0.14,0.54) + vec2(-TIME * 0.017,TIME * 0.029)).r;
	float wake = texture(grain, point * vec2(0.15,0.59) + vec2(TIME * 0.021,TIME * 0.023)).r;
	float ripple = swell * 0.32 + wave * 0.4 + wake * 0.28;
	vec3 sea = mix(vec3(0.23,0.73,0.71), vec3(0.03,0.35,0.49), smoothstep(0.08,1.0,deep));
	sea += (ripple - 0.48) * vec3(0.15,0.29,0.39);
	float spray = 1.0 - smoothstep(0.03,0.27,deep + (wave - 0.48) * 0.19);
	float roll = 0.5 + 0.5 * sin(deep * 31.0 + TIME * 2.5 + 10.0 * swell);
	float foam = (1.0 - smoothstep(0.15,0.65,deep)) * smoothstep(0.78,1.0,roll) * wave;
	sea = mix(sea,vec3(0.88,0.97,0.93),0.76 * spray + 0.72 * foam);
	ALBEDO = sea + 0.47 * smoothstep(0.69,0.81,ripple);
}

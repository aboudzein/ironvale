shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled, skip_vertex_transform;
// Gulls that rest on the shore, rise together, wheel over the water and come back.
// The whole flock of a map is one draw call, and nothing runs on the processor.
//   UV.x   how far out on the wing, -1 to 1      UV.y   1 for the black tips
//   COLOR  when this bird sets off, how wide and how high it wheels, its own beat
varying float tip;

void vertex() {
	vec3 home = MODEL_MATRIX[3].xyz;
	float beat = COLOR.a * 6.28;
	float u = fract(TIME / 46.0 + COLOR.r);
	// Up within a few seconds, around a few times, and down again.
	float aloft = smoothstep(0.30 + COLOR.a * 0.02, 0.38 + COLOR.a * 0.02, u) * (1.0 - smoothstep(0.90 - COLOR.a * 0.03, 0.985 - COLOR.a * 0.02, u));
	float turn = (u - 0.3) * 30.0 * (COLOR.a > 0.5 ? 1.0 : -1.0) + beat;
	float wide = (1.0 + COLOR.g * 2.6) * aloft;
	vec3 at = home + vec3(cos(turn) * wide, (0.55 + COLOR.b * 1.1) * aloft, sin(turn) * wide * 0.8);
	vec2 course = vec2(-sin(turn), cos(turn) * 0.8) * (COLOR.a > 0.5 ? 1.0 : -1.0);
	course = normalize(mix(vec2(cos(beat), sin(beat)), course, step(0.02, aloft)));
	float climb = smoothstep(0.30, 0.34, u) * (1.0 - smoothstep(0.40, 0.46, u));
	float flap = sin(TIME * (9.0 + COLOR.a * 2.0) + beat) * mix(0.16, 0.60, climb) * smoothstep(-0.5, 0.3, sin(TIME * 0.9 + beat) + climb);
	vec3 v = VERTEX;
	float span = abs(UV.x);
	// On the ground the wings are folded along the back.
	v.z *= mix(0.16, 1.0, smoothstep(0.0, 0.08, aloft));
	v.x -= span * span * mix(0.05, 0.016, aloft);
	v.y += span * (flap * 0.07 + 0.012 * aloft) + (1.0 - aloft) * 0.016;
	float bank = 0.35 * aloft * (COLOR.a > 0.5 ? 1.0 : -1.0);
	v.y += v.z * bank;
	vec3 right = vec3(-course.y, 0.0, course.x);
	vec3 p = at + vec3(course.x, 0.0, course.y) * v.x + right * v.z + vec3(0.0, v.y, 0.0);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	tip = UV.y;
}

void fragment() {
	ALBEDO = mix(vec3(0.80, 0.81, 0.80), vec3(0.055, 0.058, 0.065), smoothstep(0.55, 0.75, tip));
	ROUGHNESS = 0.9;
}

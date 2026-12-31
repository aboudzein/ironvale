shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

// The source painting is sampled inside its meadow only. No painted scenery
// is baked into the mountain faces, roads or props when the camera turns.
uniform sampler2D field : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec3 ground;
varying float slope;

void vertex() {
	ground = VERTEX;
	slope = 1.0 - NORMAL.y;
}

void fragment() {
	vec2 p = ground.xz;
	float patch = texture(grain, p * 0.047).r;
	float grass = texture(grain, p * 0.22).r;
	float fleck = texture(grain, p * 1.38).r;
	vec2 tile = abs(fract(p * vec2(0.072,0.093) + patch * 0.07) - 0.5);
	vec2 uv = vec2(0.468,0.27) + vec2(0.081,0.054) * (tile * 4.0 - 1.0);
	vec3 paint = texture(field, uv).rgb;
	float seed = (grass - 0.5) * 0.082 + (fleck - 0.5) * 0.116;
	vec3 meadow = mix(vec3(0.29,0.44,0.23), vec3(0.53,0.60,0.32), patch);
	vec3 turf = mix(meadow, paint * vec3(0.95,1.02,0.91), 0.45) + seed;
	float track = COLOR.r + (grass - 0.5) * 0.10 + (fleck - 0.5) * 0.05;
	float rut = 1.0 - smoothstep(0.017,0.066,abs(track - 0.72));
	float wear = smoothstep(0.25,0.64,track) * (0.31 + patch * 0.33) + rut * 0.47;
	vec3 loam = vec3(0.68,0.595,0.385) + seed * 1.6 - rut * vec3(0.034,0.061,0.041);
	vec3 shade = mix(turf, loam, clamp(wear, 0.0, 1.0));
	shade = mix(shade, vec3(0.32,0.31,0.19) + seed, COLOR.g * 0.86);
	vec3 stone = mix(vec3(0.29,0.30,0.29),vec3(0.57,0.53,0.44),grass);
	stone += (fleck - 0.45) * 0.22 + 0.012 * sin(ground.y * 19.0 + patch * 9.0);
	float crag = smoothstep(0.00,0.23,ground.y);
	float vein = texture(grain, (p * 0.46) + vec2(ground.y * 0.32)).r;
	stone += (vein - 0.5) * 0.21;
	float summit = smoothstep(0.2,0.92,ground.y) * (1.0 - smoothstep(0.01,0.14,slope));
	shade = mix(shade, mix(stone,turf * 0.88,summit),crag);
	shade = mix(shade, vec3(0.78,0.69,0.49) + seed, 1.0 - smoothstep(-0.12,0.0,ground.y));
	ALBEDO = clamp(shade * vec3(0.65,0.66,0.69), vec3(0.02), vec3(1.0));
	ROUGHNESS = 1.0;
}

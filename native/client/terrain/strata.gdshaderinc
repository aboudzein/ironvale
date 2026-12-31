// Shared surface library. Layers in the ground arrays:
// 0 turf, 1 soil, 2 granite, 3 lake shingle. Albedo alpha holds relief.
uniform sampler2DArray surface : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray bumps : filter_linear_mipmap, repeat_enable;
uniform sampler2D macro : filter_linear_mipmap, repeat_enable;

vec3 facing(vec3 n) {
	vec3 w = pow(abs(n), vec3(5.0));
	return w / (w.x + w.y + w.z);
}

// Granite projected from three sides, tilted so its joints dip with the beds.
vec4 granite(vec3 p, vec3 n, float scale, out vec3 bent, out float cavity) {
	vec3 w = facing(n);
	vec3 q = p * scale;
	q.y += (p.x * 0.17 + p.z * 0.09) * scale;
	vec4 color = texture(surface, vec3(q.zy, 2.0)) * w.x
		+ texture(surface, vec3(q.xz, 2.0)) * w.y
		+ texture(surface, vec3(q.xy, 2.0)) * w.z;
	vec3 a = texture(bumps, vec3(q.zy, 2.0)).xyz;
	vec3 b = texture(bumps, vec3(q.xz, 2.0)).xyz;
	vec3 c = texture(bumps, vec3(q.xy, 2.0)).xyz;
	a.xy = a.xy * 2.0 - 1.0;
	b.xy = b.xy * 2.0 - 1.0;
	c.xy = c.xy * 2.0 - 1.0;
	bent = vec3(0.0, a.y, a.x) * w.x + vec3(b.x, 0.0, b.y) * w.y + vec3(c.x, c.y, 0.0) * w.z;
	cavity = a.z * w.x + b.z * w.y + c.z * w.z;
	return color;
}

// Sedimentary banding in metres of elevation: tone in x, shelf shadow in y.
vec2 bedding(vec3 p, float warp) {
	float level = p.y + p.x * 0.10 + p.z * 0.055 + (warp - 0.5) * 0.34;
	float tone = texture(macro, vec2(level * 0.83, 0.37)).b * 0.6 + texture(macro, vec2(level * 2.9, 0.71)).b * 0.4;
	float seam = abs(fract(level * 4.3 + warp) - 0.5) * 2.0;
	return vec2(tone, smoothstep(0.80, 0.98, seam));
}

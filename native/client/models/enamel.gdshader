shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 body_pos;
varying vec3 face;

void vertex() {
	body_pos = VERTEX;
	face = NORMAL;
}

float hash21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.x + q.y) * q.z);
}

float deposits(vec2 p) {
	vec2 f = fract(p);
	vec2 cell = floor(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(cell), hash21(cell + vec2(1,0)), f.x),
		mix(hash21(cell + vec2(0,1)), hash21(cell + vec2(1)), f.x), f.y);
}

void fragment() {
	// Planar coordinates stay attached to each rigid part, including rotating guns.
	vec3 n = abs(face);
	vec2 uv = n.y > max(n.x, n.z) ? body_pos.xz : vec2(
		n.x > n.z ? body_pos.z : body_pos.x, body_pos.y);
	float pixel = max(length(dFdx(uv)), length(dFdy(uv)));
	float detail = 1.0 - smoothstep(0.007, 0.021, pixel);
	float coat = deposits(uv * 8.5);
	float streak = deposits(uv * vec2(63.0, 7.6));
	float metal = hash21(floor(uv * 156.0));
	float dust = (1.0 - smoothstep(-0.06, 0.35, body_pos.y)) * (0.68 + coat * 0.32);
	vec3 tint = COLOR.rgb;
	float high = max(max(tint.r, tint.g), tint.b);
	float low = min(min(tint.r, tint.g), tint.b);
	float bare = (1.0 - smoothstep(0.06, 0.27, high - low)) * smoothstep(0.1, 0.4, high);
	// Fade the smallest scuffs instead of allowing them to shimmer at map scale.
	vec3 paint = mix(tint, vec3(dot(tint, vec3(0.28,0.57,0.15))), 0.105);
	paint *= 0.9 + coat * 0.15 + detail * ((metal - 0.5) * 0.14 + (streak - 0.5) * 0.1);
	paint = mix(paint, vec3(0.31,0.26,0.18), dust * 0.23);
	paint *= (1.0 - 0.23 * dust) * 0.72;
	if (!OUTPUT_IS_SRGB) {
		paint = pow((paint + 0.055) / 1.055, vec3(2.4));
	}
	ALBEDO = paint;
	METALLIC = mix(0.14,0.38,bare);
	ROUGHNESS = 0.43 + 0.17 * coat + 0.13 * dust - 0.12 * bare;
	// Vertex alpha identifies luminous windows, lamps and optics.
	EMISSION = tint * (1.0 - COLOR.a) * 0.73;
}

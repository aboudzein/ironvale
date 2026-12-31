shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

// Clear alpine water: a refracted shingle bed that absorbs into deep blue,
// with ripples mirroring the sky and the actual ridges and trees on shore.
#include "strata.gdshaderinc"

uniform vec2 cells;
uniform float padding;
uniform vec2 region;
uniform sampler2D depth_map : filter_linear, repeat_disable;
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
varying vec2 point;

vec2 chart(vec2 p) {
	return (p / region * cells + padding + 0.5) / (cells + 2.0 * padding + 1.0);
}

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float deep = texture(depth_map, chart(point)).r;
	vec4 wide = texture(macro, point * 0.021 + vec2(TIME * 0.0011, 0.0));
	vec3 a = texture(ripples, point * 0.115 + vec2(TIME * 0.007, TIME * 0.012)).rgb;
	vec3 b = texture(ripples, point.yx * vec2(0.31, 0.27) + vec2(-TIME * 0.016, TIME * 0.011)).rgb;
	vec3 c = texture(ripples, point * 0.83 + vec2(TIME * 0.021, -TIME * 0.032)).rgb;
	// Wind lanes: ruffled water between glassy, sheltered slicks.
	float wind = mix(0.35, 1.25, smoothstep(0.34, 0.64, wide.g)) * mix(0.45, 1.0, smoothstep(0.04, 0.6, deep));
	vec2 slope = ((a.xy - 0.5) * 0.55 + (b.yx - 0.5) * 0.7 + (c.xy - 0.5) * 0.55) * wind;
	vec3 n = normalize(vec3(-slope.x * 0.26, 1.0, -slope.y * 0.26));

	vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 ray = reflect(-eye, n);
	ray.y = max(ray.y, 0.08);

	vec2 bed_at = point - n.xz * deep * 0.9 - eye.xz * deep * 0.35;
	vec3 bed = texture(surface, vec3(bed_at * 0.86, 3.0)).rgb;
	bed = mix(bed, vec3(0.30, 0.27, 0.19) * (0.7 + 0.6 * wide.r), smoothstep(0.10, 0.55, deep) * 0.6);
	float light_net = 1.0 - abs(b.b + a.b - 1.0) * 5.0;
	bed *= 0.62 + 0.55 * max(light_net, 0.0) * smoothstep(0.02, 0.15, deep);
	vec3 through = exp(-deep * vec3(3.6, 1.05, 0.95));
	vec3 body = mix(vec3(0.010, 0.066, 0.082), vec3(0.018, 0.100, 0.105), wide.b);
	vec3 water = bed * through + body * (1.0 - through);

	vec2 heaven = ray.xz / ray.y;
	float cloud = texture(macro, heaven * 0.10 + point * 0.012 + TIME * 0.0009).r;
	vec3 sky = mix(vec3(0.50, 0.62, 0.70), vec3(0.12, 0.27, 0.46), smoothstep(0.35, 0.95, ray.y));
	sky = mix(sky, vec3(0.78, 0.82, 0.84), smoothstep(0.50, 0.80, cloud) * 0.70);
	// March the reflected ray over the shore's height and canopy chart.
	float hit = 0.0;
	for (int i = 1; i <= 11; i++) {
		float t = float(i * i) * 0.030 + 0.02;
		float land = texture(depth_map, chart(point + ray.xz * t)).g * 3.4;
		hit = max(hit, smoothstep(-0.02, 0.16, land - t * ray.y - 0.05) * smoothstep(0.0, 0.05, land));
	}
	vec3 bank = mix(vec3(0.022, 0.038, 0.024), vec3(0.090, 0.092, 0.084), wide.a * 0.7);
	vec3 mirror = mix(sky, bank, hit);
	float facing_eye = clamp(dot(n, eye), 0.0, 1.0);
	float gloss = clamp(0.25 + 1.5 * pow(1.0 - facing_eye, 3.0), 0.0, 0.85) * smoothstep(0.0, 0.10, deep);
	water *= mix(1.0, 0.55, hit * smoothstep(0.05, 0.3, deep));

	// A thin broken lip of wash follows the shoreline.
	float lap = deep + (a.b - 0.5) * 0.05 + sin(TIME * 0.8 + wide.r * 30.0) * 0.007;
	float wash = (1.0 - smoothstep(0.085, 0.125, lap)) * smoothstep(0.42, 0.62, c.b * 0.6 + b.b * 0.4);
	ALBEDO = mix(water * (1.0 - gloss * 0.5), vec3(0.62, 0.68, 0.67), wash * 0.50);
	EMISSION = mirror * gloss * (1.0 - wash * 0.6);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.16;
	SPECULAR = 0.55;
}

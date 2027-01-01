shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
// Union flags stream from a pole and banners hang from a beam. The mission
// clock drives the wind, so cloth holds still while the game is paused.

uniform bool hanging = false;
uniform float gust;
// Four convex blades of the emblem, clockwise, in a unit square with Y up.
uniform vec2 blades[16];
// Width and height in metres, which twin.gd hands over with each row.
varying flat vec2 size;

void vertex() {
	size = INSTANCE_CUSTOM.xy;
	float seed = INSTANCE_CUSTOM.z;
	float run = hanging ? UV.y : UV.x;
	float across = hanging ? UV.x : UV.y;
	float reach = hanging ? size.y : size.x;
	float slack = smoothstep(0.0, 0.7, run) * reach * (hanging ? 0.022 : 0.062);
	float a = run * 7.4 - gust * 4.0 + across * 1.1 + seed;
	float b = run * 12.7 - gust * 7.0 - across * 1.9 + seed * 2.3;
	VERTEX.z += slack * (sin(a) + 0.38 * sin(b));
	float slope = slack * (7.4 * cos(a) + 4.8 * cos(b)) / reach;
	if (hanging) {
		NORMAL = normalize(vec3(0.0, slope, 1.0));
	} else {
		VERTEX.y -= run * run * reach * 0.09;
		NORMAL = normalize(vec3(-slope, 0.0, 1.0));
	}
}

float fray(float x) {
	return fract(sin(floor(x) * 57.31) * 4375.85);
}

void fragment() {
	// Weathered hem at the free end, cut into two tails on a banner.
	vec2 edge = abs(UV - 0.5) * 2.0;
	float hem = hanging ? 1.0 - 0.17 * (1.0 - edge.x) : 1.0 - 0.09 * fray(UV.y * 9.0) - 0.05 * fray(UV.y * 23.0);
	if ((hanging ? UV.y : UV.x) > hem) {
		discard;
	}
	vec2 center = hanging ? vec2(0.5, 0.40) : vec2(0.47, 0.5);
	float unit = min(size.x, size.y) * (hanging ? 0.86 : 0.80);
	vec2 p = (UV - center) * size / unit * vec2(1.0, -1.0);
	float pixel = max(fwidth(p.x), fwidth(p.y)) * 0.7;
	float mark = 0.0;
	for (int i = 0; i < 4; i++) {
		float inside = 1.0;
		for (int j = 0; j < 4; j++) {
			vec2 from = blades[i * 4 + j];
			vec2 way = normalize(blades[i * 4 + (j + 1) % 4] - from);
			inside = min(inside, dot(p - from, vec2(way.y, -way.x)));
		}
		mark = max(mark, smoothstep(-pixel, pixel, inside));
	}
	float weave = 0.93 + 0.07 * sin(UV.x * size.x * 460.0) * sin(UV.y * size.y * 460.0) * (1.0 - smoothstep(0.002, 0.006, fwidth(UV.x) * size.x));
	vec3 cloth = vec3(0.47, 0.018, 0.014);
	float border = hanging ? step(0.86, edge.x) : step(UV.x, 0.07) + step(0.86, edge.y);
	cloth = mix(cloth, vec3(0.022, 0.018, 0.018), min(border, 1.0));
	cloth = mix(cloth, vec3(0.74, 0.66, 0.53), mark);
	ALBEDO = cloth * weave;
	ROUGHNESS = 0.95;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}

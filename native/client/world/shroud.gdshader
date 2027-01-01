shader_type canvas_item;
render_mode unshaded;

uniform sampler2D sight : filter_linear, repeat_disable;
uniform vec2 origin;
uniform vec2 east;
uniform vec2 south;
uniform vec2 texel;

float noise2(vec2 p) {
	vec2 f = fract(p);
	vec2 base = floor(p);
	f = f * f * (3.0 - 2.0 * f);
	// Neighbours have to work out a corner they share in the same way, or rounding gives
	// them different numbers and the fog gets straight edges.
	vec2 weigh = vec2(17.21, 41.73);
	vec4 dots = vec4(dot(base, weigh), dot(base + vec2(1.0, 0.0), weigh), dot(base + vec2(0.0, 1.0), weigh), dot(base + vec2(1.0, 1.0), weigh));
	vec4 n = fract(sin(dots) * 43758.5);
	return mix(mix(n.x, n.y, f.x), mix(n.z, n.w, f.x), f.y);
}

void fragment() {
	vec2 uv = origin + east * UV.x + south * UV.y;
	vec2 tile = uv / texel;
	float cloud = 0.6 * noise2(tile * 0.15) + 0.4 * noise2(tile * 0.48);
	uv += texel * (cloud - 0.5) * 1.35;
	// Nine bilinear taps give a soft, terrain-locked perimeter as a scout moves.
	vec2 d = texel * 1.45;
	float a = texture(sight, uv).a * 4.0;
	a += 2.0 * (texture(sight, uv + vec2(d.x,0.0)).a + texture(sight, uv - vec2(d.x,0.0)).a
		+ texture(sight, uv + vec2(0.0,d.y)).a + texture(sight, uv - vec2(0.0,d.y)).a);
	a += texture(sight, uv + d).a + texture(sight, uv - d).a
		+ texture(sight, uv + vec2(d.x,-d.y)).a + texture(sight, uv + vec2(-d.x,d.y)).a;
	a /= 16.0;
	vec2 bank = min(uv, 1.0 - uv) / texel;
	a = max(a, 1.0 - smoothstep(-0.3, 3.0, min(bank.x, bank.y)));
	vec3 shade = mix(vec3(0.075,0.16,0.20), vec3(0.019,0.048,0.076), a);
	COLOR = vec4(shade + (cloud - 0.5) * 0.045, a);
}

shader_type canvas_item;
render_mode unshaded;

uniform sampler2D sight : filter_linear, repeat_disable;
uniform vec2 origin;
uniform vec2 east;
uniform vec2 south;
uniform vec2 texel;
// Places where a satellite has just lifted the fog: the middle, in cells of the map, the
// radius in cells of the ground, and how far the lid is off. Under a radius below zero the
// lid is a ring that runs over the whole map, and the last number is how far it has come.
uniform int lids = 0;
uniform vec4 lid[4];
uniform sampler2D before : filter_linear, repeat_disable;
// A step up on the screen, in cells, for a lid that is off all the way. How much shorter
// a cell is from north to south than it looks.
uniform vec2 lift;
uniform float flat_ = 0.72;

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

float soft(sampler2D map, vec2 uv) {
	vec2 d = texel * 1.45;
	float a = texture(map, uv).a * 4.0;
	a += 2.0 * (texture(map, uv + vec2(d.x,0.0)).a + texture(map, uv - vec2(d.x,0.0)).a
		+ texture(map, uv + vec2(0.0,d.y)).a + texture(map, uv - vec2(0.0,d.y)).a);
	a += texture(map, uv + d).a + texture(map, uv - d).a
		+ texture(map, uv + vec2(d.x,-d.y)).a + texture(map, uv + vec2(-d.x,d.y)).a;
	return a / 16.0;
}

void fragment() {
	vec2 uv = origin + east * UV.x + south * UV.y;
	vec2 tile = uv / texel;
	float cloud = 0.6 * noise2(tile * 0.15) + 0.4 * noise2(tile * 0.48);
	uv += texel * (cloud - 0.5) * 1.35;
	// Nine bilinear taps give a soft, terrain-locked perimeter as a scout moves.
	float a = soft(sight, uv);
	float rim = 0.0;
	for (int i = 0; i < lids; i++) {
		vec2 cell = uv / texel;
		if (lid[i].z < 0.0) {
			// Whatever the ring hasn't reached looks as it did.
			float far = length((cell - lid[i].xy) * vec2(1.0, 1.0 / flat_)) - lid[i].w;
			a = mix(a, soft(before, uv), smoothstep(-6.0, 2.0, far));
			continue;
		}
		// The lid is the fog that lay here. It comes up, larger and thinner, and is gone.
		float off = lid[i].w;
		vec2 from = (cell - lift * off - lid[i].xy) / (1.0 + 0.22 * off);
		float r = length(from * vec2(1.0, 1.0 / flat_)) / lid[i].z;
		float on = (1.0 - smoothstep(1.03, 1.10, r)) * (1.0 - off * off);
		a = max(a, soft(before, (from + lid[i].xy) * texel) * on);
		rim = max(rim, smoothstep(0.96, 1.05, r) * (1.0 - smoothstep(1.05, 1.10, r)) * off * (1.0 - off) * 2.2);
	}
	vec2 bank = min(uv, 1.0 - uv) / texel;
	a = max(a, 1.0 - smoothstep(-0.3, 3.0, min(bank.x, bank.y)));
	vec3 shade = mix(vec3(0.075,0.16,0.20), vec3(0.019,0.048,0.076), a);
	COLOR = vec4(shade + (cloud - 0.5) * 0.045 + vec3(0.20, 0.62, 0.74) * rim, max(a, rim * 0.6));
}

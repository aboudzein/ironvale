shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
// Smoke, fire, dust and sparks as a pure function of the mission clock. No puff
// has any state, so a paused game holds still and a loaded one shows the same
// cloud. air.gd packs each puff's numbers into its instance transform, which
// keeps full precision where instance colours do not.
//
//   column 0  since, until, life. A negative life plays once instead of looping.
//   column 1  size, speed, spread
//   column 2  kind, strength, seed
//   column 3  where it comes from
//   CUSTOM    lean x, lean z, rank among its siblings, growth

uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float clock;
varying flat vec4 tone;
varying flat vec4 look;  // kind, age 0 to 1, seed, strength

const vec3 WIND = vec3(0.42, 0.10, 0.0);

vec3 roll(float n) {
	return fract(sin(vec3(n, n + 1.7, n + 3.1) * vec3(12.9898, 78.233, 37.719)) * 43758.5453);
}

void vertex() {
	vec3 timing = MODEL_MATRIX[0].xyz;
	vec3 shape = MODEL_MATRIX[1].xyz;
	int kind = int(MODEL_MATRIX[2].x + 0.5);
	float strength = MODEL_MATRIX[2].y;
	float seed = MODEL_MATRIX[2].z;
	float rank = INSTANCE_CUSTOM.z;
	float life = abs(timing.z);
	float age;
	float turn = 0.0;
	bool alive = life > 0.0;
	if (timing.z < 0.0) {
		age = clock - mix(timing.x, timing.y, rank);
		alive = alive && age >= 0.0 && age < life;
	} else if (alive) {
		float cycle = clock / life + rank;
		turn = floor(cycle);
		age = (cycle - turn) * life;
		alive = clock - age >= timing.x && clock - age <= timing.y;
	}
	// A weaker source shows fewer puffs, and the last one thins out first.
	float share = clamp((strength - rank * 0.72) * 4.0, 0.0, 1.0);
	alive = alive && share > 0.0;
	if (!alive) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		float u = age / life;
		vec3 dice = roll(seed * 7.13 + mod(turn, 97.0) * 3.77);
		vec3 more = roll(seed * 3.31 + mod(turn, 89.0) * 5.19);
		float ring = dice.x * 6.28318;
		vec3 out_way = vec3(cos(ring), 0.0, sin(ring));
		vec3 at = MODEL_MATRIX[3].xyz + out_way * sqrt(dice.y) * shape.z;
		vec3 lean = vec3(INSTANCE_CUSTOM.x, 0.0, INSTANCE_CUSTOM.y);
		float size = shape.x * (0.72 + 0.56 * dice.z);
		float spin = (more.x - 0.5) * 6.0 + (more.y - 0.5) * u * 1.6;
		vec2 stretch = vec2(1.0);
		vec3 streak = vec3(0.0);
		if (kind == 0) {
			// Smoke leans downwind and opens as it climbs.
			at += (normalize(vec3(0.40, 1.0, -0.16)) + (more - 0.5) * 0.30) * shape.y * age + WIND * 0.5 * age * age;
			size *= mix(0.30, INSTANCE_CUSTOM.w, sqrt(u));
		} else if (kind == 1) {
			// Flames draw together as they rise.
			at = MODEL_MATRIX[3].xyz + out_way * sqrt(dice.y) * shape.z * (1.0 - u * 0.7);
			at.y += shape.y * (0.7 + 0.6 * more.z) * age;
			at += WIND * 0.35 * age * age + lean * age;
			size *= (0.55 + 1.1 * u) * (1.0 - u * u * 0.75);
			stretch = vec2(0.78, 1.45);
			spin = (more.x - 0.5) * 0.5;
		} else if (kind == 2) {
			// Dust rolls outward along the ground and loses its push.
			float drag = (1.0 - exp(-2.4 * age)) / 2.4;
			at += out_way * shape.y * (0.45 + dice.z) * drag + WIND * 0.35 * age * age;
			at.y += shape.y * (0.10 + 0.30 * more.z) * drag;
			size *= mix(0.40, INSTANCE_CUSTOM.w, sqrt(u));
		} else if (kind == 3) {
			// A fireball bursts, slows, and climbs as it turns to smoke.
			float drag = (1.0 - exp(-4.5 * age)) / 4.5;
			vec3 way = normalize(vec3(out_way.x, 0.25 + more.z * 1.1, out_way.z));
			at += way * shape.y * (0.5 + more.y) * drag + vec3(0.18, 0.42, -0.05) * age * age;
			size *= mix(0.35, INSTANCE_CUSTOM.w, 1.0 - exp(-5.0 * u));
		} else if (kind == 4) {
			// A standing glow, unsteady like the fire behind it.
			size = shape.x * (0.88 + 0.12 * sin(clock * 11.0 + seed * 9.0) * sin(clock * 7.3 + seed * 5.0));
			at = MODEL_MATRIX[3].xyz;
			spin = 0.0;
		} else if (kind == 5) {
			// Sparks fly in an arc and streak along their path.
			vec3 speed = normalize(vec3(out_way.x + lean.x * 2.0, 0.5 + more.z * 1.5, out_way.z + lean.z * 2.0)) * shape.y * (0.45 + more.y * 0.9);
			at = MODEL_MATRIX[3].xyz + speed * age + vec3(0.0, -1.9, 0.0) * age * age;
			streak = speed + vec3(0.0, -3.8, 0.0) * age;
			at.y = max(at.y, 0.015);
		} else if (kind == 6) {
			// A welder works in short, uneven strokes and then moves along.
			float shift = fract(clock / 5.4 + seed);
			float stroke = step(0.30, fract(clock * 1.9 + seed * 3.0)) * step(shift, 0.62);
			size = shape.x * stroke * (0.62 + 0.38 * fract(sin(floor(clock * 24.0) + seed) * 4375.5));
			at = MODEL_MATRIX[3].xyz;
			spin = floor(clock * 24.0);
		} else {
			// One flash, gone in a blink.
			at = MODEL_MATRIX[3].xyz;
			size = shape.x * (0.45 + 0.55 * sqrt(u));
		}
		vec3 sight = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
		vec2 corner = VERTEX.xy;
		if (kind == 5) {
			vec2 way = (mat3(VIEW_MATRIX) * streak).xy;
			float fast = length(way);
			way = fast > 0.001 ? way / fast : vec2(0.0, 1.0);
			sight.xy += way * corner.y * (shape.x + fast * 0.060) + vec2(way.y, -way.x) * corner.x * shape.x;
		} else {
			vec2 turned = vec2(cos(spin), sin(spin));
			corner *= stretch * size;
			sight.xy += vec2(corner.x * turned.x - corner.y * turned.y, corner.x * turned.y + corner.y * turned.x);
			// Lean toward the eye, so a cloud does not slice into the wall behind it.
			sight.z += kind == 4 || kind == 7 ? 0.9 : size * 0.45;
		}
		POSITION = PROJECTION_MATRIX * vec4(sight, 1.0);
		tone = COLOR;
		look = vec4(float(kind), u, seed + turn * 0.37, share);
	}
}

void fragment() {
	int kind = int(look.x + 0.5);
	float u = look.y;
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float disc = clamp(1.0 - r, 0.0, 1.0);
	vec2 drift = vec2(look.z * 0.61, look.z * 0.37);
	float billow = texture(grain, UV * 0.34 + drift).r * 0.65 + texture(grain, UV * 0.9 - drift + u * 0.12).r * 0.35;
	vec3 color = tone.rgb;
	float cover = 0.0;
	vec3 light = vec3(0.0);
	if (kind == 0 || kind == 2) {
		float body = smoothstep(0.0, 0.75, disc + (billow - 0.52) * (0.42 + 0.5 * u));
		float fade = smoothstep(0.0, kind == 2 ? 0.05 : 0.12, u) * (1.0 - smoothstep(0.35, 1.0, u));
		cover = body * fade * tone.a * smoothstep(0.0, 0.22, disc);
		// The sun is high on the left, so each billow has a lit and a dark side.
		float lit = clamp(0.5 + 0.55 * dot(p, vec2(-0.55, -0.75)) + (billow - 0.5) * 0.9, 0.0, 1.0);
		color *= 0.55 + 0.95 * lit;
	} else if (kind == 1) {
		// Tongues: noise scrolls down through a teardrop.
		float lick = texture(grain, vec2(UV.x * 0.45, UV.y * 0.30 + u * 0.55) + drift).r;
		float drop = clamp(1.0 - length(p * vec2(1.0 + 0.5 * (1.0 - UV.y), 1.0)), 0.0, 1.0);
		float heat = smoothstep(0.12, 0.85, drop * 1.25 + (lick - 0.5) * 1.5) * (1.0 - smoothstep(0.55, 1.0, u));
		light = mix(vec3(0.80, 0.10, 0.01), mix(vec3(1.0, 0.44, 0.05), vec3(1.0, 0.86, 0.42), smoothstep(0.55, 0.95, heat)), smoothstep(0.10, 0.60, heat)) * heat;
		cover = heat * 0.62;
		color = vec3(0.0);
		light *= tone.a;
		cover *= tone.a;
	} else if (kind == 3) {
		float body = smoothstep(0.0, 0.42, disc + (billow - 0.55) * (0.5 + 0.8 * u));
		float heat = clamp(0.92 - u * 2.5 + (billow - 0.5) * 2.4 + disc * 0.35, 0.0, 1.0);
		light = mix(vec3(0.78, 0.13, 0.01), vec3(1.0, 0.62, 0.16), smoothstep(0.30, 0.80, heat)) * smoothstep(0.05, 0.4, heat);
		light += vec3(0.25, 0.32, 0.38) * smoothstep(0.86, 1.0, heat);
		cover = body * (1.0 - smoothstep(0.42, 1.0, u)) * smoothstep(0.0, 0.22, disc);
		light *= cover;
		color *= 0.6 + 0.8 * billow;
		cover *= mix(tone.a, 1.0, heat);
	} else if (kind == 4) {
		light = color * pow(disc, 2.2) * tone.a;
	} else if (kind == 5) {
		light = color * (1.0 - u) * smoothstep(0.0, 0.5, 1.0 - abs(p.x)) * (1.0 - abs(p.y) * 0.6) * 1.3;
		cover = light.r * 0.4;
	} else if (kind == 6) {
		float ray = max(0.0, 1.0 - abs(p.x * p.y) * 26.0) * disc;
		light = color * (pow(disc, 2.6) * 0.8 + ray * 0.55) + vec3(1.0) * smoothstep(0.74, 0.92, disc);
	} else {
		// Many flashes in one place settle at their own colour instead of white.
		float flash = pow(1.0 - u, 1.6) * tone.a;
		light = color * (pow(disc, 2.4) * 0.9 + smoothstep(0.62, 0.95, disc) * 0.6) * flash;
		cover = pow(disc, 2.4) * 0.7 * flash;
		color = vec3(0.0);
	}
	cover *= look.w;
	light *= look.w;
	ALBEDO = color * cover + light;
	ALPHA = clamp(cover, 0.0, 1.0);
}

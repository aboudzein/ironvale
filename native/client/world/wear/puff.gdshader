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

// A circle of the map is an ellipse on the ground. client/input/camera.gd says why.
const float DEEP = 1.0 / 0.72;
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
		} else if (kind == 7) {
			// One flash, gone in a blink.
			at = MODEL_MATRIX[3].xyz;
			size = shape.x * (0.45 + 0.55 * sqrt(u));
		} else if (kind == 8) {
			// A wave of light that runs along the ground.
			at = MODEL_MATRIX[3].xyz;
			size = shape.x * (1.0 - pow(1.0 - u, 2.2));
		} else if (kind == 9) {
			// The wall of dust behind that wave. Every puff has its own direction, so it
			// stays a ring, and it slows down where the blast ends.
			float way = (rank + (dice.x - 0.5) * 0.012) * 6.28318;
			vec3 out_to = vec3(cos(way), 0.0, sin(way) * DEEP);
			// `lean` is where it starts, for a wave that begins at the rim of a shield.
			float front = mix(lean.x, shape.z, 1.0 - exp(-shape.y * age)) * (0.88 + 0.16 * dice.y);
			at = MODEL_MATRIX[3].xyz + out_to * front + WIND * 0.25 * age * age;
			at.y += (0.10 + 0.75 * more.z * more.z) * smoothstep(0.0, 0.5, u) + 0.05 * age;
			size *= mix(0.45, INSTANCE_CUSTOM.w, sqrt(u));
		} else if (kind == 10) {
			// A column that climbs, turns about itself and is torn away by the wind.
			float high = shape.y * (1.0 - exp(-2.0 * age)) * (0.10 + 1.0 * rank);
			float wind = high * high * 0.075 + age * age * 0.030;
			float girth = shape.z * (0.55 + 0.35 * sin(high * 2.1 + seed) + 0.28 * high) * sqrt(dice.y);
			ring += age * 1.3 + high * 1.1;
			at = MODEL_MATRIX[3].xyz + vec3(cos(ring) * girth + wind, high, sin(ring) * girth - wind * 0.35);
			size *= mix(0.40, INSTANCE_CUSTOM.w, sqrt(u)) * (0.75 + 0.5 * rank);
		} else if (kind == 11) {
			// Lightning jumps to another place many times a second.
			float beat = floor(clock * 15.0) + seed * 3.0;
			vec3 jump = roll(mod(beat, 89.0) * 1.37 + seed);
			float way = jump.x * 6.28318;
			at = MODEL_MATRIX[3].xyz;
			streak = vec3(cos(way), (jump.y - 0.55) * shape.z, sin(way)) * shape.y * (0.45 + 0.75 * jump.z);
			streak.y = max(streak.y, 0.03 - at.y);
			size = shape.x * step(0.35, roll(beat * 0.71).y);
		} else if (kind == 12) {
			// A shaft of light straight up.
			at = MODEL_MATRIX[3].xyz;
			streak = vec3(0.0, shape.y, 0.0);
			size = shape.x * (0.7 + 0.3 * sin(clock * 31.0 + seed));
		} else if (kind == 14 || kind == 15) {
			// Lies flat and stays: ground that still glows, or froth on the sea.
			at = MODEL_MATRIX[3].xyz;
			size = shape.x * (kind == 15 ? 0.55 + 0.45 * sqrt(u) : 1.0);
		} else {
			// Smoke along the path of something burning that flew off: `lean` and speed
			// throw it, and the rank says how far along this puff was left behind.
			float when = rank * abs(shape.z);
			vec3 speed = vec3(lean.x, 1.0, lean.z) * shape.y;
			at = MODEL_MATRIX[3].xyz + speed * when + vec3(0.0, -1.35, 0.0) * when * when;
			at.y = max(at.y, 0.03);
			age -= when;
			u = clamp(age / max(life - abs(shape.z), 0.1), 0.0, 1.0);
			at += vec3(0.20, 0.12, -0.04) * max(age, 0.0);
			size *= age < 0.0 ? 0.0 : mix(0.35, INSTANCE_CUSTOM.w, sqrt(u)) * (1.15 - 0.55 * rank);
		}
		vec3 sight = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
		vec2 corner = VERTEX.xy;
		if (kind == 5) {
			vec2 way = (mat3(VIEW_MATRIX) * streak).xy;
			float fast = length(way);
			way = fast > 0.001 ? way / fast : vec2(0.0, 1.0);
			sight.xy += way * corner.y * (shape.x + fast * 0.060) + vec2(way.y, -way.x) * corner.x * shape.x;
		} else if (kind == 11 || kind == 12) {
			// From here to there, as wide as it is told.
			vec2 way = (mat3(VIEW_MATRIX) * streak).xy;
			vec2 side = normalize(vec2(way.y, -way.x) + vec2(0.0001, 0.0));
			sight.xy += way * (corner.y + 0.5) + side * corner.x * size;
			sight.z += 0.9;
		} else if (kind == 8 || kind == 14 || kind == 15) {
			sight = (VIEW_MATRIX * vec4(at + vec3(corner.x, 0.0, corner.y * DEEP) * size * 2.0, 1.0)).xyz;
		} else {
			vec2 turned = vec2(cos(spin), sin(spin));
			corner *= stretch * size;
			sight.xy += vec2(corner.x * turned.x - corner.y * turned.y, corner.x * turned.y + corner.y * turned.x);
			// Lean toward the eye, so a cloud does not slice into the wall behind it.
			// A wide flash has to clear the ground in front of it as well.
			sight.z += kind == 4 || kind == 7 ? max(0.9, size * 0.5) : size * 0.45;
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
	if (kind == 0 || kind == 2 || kind == 9 || kind == 10 || kind == 13) {
		float body = smoothstep(0.0, 0.75, disc + (billow - 0.52) * (0.42 + 0.5 * u));
		float fade = smoothstep(0.0, kind == 0 ? 0.12 : 0.05, u) * (1.0 - smoothstep(0.35, 1.0, u));
		cover = body * fade * tone.a * smoothstep(0.0, 0.22, disc);
		// The sun is high on the left, so each billow has a lit and a dark side.
		float lit = clamp(0.5 + 0.55 * dot(p, vec2(-0.55, -0.75)) + (billow - 0.5) * 0.9, 0.0, 1.0);
		color *= 0.55 + 0.95 * lit;
		if (kind == 10 || kind == 13) {
			// Still burning inside for its first second or two. Cold light burns blue.
			bool cold = tone.b > tone.r * 1.15;
			float heat = clamp(1.05 - u * (kind == 10 ? 4.6 : 3.2) + (billow - 0.5) * 2.2 + disc * 0.3, 0.0, 1.0);
			vec3 fire = cold ? mix(vec3(0.03, 0.22, 0.42), vec3(0.55, 0.95, 1.0), heat) : mix(vec3(0.78, 0.13, 0.01), vec3(1.0, 0.66, 0.20), smoothstep(0.3, 0.85, heat));
			light = fire * smoothstep(0.10, 0.55, heat) * cover;
			color *= 1.0 - 0.8 * smoothstep(0.1, 0.5, heat);
		}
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
		if (tone.b > tone.r * 1.15) {
			light = mix(vec3(0.02, 0.20, 0.46), vec3(0.62, 0.97, 1.0), smoothstep(0.25, 0.85, heat)) * smoothstep(0.05, 0.4, heat);
		}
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
	} else if (kind == 8) {
		float edge = r - 0.90;
		float rim = exp(-edge * edge * 520.0) + 0.30 * smoothstep(0.35, 0.90, r) * step(r, 0.90);
		light = color * rim * pow(1.0 - u, 1.3) * tone.a * step(r, 1.0);
	} else if (kind == 14) {
		// Embers under the ash, in a net of cracks that closes from the outside in.
		float net = abs(texture(grain, UV * 1.30 + drift).r - 0.5) + abs(texture(grain, UV * 3.1 - drift).g - 0.5) * 0.45;
		float left = disc * 1.35 - u * 1.15 + (billow - 0.5) * 0.5;
		float crack = smoothstep(0.085, 0.015, net) * smoothstep(0.05, 0.45, left);
		float beat = 0.82 + 0.18 * sin(clock * 2.3 + billow * 24.0);
		light = (color * crack + color * 0.10 * smoothstep(0.35, 0.95, left)) * beat * (1.0 - u) * tone.a * smoothstep(0.0, 0.02, u);
	} else if (kind == 15) {
		// Threads of foam around holes that grow until the sea is dark again.
		vec2 slow = clock * vec2(0.0035, -0.0022);
		float broad = texture(grain, UV * 1.6 + drift + slow).r;
		float holes = texture(grain, UV * 7.0 - drift - slow * 2.0 + (broad - 0.5) * 0.10).r;
		float thread = 1.0 - smoothstep(0.0, 0.13, abs(holes - 0.5));
		float reach = smoothstep(0.05, 0.55, disc + (broad - 0.5) * 0.7 - u * 0.30) * smoothstep(0.0, 0.15, disc);
		float thick = smoothstep(0.56, 0.74, broad * 0.35 + holes * 0.65 + disc * 0.12 - u * 0.16);
		cover = reach * max(thread * 0.45 * smoothstep(0.38, 0.55, broad), thick * 0.75) * (1.0 - smoothstep(0.25, 1.0, u)) * smoothstep(0.0, 0.01, u) * tone.a;
	} else if (kind == 11) {
		// A jagged thread with a soft skin. The quad runs from end to end along V.
		float along = UV.y;
		float bend = (texture(grain, vec2(along * 0.55 + look.z, look.z * 1.9)).g - 0.5) * 1.15 + (texture(grain, vec2(along * 2.3, look.z)).r - 0.5) * 0.35;
		float off = abs(p.x - bend * smoothstep(0.0, 0.15, along) * 1.1);
		float taper = smoothstep(1.0, 0.55, abs(along * 2.0 - 1.0) * 0.75 + 0.25 * along);
		light = (color * exp(-off * 7.0) * 0.8 + vec3(1.0) * smoothstep(0.075, 0.02, off)) * taper * tone.a;
	} else if (kind == 12) {
		float core = exp(-abs(p.x) * 5.0) * smoothstep(1.0, 0.7, abs(p.x));
		float rise = smoothstep(0.0, 0.08, u) * (1.0 - smoothstep(0.55, 1.0, u));
		light = mix(color, vec3(1.0), core * 0.7) * core * rise * (0.25 + 0.75 * UV.y) * tone.a;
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

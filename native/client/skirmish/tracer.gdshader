shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
// Everything that is a line of light or smoke between two places, as a pure
// function of the mission clock. fire.gd packs one row per round.
//
//   column 0  birth, flight time, life
//   column 1  width, height of the arc, length of the streak, all in metres
//   column 2  kind, seed, strength
//             a wake has no streak, and the bend of its path in its place. Foam has
//             no arc either, but how fast it spreads to each side
//   column 3  where it starts
//   CUSTOM    the way to where it ends
//
// The mesh is a ribbon: UV.x across, UV.y from the start to the end.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float clock;
varying flat vec4 tone;
varying flat vec3 look;  // kind, age 0 to 1, seed
varying float heat;
varying float cover;
varying float burning;

const int STREAK = 0;
const int TRAIL = 1;
const int BOLT = 2;
const int FLARE = 3;
const int POOL = 4;
const int BEAM = 5;
const int WAKE = 6;
const int FOAM = 7;

vec3 arc(vec3 from, vec3 way, float lift, float u) {
	return from + way * u + vec3(0.0, lift * 4.0 * u * (1.0 - u), 0.0);
}

float chance(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	vec3 timing = MODEL_MATRIX[0].xyz;
	vec3 shape = MODEL_MATRIX[1].xyz;
	int kind = int(MODEL_MATRIX[2].x + 0.5);
	float seed = MODEL_MATRIX[2].y;
	float strength = MODEL_MATRIX[2].z;
	vec3 from = MODEL_MATRIX[3].xyz;
	vec3 way = INSTANCE_CUSTOM.xyz;
	float age = clock - timing.x;
	float side = UV.x * 2.0 - 1.0;
	float v = UV.y;
	heat = 1.0;
	cover = strength;
	burning = 0.0;
	tone = COLOR;
	look = vec3(float(kind), clamp(age / max(timing.z, 0.0001), 0.0, 1.0), seed);
	if (timing.z <= 0.0 || age < 0.0 || age >= timing.z) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		vec3 eye = INV_VIEW_MATRIX[2].xyz;
		vec3 at;
		vec3 along;
		float wide = shape.x;
		float pixel = 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
		if (kind == POOL) {
			// Light on the ground around a muzzle or a blast.
			at = from + vec3(side, 0.0, v * 2.0 - 1.0) * shape.x;
		} else {
			float u = v;
			if (kind == STREAK) {
				float reach = max(length(way), 0.001);
				float head = age / timing.y;
				u = clamp(mix(head - shape.z / reach, head, v), 0.0, 1.0);
				wide = max(wide, pixel * 1.3);
			} else if (kind == TRAIL) {
				u = v * min(age / timing.y, 1.0);
				float old = age - u * timing.y;
				float thin = old / (timing.z - timing.y);
				wide *= 0.45 + 2.3 * sqrt(clamp(thin, 0.0, 1.0));
				cover *= pow(clamp(1.0 - thin, 0.0, 1.0), 1.4);
				heat = smoothstep(0.10, 0.0, old) * step(age, timing.y * 1.04);
			} else if (kind == WAKE) {
				// Each link carries on where the last one ended, in place and in age.
				u = v * min(age / timing.y, 1.0);
				float thin = clamp((age - u * timing.y) / (timing.z - timing.y), 0.0, 1.0);
				wide *= 0.40 + 2.4 * sqrt(thin);
				// Twice the strength is a fire. It burns for the first moment of the smoke.
				burning = (cover - 1.0) * smoothstep(0.11, 0.0, thin);
				wide *= 1.0 + burning * 0.9;
				cover = pow(1.0 - thin, 1.3) * smoothstep(0.0, 0.05, thin);
				heat = timing.x + u * timing.y;
			} else if (kind == FOAM) {
				// Behind a ship, flat on the water. It opens like a V and comes to rest.
				u = v * min(age / timing.y, 1.0);
				float old = age - u * timing.y;
				float thin = clamp(old / (timing.z - timing.y), 0.0, 1.0);
				wide += shape.y * old * (1.0 - 0.35 * thin);
				cover = pow(1.0 - thin, 1.5);
				heat = timing.x + u * timing.y;
				burning = strength;
			} else if (kind == FLARE) {
				u = v;
			}
			float rise = kind == FOAM ? 0.0 : shape.y;
			at = arc(from, way, rise, u);
			along = way + vec3(0.0, rise * 4.0 * (1.0 - 2.0 * u), 0.0);
			vec3 across = normalize(cross(along, eye) + vec3(0.00001));
			if (kind == TRAIL) {
				float old = age - u * timing.y;
				at += vec3(0.16, 0.10, -0.04) * old;
				at += across * sin(u * 21.0 + seed * 9.0) * 0.05 * min(old, 1.0) * sqrt(length(way));
			} else if (kind == WAKE) {
				float old = age - u * timing.y;
				vec3 aside = normalize(vec3(-way.z, 0.0, way.x) + vec3(0.00001));
				at += aside * shape.z * 4.0 * u * (1.0 - u) + vec3(0.16, 0.10, -0.04) * old * old * 0.6;
				along += aside * shape.z * 4.0 * (1.0 - 2.0 * u);
				across = normalize(cross(along, eye) + vec3(0.00001));
			} else if (kind == FOAM) {
				vec3 aside = normalize(vec3(-way.z, 0.0, way.x) + vec3(0.00001));
				at += aside * shape.z * 4.0 * u * (1.0 - u);
				along += aside * shape.z * 4.0 * (1.0 - 2.0 * u);
				across = normalize(vec3(-along.z, 0.0, along.x) + vec3(0.00001));
			} else if (kind == BOLT) {
				float beat = floor(clock * 30.0);
				float step_ = floor(v * 16.0 + 0.5);
				float ends = sin(v * 3.14159);
				float jag = chance(step_ + beat * 7.0 + seed * 3.0) - 0.5;
				at += (across * jag + normalize(cross(across, along)) * (chance(step_ * 3.1 + beat + seed) - 0.5)) * 0.34 * ends;
			} else if (kind == BEAM) {
				wide = max(wide, pixel * 1.5);
			}
			at += across * side * wide;
			// Lean toward the eye, so a flash on a hull is not cut in half by it.
			at += eye * (kind == FOAM ? 0.012 : (kind == TRAIL || kind == WAKE ? 0.05 : 0.30));
		}
		POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
	}
}

void fragment() {
	int kind = int(look.x + 0.5);
	float u = look.y;
	float side = abs(UV.x * 2.0 - 1.0);
	float soft = 1.0 - side * side;
	vec3 color = tone.rgb;
	vec3 light = vec3(0.0);
	float solid = 0.0;
	if (kind == STREAK) {
		float body = soft * smoothstep(0.0, 0.75, UV.y) * smoothstep(1.0, 0.93, UV.y);
		light = mix(color, vec3(1.0, 0.97, 0.86), smoothstep(0.55, 1.0, body)) * body * 1.5;
		solid = body * 0.5;
	} else if (kind == TRAIL) {
		float billow = texture(grain, vec2(UV.y * 1.7 + look.z, UV.x * 0.3 + look.z * 0.7)).r;
		float body = smoothstep(0.0, 0.6, soft * (0.45 + billow));
		solid = body * tone.a;
		light = color * solid * (0.72 + 0.5 * (1.0 - UV.x)) * (1.0 - heat);
		light += vec3(1.0, 0.62, 0.22) * heat * soft * 1.6;
	} else if (kind == WAKE) {
		float billow = texture(grain, vec2(heat * 1.3 + look.z, UV.x * 0.35 + look.z * 0.7)).r;
		solid = smoothstep(0.0, 0.7, soft * (0.5 + billow)) * tone.a;
		light = color * solid * (0.78 + 0.4 * (1.0 - UV.x));
		float lick = smoothstep(0.30, 0.95, soft * (0.45 + texture(grain, vec2(clock * 2.3 + heat * 3.0, UV.x * 0.5 + look.z)).r)) * burning;
		light = mix(light, mix(vec3(1.0, 0.30, 0.05), vec3(1.0, 0.85, 0.45), lick * soft), lick);
	} else if (kind == FOAM) {
		// The bow throws a crest to either side. The screws leave a boil between them.
		float churn = texture(grain, vec2(heat * 0.55 + look.z, UV.x * 0.45 + look.z * 0.7)).r;
		float fine = texture(grain, vec2(heat * 2.1, UV.x * 1.9 + look.z)).r;
		float crest = smoothstep(0.50, 0.86, side) * (1.0 - smoothstep(0.90, 1.0, side));
		float boil = smoothstep(0.0, 0.5, soft) * smoothstep(0.30, 0.72, churn * 0.6 + fine * 0.5);
		float body = burning < 1.5 ? crest * (0.55 + 0.75 * fine) : boil * 0.85 + crest * 0.35 * fine;
		solid = clamp(body * 1.45, 0.0, 1.0) * tone.a;
		light = color * solid;
	} else if (kind == BOLT) {
		float fade = pow(1.0 - u, 0.7);
		float core = smoothstep(0.80, 0.94, soft);
		light = (color * pow(soft, 3.0) * 0.75 + vec3(0.92, 1.0, 1.0) * core) * fade;
		solid = core * 0.6 * fade;
	} else if (kind == FLARE) {
		// A flame that starts as narrow as the bore, swells and ends in a point.
		float y = UV.y;
		float across = UV.x * 2.0 - 1.0;
		float lick = texture(grain, vec2(y * 0.55 + look.z, across * 0.4 + look.z * 3.0)).r - 0.5;
		float girth = (0.16 + 1.5 * sqrt(y)) * pow(1.0 - y, 0.85) + lick * 0.35 * y;
		float flame = smoothstep(0.0, 0.34, girth - side * 0.92);
		float core = smoothstep(0.0, 0.30, girth * 0.52 - side * 0.9) * (1.0 - smoothstep(0.35, 0.72, y));
		// Brakes throw two short jets to the sides, close to the muzzle.
		float jet = smoothstep(0.10, 0.0, abs(y - 0.10 - side * 0.10)) * (1.0 - smoothstep(0.3, 1.0, side)) * 0.6;
		float fade = pow(1.0 - u, 1.3);
		light = (color * (flame * (1.0 - 0.45 * y) + jet) + vec3(1.0, 0.93, 0.74) * core * 1.2) * fade * 1.15;
		solid = max(flame, jet) * 0.55 * fade;
	} else if (kind == POOL) {
		// Each pool also covers a little of what lies under it, so a whole column
		// firing at once settles at firelight and never burns out to white.
		float r = length(vec2(UV.x * 2.0 - 1.0, UV.y * 2.0 - 1.0));
		solid = pow(max(0.0, 1.0 - r), 1.7) * (1.0 - u) * (1.0 - u) * 0.62;
		light = color * solid * 0.85;
	} else {
		float fade = 1.0 - u;
		float pulse = 0.6 + 0.4 * sin(UV.y * 30.0 - clock * 26.0);
		light = (color * soft * pulse + vec3(0.9, 1.0, 1.0) * smoothstep(0.75, 1.0, soft)) * fade * 0.8;
	}
	ALBEDO = light * cover;
	ALPHA = clamp(solid * cover, 0.0, 1.0);
}

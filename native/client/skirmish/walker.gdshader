shader_type spatial;
render_mode diffuse_burley, specular_disabled, skip_vertex_transform;
// People and carts going about a base. Each one shuttles between two places,
// and everything about it follows from the clock, so a crowd costs nothing
// between changes. crowd.gd writes one row for each.
//
//   column 0  when it set out, when it was called home, seed
//   column 1  seconds to cross, seconds to wait at either end, sideways bend
//   column 2  top speed when called home
//   column 3  its door
//   CUSTOM    the way to the other place, and what it is (0 hand, 1 porter, 2 guard, 3 cart)
//
// UV2.y names the moving part: 1 and 2 legs, 3 and 4 arms, 5 a load carried out
// and left there, 6 a weapon, 7 wheels.
uniform float clock;
varying float tall;
varying float lamp;

const float HIP = 0.080;
const float SHOULDER = 0.128;

vec3 swung(vec3 v, float pivot, float a) {
	v.y -= pivot;
	return vec3(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a) + pivot, v.z);
}

vec2 bent(vec2 way, float u, float bend) {
	return way * u + vec2(-way.y, way.x) * bend * sin(u * 3.14159);
}

void vertex() {
	vec3 timing = MODEL_MATRIX[0].xyz;
	vec3 pace = MODEL_MATRIX[1].xyz;
	vec2 way = INSTANCE_CUSTOM.xz;
	float role = INSTANCE_CUSTOM.w;
	int part = int(UV2.y + 0.5);
	float age = min(clock, timing.y) - timing.x;
	float since = clock - timing.y;
	bool shown = pace.x > 0.0 && age >= 0.0;
	float cycle = 2.0 * (pace.x + pace.y);
	float t = mod(age, cycle);
	// Out, wait, back, wait.
	float u = clamp(t / pace.x, 0.0, 1.0);
	float walking = step(t, pace.x);
	float heading = 1.0;
	float laden = 1.0;
	if (t > pace.x + pace.y) {
		float back = t - pace.x - pace.y;
		u = 1.0 - clamp(back / pace.x, 0.0, 1.0);
		walking = step(back, pace.x);
		heading = -1.0;
		laden = 0.0;
	} else if (t > pace.x + 0.6) {
		laden = 0.0;
	}
	float reach = length(way);
	float trod = (heading > 0.0 ? u : 2.0 - u) * reach;
	if (since > 0.0) {
		// Drop everything and run for the door.
		float away = u * reach;
		float left = away - since * MODEL_MATRIX[2].x;
		shown = shown && left > 0.0;
		u = max(left, 0.0) / max(reach, 0.001);
		trod += since * MODEL_MATRIX[2].x;
		walking = 1.0;
		heading = -1.0;
		laden = 0.0;
	}
	if (!shown || (part == 5 && laden < 0.5)) {
		VERTEX = vec3(0.0, -1000.0, 0.0);
	} else {
		float step_ = trod * (role > 2.5 ? 1.0 / 0.035 : 30.0);
		float hurry = since > 0.0 ? 1.4 : 1.0;
		vec3 v = VERTEX;
		vec3 n = NORMAL;
		if (role > 2.5) {
			if (part == 7) {
				float axle = UV.x;
				vec3 q = v - vec3(axle, 0.035, 0.0);
				q = vec3(q.x * cos(step_) + q.y * sin(step_), q.y * cos(step_) - q.x * sin(step_), q.z);
				v = q + vec3(axle, 0.035, 0.0);
			} else {
				v.y += sin(trod * 40.0) * 0.0015 * walking;
			}
		} else {
			float swing = sin(step_) * 0.52 * walking * hurry;
			bool carries = role > 0.5 && role < 1.5 && laden > 0.5;
			if (part == 1) { v = swung(v, HIP, swing); }
			if (part == 2) { v = swung(v, HIP, -swing); }
			if (part == 3 || part == 4) {
				float arm = (part == 3 ? -swing : swing) * 0.8;
				if (carries) { arm = 1.15; }
				if (role > 1.5) { arm = part == 3 ? 0.95 : 0.62; }
				// At rest a hand points something out now and then.
				arm += (1.0 - walking) * (part == 4 ? 0.7 * smoothstep(0.55, 0.9, sin(clock * 0.9 + timing.z * 40.0)) : 0.0);
				v = swung(v, SHOULDER, arm);
				n = swung(n, 0.0, arm);
			}
			v.y += abs(cos(step_)) * 0.006 * walking;
			v.x += v.y * (since > 0.0 ? 0.30 : 0.05) * walking;
		}
		vec2 from = bent(way, u, pace.z);
		vec2 ahead = bent(way, min(u + 0.02, 1.02), pace.z) - bent(way, max(u - 0.02, -0.02), pace.z);
		float turn = atan(ahead.y * heading, ahead.x * heading);
		// People who wait look around, carts stay as they stopped.
		if (walking < 0.5 && role < 2.5) {
			turn += sin(clock * 0.5 + timing.z * 31.0) * 0.9;
		}
		float c = cos(turn);
		float s = sin(turn);
		vec3 at = vec3(v.x * c - v.z * s, v.y, v.x * s + v.z * c);
		NORMAL = normalize(mat3(VIEW_MATRIX) * vec3(n.x * c - n.z * s, n.y, n.x * s + n.z * c));
		at += MODEL_MATRIX[3].xyz + vec3(from.x, 0.0, from.y);
		tall = v.y;
		VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	}
	lamp = UV2.x > 5.5 && UV2.x < 6.5 ? 1.0 : 0.0;
}

vec3 linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void fragment() {
	// The same light balance as the soldiers, who stand beside them.
	vec3 tint = COLOR.rgb * mix(0.60, 0.92, smoothstep(0.0, 0.11, tall));
	ALBEDO = OUTPUT_IS_SRGB ? tint : linear(tint);
	EMISSION = ALBEDO * lamp;
	ROUGHNESS = 0.85;
}

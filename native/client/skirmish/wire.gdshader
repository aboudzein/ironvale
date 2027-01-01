shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
// One connection, drawn over the fog because both of its ends are known. The mesh
// is a ribbon: UV.x across, UV.y from the hacker to the target. Everything that
// moves follows the mission clock.
//
// While breaking in, pulses skip along the arc like a stone over water, and get as
// far as the break-in has. Once connected, one thin line stays, with pulses that
// run to the target, or back from it when something is being brought home. The
// trace starts at the target and creeps back along the line to its owner.
uniform vec2 origin;
uniform vec2 east;
uniform vec2 south;
uniform float rise;
uniform vec3 from;
uniform vec3 to;
uniform float lift;
uniform float clock;
// 0 breaking in, 1 connected, 2 left, 3 cut off, and since when.
uniform int phase = 0;
uniform float since = -100.0;
// How far the break-in and the trace are, when that was, and how fast they move.
uniform vec2 work;
uniform vec2 trace;
uniform float stamp;
uniform bool homeward = false;
uniform vec3 tint : source_color = vec3(0.45, 0.90, 1.0);
uniform vec3 cargo : source_color = vec3(0.85, 1.0, 1.0);
uniform vec3 alarm : source_color = vec3(1.0, 0.22, 0.13);

const float HOP = 0.52;
const float EDGE = 9.0;
varying float across;
varying float gone;
varying flat float reach;
varying flat float bold;

float chance(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

vec2 place(float u, float hops) {
	vec3 at = mix(from, to, u);
	at.y += lift * 4.0 * u * (1.0 - u);
	if (phase == 0) {
		// Nearly a point where it lands, but round enough for the ribbon to follow.
		float bounce = sin(u * hops * PI);
		at.y += 0.19 * (sqrt(bounce * bounce + 0.03) - 0.17);
	}
	float age = clock - since;
	if (phase == 3) {
		// It comes apart, and the pieces drop.
		float piece = floor(u * hops * 1.5);
		at.y -= age * age * (1.2 + 1.8 * chance(piece));
		at.x += (chance(piece + 7.0) - 0.5) * age * 0.5;
	}
	return origin + east * at.x + south * at.z - vec2(0.0, rise * at.y);
}

void vertex() {
	reach = length(to.xz - from.xz);
	float hops = max(3.0, floor(reach / HOP + 0.5));
	float u = UV.y;
	float near = 0.15 / hops;
	vec2 at = place(u, hops);
	vec2 way = place(min(u + near, 1.0), hops) - place(max(u - near, 0.0), hops);
	way = normalize(way + vec2(0.0001, 0.0));
	bold = clamp(sqrt(rise / 76.0), 0.62, 1.7);
	across = (UV.x * 2.0 - 1.0) * EDGE;
	gone = u;
	VERTEX = at + vec2(-way.y, way.x) * across * bold;
}

void fragment() {
	float age = clock - since;
	float d = abs(across);
	float s = gone * reach;
	float hops = max(3.0, floor(reach / HOP + 0.5));
	vec3 light = vec3(0.0);
	float solid = 0.0;
	float ends = smoothstep(0.0, 0.12, s) * smoothstep(0.0, 0.10, reach - s);
	if (phase == 0) {
		float done = clamp(work.x + work.y * (clock - stamp), 0.0, 1.0);
		// Where the next hops will land.
		float cell = gone * hops;
		float landing = (0.5 - abs(fract(cell) - 0.5)) * reach / hops * rise * 1.3 / bold;
		float mark = smoothstep(3.1, 1.7, length(vec2(landing, d)));
		float walked = step(gone, done);
		solid = smoothstep(4.6, 2.4, length(vec2(landing, d))) * 0.55;
		light = tint * mark * (walked > 0.5 ? 0.95 : 0.50);
		solid = max(solid, mark * 0.6);
		// Each pulse covers most of one hop. Three are on the way at any time.
		float train = fract(cell / 4.0 - clock * 1.55);
		float body = smoothstep(0.70, 0.97, train) * smoothstep(1.0, 0.985, train) * walked;
		float core = smoothstep(2.0, 0.7, d) * body;
		light += (mix(tint, vec3(1.0), 0.45) * core * 1.1 + tint * exp(-d * d * 0.07) * body * 0.55);
		solid = max(solid, max(core * 0.8, smoothstep(5.5, 2.0, d) * body * 0.55));
		// The front feels its way forward.
		float front = exp(-pow((gone - done) * reach * 9.0, 2.0));
		float knock = 0.55 + 0.45 * sin(clock * 21.0);
		light += tint * front * exp(-d * d * 0.05) * knock * 0.9;
		solid = max(solid, front * smoothstep(5.0, 1.0, d) * 0.5);
	} else {
		float caught = clamp(trace.x + trace.y * (clock - stamp), 0.0, 1.0);
		float hot = smoothstep(-0.012, 0.012, gone - (1.0 - caught)) * step(0.001, caught);
		vec3 color = mix(tint, alarm, phase == 3 ? 1.0 : hot);
		float core = smoothstep(1.35, 0.45, d);
		float halo = exp(-d * d * 0.085);
		light = color * (core * 0.95 + halo * 0.20);
		solid = max(core * 0.85, smoothstep(4.2, 1.2, d) * 0.42);
		if (phase == 1) {
			// Pulses with a tail, a good stride apart.
			float way = homeward ? -1.0 : 1.0;
			float train = fract((s * way - clock * 3.1) / 2.3);
			float body = pow(smoothstep(0.55, 0.985, train), 2.0) * smoothstep(1.0, 0.985, train);
			vec3 load_ = mix(cargo, alarm * 1.2 + 0.25, hot * 0.6);
			light += load_ * body * (smoothstep(2.9, 0.9, d) * 0.9 + halo * 0.55);
			solid = max(solid, body * smoothstep(3.2, 1.0, d) * 0.9);
			// The head of the trace, and the moment the line came to life.
			float head = exp(-pow((gone - 1.0 + caught) * reach * 7.0, 2.0)) * step(0.004, caught);
			light += alarm * head * halo * (0.9 + 0.3 * sin(clock * 15.0));
			float wave = exp(-pow((gone - age * 2.6) * 7.0, 2.0)) * step(age, 0.9);
			light += vec3(0.9, 1.0, 1.0) * wave * halo;
			solid = max(solid, wave * smoothstep(5.0, 1.0, d) * 0.6);
		} else if (phase == 2) {
			// Pulled in from the far end.
			float left = 1.0 - smoothstep(0.0, 0.55, age);
			float stays = smoothstep(0.02, -0.02, gone - left);
			light *= stays;
			solid *= stays;
		} else {
			float piece = chance(floor(gone * hops * 1.5) + 3.0);
			float fade = clamp(1.0 - age / (0.35 + 0.5 * piece), 0.0, 1.0);
			float torn = smoothstep(0.0, 0.10, fract(gone * hops * 1.5)) * smoothstep(0.0, 0.10 + age, 1.0 - fract(gone * hops * 1.5));
			light = light * fade * torn * (1.0 + 1.5 * smoothstep(0.12, 0.0, age));
			solid *= fade * torn;
		}
	}
	COLOR = vec4(light * ends, clamp(solid * ends, 0.0, 1.0));
}

shader_type spatial;
render_mode unshaded, shadows_disabled;
// Every lit screen in an operations room, drawn in one go. COLOR.r says whose it
// is, in eighths: 0 is the wall of light and 1 to 4 are the desks. COLOR.g holds
// the wall's width over its height, in eighths.
//
// Nothing here reads TIME. The mission clock arrives with each building, so the
// room holds still while the game is paused and goes black without power.

uniform vec3 sea;
uniform vec3 land;
uniform vec3 pale;
uniform vec3 live;
uniform vec3 hot;
// Clock in seconds, hackers connected, power from 0 to 1.
instance uniform vec3 feed = vec3(0.0);

const vec2 TARGET[4] = { vec2(0.24, 0.34), vec2(0.77, 0.28), vec2(0.56, 0.50), vec2(0.12, 0.70) };
const vec2 HOME = vec2(0.50, 0.90);

vec3 linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

// Two coasts and a few islands. Above zero is land.
float relief(vec2 p) {
	return sin(p.x * 2.3 + 0.9) * 0.46 + sin(p.x * 4.9 - p.y * 3.3 + 1.4) * 0.34 + sin(p.y * 5.1 + p.x * 1.3 - 0.5) * 0.38
		+ sin(p.x * 10.7 + p.y * 7.9) * 0.13 + sin(p.y * 16.3 - p.x * 8.7) * 0.07 - 0.10;
}

float stroke(float distance_to, float width, float pixel) {
	return 1.0 - smoothstep(width, width + max(pixel, 0.006), distance_to);
}

vec3 map(vec2 uv, float wide, float clock, int hackers) {
	vec2 p = vec2(uv.x * wide, uv.y);
	float pixel = max(fwidth(p.x), fwidth(p.y));
	float busy = min(float(hackers), 1.0);
	float h = relief(p);
	float ground = smoothstep(0.0, 0.03 + pixel, h);
	vec3 soil = mix(land, live, busy);
	vec3 c = mix(sea * (1.0 + 0.5 * busy), soil * (0.62 + 0.38 * smoothstep(0.0, 0.7, h)), ground);
	c = mix(c, mix(pale, live * 1.5, busy), stroke(abs(h), 0.012, pixel * 2.5) * 0.75);
	// Meridians, and a slow sweep that looks for something to do.
	vec2 mesh = abs(fract(p * 4.0) - 0.5) * 0.25;
	c += soil * stroke(0.125 - max(mesh.x, mesh.y), 0.001, pixel) * 0.22;
	float trail = fract(uv.x - clock * 0.11);
	c += pale * pow(trail, 9.0) * mix(0.34, 0.16, busy);
	for (int i = 0; i < 9; i++) {
		// Radio traffic.
		vec2 at = vec2(hash(vec2(float(i), 1.7)) * wide, 0.12 + 0.76 * hash(vec2(float(i), 5.1)));
		float beat = 0.5 + 0.5 * sin(clock * (1.1 + hash(vec2(float(i), 9.0))) + float(i) * 2.4);
		c += pale * stroke(length(p - at), 0.016, pixel) * beat * (1.0 - busy * 0.6);
	}
	for (int i = 0; i < hackers && i < 4; i++) {
		// A running thread from the room to each place someone has broken into.
		vec2 from = vec2(HOME.x * wide, HOME.y);
		vec2 to = vec2(TARGET[i].x * wide, TARGET[i].y);
		vec2 way = to - from;
		float along = clamp(dot(p - from, way) / dot(way, way), 0.0, 1.0);
		float dash = 0.55 + 0.45 * sin((along * length(way) * 26.0) - clock * 9.0);
		c = mix(c, hot, stroke(length(p - from - way * along), 0.010, pixel) * dash);
		float far = length(p - to);
		float wave = fract(clock * 0.55 + float(i) * 0.29);
		c = mix(c, hot, stroke(abs(far - 0.05 - wave * 0.15), 0.011, pixel) * (1.0 - wave));
		c = mix(c, hot, stroke(abs(far - 0.085), 0.013, pixel));
		c = mix(c, vec3(1.0, 0.97, 0.88), stroke(far, 0.034, pixel));
	}
	return c;
}

vec3 desk(vec2 uv, float seat, float clock, bool connected) {
	float pixel = max(fwidth(uv.x), fwidth(uv.y));
	float crisp = 1.0 - smoothstep(0.06, 0.20, pixel);
	vec3 c;
	if (connected) {
		// Inside: the traffic of the building they are in.
		float column = floor(uv.x * 9.0);
		float tall = 0.25 + 0.65 * hash(vec2(column + seat * 7.0, floor(clock * 7.0 + column * 0.31)));
		float bar = step(1.0 - tall, uv.y) * step(0.18, fract(uv.x * 9.0));
		c = live * 0.55 + mix(0.42, bar, crisp) * mix(live, hot, 0.45);
	} else {
		float row = floor(uv.y * 6.0 + floor(clock * 1.6 + seat * 0.4));
		float text = step(uv.x, 0.25 + 0.65 * hash(vec2(row, seat))) * step(0.34, fract(uv.y * 6.0));
		c = land * 0.75 + pale * mix(0.36, text, crisp) * 0.72;
	}
	vec2 rim = min(uv, 1.0 - uv);
	return c * (0.55 + 0.45 * smoothstep(0.0, 0.08, min(rim.x, rim.y)));
}

void fragment() {
	float seat = floor(COLOR.r * 8.0 + 0.5);
	int hackers = int(feed.y + 0.5);
	vec3 c;
	if (seat < 0.5) {
		float wide = COLOR.g * 8.0;
		c = map(UV, wide, feed.x, hackers);
		// The wall is built from tiles.
		vec2 tile = UV * vec2(round(wide * 2.0), 2.0);
		vec2 joint = (0.5 - abs(fract(tile) - 0.5)) / vec2(round(wide * 2.0), 2.0) * vec2(wide, 1.0);
		c *= 0.60 + 0.40 * smoothstep(0.002, 0.010, min(joint.x, joint.y));
	} else {
		c = desk(UV, seat, feed.x, int(seat) <= hackers);
	}
	c = mix(vec3(0.030, 0.036, 0.044), c, feed.z);
	c = clamp(c, vec3(0.0), vec3(1.0));
	ALBEDO = OUTPUT_IS_SRGB ? c : linear(c);
}

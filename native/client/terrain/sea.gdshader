shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_schlick_ggx;

// The sea, its lakes and the ocean around the map, for maps that have a coastline.
// Older maps keep lake.gdshader. Opaque and in the depth buffer, so that whatever is
// below the surface is hidden by it.
//
// Everything follows from the distance to the shore and from the kind of shore: pale
// shallows and rollers over sand, deep water and white breakers under rock, and a
// swell that grows with the open water around it. Out at sea most of this is skipped,
// which is where a full screen of water is.
#include "strata.gdshaderinc"

uniform vec2 cells;
uniform float padding;
uniform vec2 region;
// Metres from the shore, skyline, depth of lakes, sand. One texel for each corner of the land.
uniform sampler2D soundings : filter_linear, repeat_disable;
// Metres from the shore, openness, sand, closeness of a deposit, in cells three times as large.
uniform sampler2D chart_map : filter_linear, repeat_disable;
uniform vec2 chart_size;
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;
varying vec2 point;

vec2 chart(vec2 p) {
	return (p / region * cells + padding + 0.5) / (cells + 2.0 * padding + 1.0);
}

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 at = chart(point);
	vec4 near = texture(soundings, at);
	vec2 corner = at * (cells + 2.0 * padding + 1.0) - 0.5;
	vec4 wide_at = texture(chart_map, (corner / 3.0 + 0.5) / chart_size);
	float lake = near.b;
	float away = mix(near.r, wide_at.r, smoothstep(2.0, 2.8, near.r));
	// The charts end a little way off the map. From there the sea only gets deeper.
	vec2 past = max(max(-point, point - region) - padding * region / cells, 0.0);
	away += length(past) * 1.6;
	float open = smoothstep(0.22, 0.72, wide_at.g);
	float sand = smoothstep(0.25, 0.75, mix(near.a, wide_at.b, smoothstep(0.8, 2.7, near.r)));
	float pond = step(0.001, lake) * step(near.r, 0.0);
	away = mix(away, lake * 2.2, pond);
	sand *= 1.0 - pond;
	lake += 2.0 * smoothstep(0.60, 1.45, lake);

	vec4 broad = texture(macro, point * 0.021 + vec2(TIME * 0.0011, 0.0));
	vec4 bank = texture(macro, point.yx * 0.057 + 0.4);
	vec3 a = texture(ripples, point * 0.115 + vec2(TIME * 0.007, TIME * 0.012)).rgb;
	vec3 b = texture(ripples, point.yx * vec2(0.31, 0.27) + vec2(-TIME * 0.016, TIME * 0.011)).rgb;
	vec3 c = texture(ripples, point * 0.83 + vec2(TIME * 0.021, -TIME * 0.032)).rgb;

	// A beach falls away slowly, over bars of sand. Rock goes straight down.
	float shelf = 0.012 + 0.055 * away + 0.030 * away * away;
	shelf += 0.05 * pow(max(away - 2.5, 0.0), 2.0);
	shelf *= 0.72 + 0.62 * bank.r * smoothstep(0.3, 2.0, away);
	float drop = 0.55 + 0.85 * away;
	float deep = mix(mix(drop, shelf, sand), max(lake, 0.0), pond);

	// Wind lanes, and a long swell where the water is open.
	float wind = mix(0.35, 1.20, smoothstep(0.34, 0.64, broad.g)) * mix(0.40, 1.0, smoothstep(0.04, 0.6, deep)) * mix(0.55, 1.0, open);
	vec2 slope = ((a.xy - 0.5) * 0.55 + (b.yx - 0.5) * 0.7 + (c.xy - 0.5) * 0.55) * wind;
	vec2 heading = vec2(-0.86, 0.51);
	float roll = dot(point, heading) * 1.9 - TIME * 0.62 + broad.r * 7.0 + bank.g * 2.2;
	// From far up the swell would turn into stripes, and the sun into glare.
	float height = smoothstep(0.018, 0.060, fwidth(point.x) + fwidth(point.y));
	slope += heading * cos(roll) * 0.34 * open * smoothstep(1.5, 7.0, away) * (1.0 - 0.72 * height);
	vec3 n = normalize(vec3(-slope.x * 0.26, 1.0, -slope.y * 0.26));

	vec3 eye = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec3 ray = reflect(-eye, n);
	ray.y = max(ray.y, 0.08);

	vec3 body = mix(vec3(0.008, 0.052, 0.078), vec3(0.014, 0.088, 0.108), broad.b * 0.7 + bank.b * 0.3);
	vec3 water = body;
	vec3 through = exp(-deep * vec3(3.3, 0.92, 0.84));
	if (deep < 2.6) {
		through *= 1.0 - smoothstep(1.5, 2.6, deep);
		vec2 bed_at = point - n.xz * deep * 0.9 - eye.xz * deep * 0.35;
		vec2 dx = dFdx(point);
		vec2 dy = dFdy(point);
		vec3 stones = textureGrad(surface, vec3(bed_at * 0.86, 3.0), dx * 0.86, dy * 0.86).rgb;
		stones = mix(stones, vec3(0.30, 0.27, 0.19) * (0.7 + 0.6 * broad.r), smoothstep(0.10, 0.55, deep) * 0.6);
		vec4 grains = textureGrad(macro, bed_at * 0.61, dx * 0.61, dy * 0.61);
		vec3 bar = mix(vec3(0.52, 0.46, 0.35), vec3(0.72, 0.655, 0.52), grains.g * 0.6 + bank.a * 0.4);
		// Meadows of weed lie on the sand further out.
		float weed = smoothstep(0.54, 0.72, bank.g * 0.60 + grains.r * 0.40) * smoothstep(0.10, 0.34, deep);
		bar = mix(bar, vec3(0.085, 0.115, 0.055), weed * 0.62);
		vec3 bed = mix(stones, bar, sand);
		float light_net = 1.0 - abs(b.b + a.b - 1.0) * 5.0;
		bed *= 0.80 + 0.26 * max(light_net, 0.0) * smoothstep(0.03, 0.20, deep);
		water = bed * through + body * (1.0 - through);
	}

	vec2 heaven = ray.xz / ray.y;
	float cloud = texture(macro, heaven * 0.10 + point * 0.012 + TIME * 0.0009).r;
	vec3 sky = mix(vec3(0.50, 0.62, 0.70), vec3(0.12, 0.27, 0.46), smoothstep(0.35, 0.95, ray.y));
	sky = mix(sky, vec3(0.78, 0.82, 0.84), smoothstep(0.46, 0.90, cloud) * 0.55);
	float hit = 0.0;
	if (away < 3.7) {
		// Cliffs and trees stand in the water upside down.
		for (int i = 1; i <= 8; i++) {
			float t = float(i * i) * 0.055 + 0.02;
			float land = textureLod(soundings, chart(point + ray.xz * t), 0.0).g;
			hit = max(hit, smoothstep(-0.02, 0.16, land - t * ray.y - 0.05) * smoothstep(0.0, 0.05, land));
		}
	}
	vec3 mirror = mix(sky, mix(vec3(0.022, 0.038, 0.024), vec3(0.090, 0.092, 0.084), broad.a * 0.7), hit);
	float facing_eye = clamp(dot(n, eye), 0.0, 1.0);
	float gloss = clamp(0.25 + 1.5 * pow(1.0 - facing_eye, 3.0), 0.0, 0.85) * smoothstep(0.0, 0.16, deep);
	gloss *= mix(1.0, 0.62, sand * (1.0 - smoothstep(0.2, 1.0, deep)));
	water *= mix(1.0, 0.55, hit * smoothstep(0.05, 0.3, deep));

	// Foam. `lace` is its texture: threads and holes that drift with the ripples.
	float foam = 0.0;
	float cells_of_foam = texture(macro, point * 1.9 + slope * 0.10 + TIME * vec2(0.006, -0.004)).b;
	float lace = (c.b * 0.55 + b.b * 0.45) * 0.62 + cells_of_foam * 0.38;
	float lap = deep + (a.b - 0.5) * 0.05 + sin(TIME * 0.8 + broad.r * 30.0) * 0.007;
	foam = pond * (1.0 - smoothstep(0.085, 0.125, lap)) * smoothstep(0.42, 0.62, lace) * 0.5;
	if (away < 3.2 && pond < 0.5) {
		float wobble = (bank.r - 0.5) * 1.1 + (a.b - 0.5) * 0.35;
		float strength = mix(0.30, 1.0, open);
		// Rollers come in over the sand in broken lines, steep in front and torn behind.
		float train = (away + wobble) * 1.05 + TIME * 0.20;
		float part = fract(train);
		float piece = texture(macro, point * 0.17 + floor(train) * vec2(0.37, 0.61)).g;
		float crest = smoothstep(0.0, 0.05, part) * (1.0 - smoothstep(0.05, 0.46, part));
		crest *= smoothstep(0.44, 0.56, piece + 0.10 * open) * smoothstep(3.0, 1.7, away) * smoothstep(0.18, 0.5, away);
		foam = max(foam, sand * strength * crest * smoothstep(0.34, 0.60, lace + 0.30 * (1.0 - part * 1.6)));
		// The last of every wave runs up the sand and slides back.
		float run = away - 0.20 - 0.09 * sin(TIME * 1.25 + bank.g * 24.0) + (c.b - 0.5) * 0.10;
		foam = max(foam, sand * (1.0 - smoothstep(0.0, 0.16, abs(run))) * smoothstep(0.30, 0.52, lace) * 0.85);
		foam = max(foam, sand * smoothstep(0.55, 0.15, away) * smoothstep(0.50, 0.66, lace) * 0.5);
		// Under a cliff the swell bursts and leaves a white skirt that breathes.
		float burst = 0.5 + 0.5 * sin(TIME * 1.1 + bank.g * 30.0 + broad.a * 17.0);
		float skirt = 0.16 + (0.26 + 0.42 * burst * open) * smoothstep(0.30, 0.68, bank.b + (a.b - 0.5) * 0.5);
		float torn = smoothstep(skirt, skirt * 0.10, away) * 0.92 + 0.55 * smoothstep(skirt * 2.3, skirt * 0.8, away) * smoothstep(0.50, 0.62, lace);
		foam = max(foam, (1.0 - sand) * mix(0.45, 1.0, open) * clamp(torn, 0.0, 1.0) * smoothstep(0.36, 0.56, lace + 0.16 * clamp(1.0 - away * 3.0, 0.0, 1.0)));
	}
	// A few whitecaps where the wind has room.
	foam = max(foam, open * smoothstep(5.0, 9.0, away) * smoothstep(0.66, 0.74, a.b * 0.5 + c.b * 0.5) * smoothstep(0.55, 0.72, broad.g) * smoothstep(0.40, 0.58, cells_of_foam) * 0.55);
	// Gas rises over a deposit, and oil with it. The water boils pale inside a dark slick.
	if (wide_at.a > 0.0) {
		float seep = wide_at.a + (bank.r - 0.5) * 0.25 + (b.b - 0.5) * 0.20;
		float boil = smoothstep(0.50, 0.95, seep);
		float slick = smoothstep(0.10, 0.45, seep);
		vec3 film = 0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + broad.r * 20.0 + lace * 9.0 + seep * 11.0);
		mirror = mix(mirror, film * vec3(0.62, 0.50, 0.58), slick * (1.0 - boil) * 0.55);
		water = mix(water, vec3(0.006, 0.010, 0.014), slick * 0.55);
		water = mix(water, vec3(0.20, 0.42, 0.42), boil * 0.55);
		float bubbles = texture(ripples, point * 2.3 + vec2(0.0, TIME * 0.05)).b * 0.5 + texture(macro, point * 3.7 - TIME * vec2(0.021, 0.013)).b * 0.5;
		foam = max(foam, boil * smoothstep(0.50, 0.60, bubbles) * 0.9);
	}

	ALBEDO = mix(water * (1.0 - gloss * 0.5), vec3(0.74, 0.79, 0.78), foam * 0.86);
	EMISSION = mirror * gloss * (1.0 - foam * 0.8);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = mix(mix(0.16, 0.42, height), 0.7, foam);
	SPECULAR = mix(0.26, 0.07, height);
}

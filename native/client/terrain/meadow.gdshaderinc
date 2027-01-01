// The ground of every map. meadow.gdshader draws it as it is. strand.gdshader defines
// STRAND first and adds what a coast needs, from the cover's alpha: sand, and rock that is
// black where the sea reaches it.
//
// Turf, trodden soil, shingle and exposed granite blended by their own relief,
// so grass creeps between pebbles instead of fading through them.
#include "strata.gdshaderinc"
#include "burns.gdshaderinc"

// Tracks, soil and shingle at every corner of the land's grid.
uniform sampler2D cover : filter_nearest, repeat_disable;
uniform vec2 cell = vec2(1.0);
uniform vec2 margin = vec2(0.0);
varying vec3 ground;
varying vec3 up;

void vertex() {
	ground = VERTEX;
	up = NORMAL;
}

// Blend a cell's corners over its two triangles. Level ground is drawn in large
// pieces, and this keeps the look of a mesh with every corner in it.
#ifdef STRAND
#define WORN vec4
#define OF(c) (c)
#else
#define WORN vec3
#define OF(c) (c).rgb
#endif
WORN sown(vec2 at) {
	vec2 place = at / cell + margin;
	vec2 corner = clamp(floor(place), vec2(0.0), vec2(textureSize(cover, 0)) - 2.0);
	vec2 part = place - corner;
	ivec2 k = ivec2(corner);
	WORN right = OF(texelFetch(cover, k + ivec2(1, 0), 0));
	WORN below = OF(texelFetch(cover, k + ivec2(0, 1), 0));
	if (part.x + part.y < 1.0) {
		WORN near = OF(texelFetch(cover, k, 0));
		return near + (right - near) * part.x + (below - near) * part.y;
	}
	WORN far = OF(texelFetch(cover, k + ivec2(1, 1), 0));
	return far + (below - far) * (1.0 - part.x) + (right - far) * (1.0 - part.y);
}

float over(float amount, float top, float under) {
	return smoothstep(0.36, 0.64, amount + (top - under) * 0.34 * (1.0 - abs(amount * 2.0 - 1.0)));
}

void fragment() {
	vec2 p = ground.xz;
	vec3 n = normalize(up);
	WORN worn = sown(p);
#ifdef STRAND
	float sandy = clamp(worn.a * 2.0 - 1.01, 0.0, 1.0);
	float craggy = clamp(0.99 - worn.a * 2.0, 0.0, 1.0);
#endif
	vec4 wide = texture(macro, p * 0.0231);
	vec4 mid = texture(macro, p.yx * 0.113 + 0.31);
	vec4 near = texture(macro, p * 0.61);
	float rough = (mid.b - 0.5) * 0.55 + (near.b - 0.5) * 0.45;

	// Two rotated scales hide the repeat at the strategic zoom.
	vec2 turned = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p;
	float pick = smoothstep(0.38, 0.62, mid.r + (near.g - 0.5) * 0.3);
	vec4 turf = mix(texture(surface, vec3(p * 0.61, 0.0)), texture(surface, vec3(turned * 0.47, 0.0)), pick);
	vec3 turf_bump = mix(texture(bumps, vec3(p * 0.61, 0.0)).xyz, texture(bumps, vec3(turned * 0.47, 0.0)).xyz, pick);
	float dry = smoothstep(0.45, 0.78, wide.g * 0.62 + mid.g * 0.38 + rough * 0.24);
	float lush = smoothstep(0.50, 0.80, wide.r * 0.55 + mid.a * 0.45 - rough * 0.20);
	vec3 texture_tone = turf.rgb;
	turf.rgb *= mix(vec3(1.0), vec3(1.24, 1.08, 1.10), dry);
	turf.rgb *= mix(vec3(1.0), vec3(0.66, 0.80, 0.70), lush);
	turf.rgb *= 0.92 + 0.16 * near.g + (mid.b - 0.5) * 0.24;

	// Hold single blades close to the sward's average so buildings and units
	// stay the sharpest things on the field. Broad patches carry the variety.
	vec3 sward = textureLod(surface, vec3(p * 0.61, 0.0), 6.5).rgb * (turf.rgb / max(texture_tone, vec3(0.004)));
	turf.rgb = mix(turf.rgb, sward, 0.52);
	turf.rgb = mix(vec3(dot(turf.rgb, vec3(0.30, 0.59, 0.11))), turf.rgb, 0.80);

	vec4 soil = texture(surface, vec3(turned * 0.52, 1.0));
	vec3 soil_bump = texture(bumps, vec3(turned * 0.52, 1.0)).xyz;
	soil.rgb *= 0.74 + 0.52 * mid.g;

	// An old service trail: soft paired ruts that fade out where turf recovers.
	float track = worn.r + rough * 0.34;
	float rut = 1.0 - smoothstep(0.02, 0.27, abs(track - 0.69));
	float use = smoothstep(0.32, 0.64, mid.g * 0.5 + wide.b * 0.3 + near.r * 0.2);
	float wear = smoothstep(0.24, 0.80, track) * (0.20 + 0.22 * use) + rut * (0.12 + 0.34 * use);
	wear *= smoothstep(0.02, 0.22, worn.r);
	// Sparse scuffs of exposed earth keep the open meadow from reading as lawn.
	wear = max(wear, smoothstep(0.66, 0.88, mid.g * 0.55 + near.r * 0.25 + wide.b * 0.28) * 0.52);
	float litter = smoothstep(0.26, 1.02, worn.g + rough * 1.5 + (near.r - 0.5) * 0.5) * (1.0 - smoothstep(0.02, 0.16, ground.y));
	float bare = over(clamp(max(wear, litter * 0.90), 0.0, 1.0), soil.a, turf.a);
	soil.rgb = mix(soil.rgb, soil.rgb * vec3(0.60, 0.55, 0.50), litter * (1.0 - rut));
	soil.rgb *= 1.0 - rut * 0.08;
	vec3 shade = mix(turf.rgb, soil.rgb, bare);
	vec3 bump = mix(turf_bump, soil_bump, bare);
	float relief = mix(turf.a, soil.a, bare);

	// Shingle beach, soaked dark where the lake laps it.
	vec4 pebbles = texture(surface, vec3(p * 0.86, 3.0));
	vec3 pebble_bump = texture(bumps, vec3(p * 0.86, 3.0)).xyz;
	float beach = over(clamp(smoothstep(0.22, 0.80, worn.b + rough * 0.62), 0.0, 1.0), pebbles.a, relief);
	shade = mix(shade, pebbles.rgb * (0.80 + 0.30 * mid.g), beach);
	bump = mix(bump, pebble_bump, beach);
	float damp = smoothstep(0.62, 0.98, worn.b + rough * 0.18) * (1.0 - smoothstep(0.02, 0.10, ground.y));
	shade *= mix(1.0, 0.46, damp);
#ifdef STRAND
	// Pale sand, blown into the grass behind it and packed dark where the last wave was.
	float strand = sandy + rough * 0.26 * smoothstep(0.0, 0.25, sandy) * (1.0 - smoothstep(0.7, 0.95, sandy));
	float dune = over(smoothstep(0.16, 0.52, strand), 0.5 + 0.5 * near.r, relief);
	vec3 sand = mix(vec3(0.50, 0.435, 0.325), vec3(0.64, 0.575, 0.450), mid.g * 0.6 + wide.r * 0.4);
	sand *= 0.90 + 0.20 * near.g;
	// Wind ripples on the dry part, shells and weed along the line of the last tide.
	float ripple = sin((p.x * 0.8 + p.y) * 46.0 + near.b * 9.0 + mid.b * 14.0);
	float loose = 1.0 - smoothstep(0.66, 0.84, strand);
	float fleck = smoothstep(0.70, 0.80, texture(macro, p * 2.3).b);
	sand = mix(sand, vec3(0.86, 0.82, 0.74), fleck * 0.35);
	float tide = 1.0 - smoothstep(0.0, 0.050, abs(strand - 0.79 - (wide.g - 0.5) * 0.10));
	sand = mix(sand, vec3(0.20, 0.165, 0.10), tide * smoothstep(0.50, 0.62, texture(macro, p * 1.35).g) * smoothstep(0.42, 0.60, wide.b * 0.4 + mid.r * 0.6) * 0.6);
	float soaked = smoothstep(0.84, 0.95, strand + (mid.b - 0.5) * 0.06);
	sand *= mix(vec3(1.0), vec3(0.60, 0.585, 0.57), soaked);
	shade = mix(shade, sand, dune);
	bump = mix(bump, vec3(0.5 + ripple * 0.10 * loose, 0.5 + ripple * 0.12 * loose, 0.55 + 0.05 * ripple * loose), dune);
	damp = max(damp, soaked * dune * 0.8);
#endif

	vec3 tilt = vec3(bump.x * 2.0 - 1.0, 0.0, bump.y * 2.0 - 1.0);
	float cavity = bump.z;
	// Low swells in the light, without moving the playable plane.
	vec2 e = vec2(0.9, 0.0);
	vec2 swell = vec2(texture(macro, (p - e.xy) * 0.047).a - texture(macro, (p + e.xy) * 0.047).a,
		texture(macro, (p - e.yx) * 0.047).a - texture(macro, (p + e.yx) * 0.047).a);

	float steep = 1.0 - n.y;
#ifdef STRAND
	// A cliff is one step of the grid, so its corners know nothing of its face.
	vec3 facet = normalize(cross(dFdx(ground), dFdy(ground)));
	facet *= sign(dot(facet, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz));
	float wall = smoothstep(0.35, 0.75, 1.0 - abs(facet.y)) * smoothstep(0.04, 0.25, craggy);
	n = normalize(mix(n, facet, wall * 0.85));
	steep = max(steep, wall);
#endif
	vec3 rock_tilt;
	float rock_cavity;
	vec4 stone = granite(ground, n, 0.43, rock_tilt, rock_cavity);
	vec2 beds = bedding(ground, mid.a);
	stone.rgb *= mix(vec3(0.66, 0.67, 0.70), vec3(1.16, 1.10, 1.00), beds.x);
	stone.rgb *= 1.0 - beds.y * 0.16 * smoothstep(0.05, 0.3, steep);
	stone.rgb *= 0.78 + 0.44 * wide.g;
	float crag = smoothstep(0.015, 0.16, ground.y + rough * 0.10) * smoothstep(0.05, 0.19, steep + rough * 0.16 + ground.y * 0.035);
#ifdef STRAND
	crag = max(crag, wall);
#endif
	crag = over(crag, stone.a, relief);
	// Screes and gullies collect gravel; ledges and summits hold alpine turf.
	shade = mix(shade, stone.rgb, crag);
	cavity = mix(cavity, rock_cavity, crag);
	float high = smoothstep(0.0, 0.10, ground.y);
	shade = mix(shade, shade * vec3(0.78, 0.86, 0.80), high * (1.0 - crag));

#ifdef STRAND
	// Weed and wet stone up to the height of the spray.
	float foot = smoothstep(0.25, 0.75, craggy) * (1.0 - smoothstep(0.0, 0.40, ground.y + rough * 0.34));
	shade *= mix(vec3(1.0), vec3(0.24, 0.235, 0.20), foot * max(crag, step(ground.y, -0.02)));
	damp = max(damp, foot * crag * 0.7);
#endif
	float glaze;
	shade = scorched(shade, p, rough, near.g, macro, glaze);
	damp = max(damp, glaze);
	vec3 bent = n + mix(tilt * 0.62, rock_tilt * 0.95, crag);
	bent.xz += swell * 0.50 * (1.0 - crag);
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(bent), 0.0)).xyz);
	ALBEDO = shade * mix(0.62, 1.18, cavity);
	ROUGHNESS = mix(0.95, 0.38, damp);
	SPECULAR = mix(0.12, 0.45, damp);
}

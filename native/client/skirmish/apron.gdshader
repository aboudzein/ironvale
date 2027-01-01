shader_type spatial;
render_mode depth_draw_never, cull_disabled, diffuse_lambert, specular_disabled;
// Poured concrete under a base. The mask holds one smooth field: 1 under a
// building, falling to 0 past its edge. Neighbouring fields add up, so lots
// that stand close join into a single yard with straight, shared slabs.
//   r  paved ground    g  traffic in front of working doors    b  wear
//   a  how much of it is the Union's
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 extent = vec2(1.0);
uniform float turn = -0.47;
uniform bool cinder = false;
#include "res://client/terrain/burns.gdshaderinc"
const float SLAB = 0.58;
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float chance(vec2 cell) {
	return fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec4 yard = texture(mask, at / extent);
	// Both sides' slabs can span the same ground. Each only draws its own.
	if ((yard.a > 0.5) != cinder) {
		discard;
	}
	float broad = texture(grain, at * 0.13).r;
	float rough = texture(grain, at * 0.62 + 0.3).r;
	float fine = texture(grain, at * 1.9).g;
	float speck = texture(grain, at * 5.7 + 0.11).r;
	// Close gaps too small to be anything but a leftover scrap of lawn. Along a
	// straight edge the surroundings average out to the same value.
	vec2 near = vec2(0.46) / extent;
	float around = texture(mask, at / extent + vec2(near.x, 0.0)).r + texture(mask, at / extent - vec2(near.x, 0.0)).r
		+ texture(mask, at / extent + vec2(0.0, near.y)).r + texture(mask, at / extent - vec2(0.0, near.y)).r;
	float field = max(yard.r, around * 0.25);
	float ragged = field + (rough - 0.5) * 0.09 + (fine - 0.5) * 0.05;
	float slab = smoothstep(0.455, 0.485, ragged);

	// Work in the buildings' own frame so every joint runs along a wall.
	float c = cos(turn);
	float s = sin(turn);
	vec2 q = vec2(c * at.x - s * at.y, s * at.x + c * at.y);
	vec2 cell = q / SLAB;
	vec2 id = floor(cell);
	vec2 rim = 0.5 - abs(fract(cell) - 0.5);
	float aa = max(fwidth(cell.x), fwidth(cell.y));
	float joint = 1.0 - smoothstep(0.010, 0.010 + aa * 1.4, min(rim.x, rim.y));
	joint *= 1.0 - smoothstep(0.10, 0.30, aa);
	float pick = chance(id);
	float crack = abs(texture(grain, at * 0.47 + pick).r - 0.5) + (fine - 0.5) * 0.04;
	crack = (1.0 - smoothstep(0.003, 0.014, crack)) * step(0.72, chance(id + 7.0));

	vec3 pour = cinder ? vec3(0.088, 0.078, 0.074) : vec3(0.342, 0.340, 0.326);
	pour *= 0.90 + 0.20 * pick;
	pour *= 0.80 + 0.26 * broad + 0.16 * rough;
	pour *= 0.94 + 0.12 * speck;
	// Oil, tread marks and standing dirt gather where vehicles turn.
	float tread = abs(fract(q.x * 3.1 + (broad - 0.5) * 0.35) - 0.5) * 2.0;
	float lane = smoothstep(0.58, 0.86, tread) * yard.g;
	float stain = smoothstep(0.50, 0.78, rough * 0.65 + broad * 0.35 + yard.b * 0.22);
	pour *= 1.0 - 0.26 * lane;
	pour *= 1.0 - 0.34 * stain * (0.35 + 0.65 * yard.g);
	pour *= 1.0 - 0.42 * joint - 0.30 * crack;
	// Moss and dust creep back in from the edge.
	float weather = 1.0 - smoothstep(0.50, 0.80, field + (rough - 0.5) * 0.3);
	pour = mix(pour, pour * (cinder ? vec3(0.80, 0.68, 0.62) : vec3(0.84, 0.86, 0.70)), weather * 0.75);

	// A cast kerb follows the outline of the whole yard, with painted marks inside it.
	float width = max(fwidth(field), 0.0005);
	float kerb = smoothstep(0.478, 0.478 + width, field) * (1.0 - smoothstep(0.520, 0.520 + width, field));
	pour = mix(pour, cinder ? vec3(0.165, 0.146, 0.136) : vec3(0.455, 0.448, 0.415), kerb * (0.55 + 0.3 * fine));
	float line = 1.0 - smoothstep(0.011, 0.011 + width, abs(field - 0.625));
	float dashes = smoothstep(0.30, 0.36, abs(fract((q.x + q.y) * 0.95) - 0.5) * 2.0);
	float worn = smoothstep(0.34, 0.52, rough * 0.55 + fine * 0.45);
	float paint = line * dashes * worn * smoothstep(0.12, 0.40, yard.g);
	pour = mix(pour, cinder ? vec3(0.40, 0.045, 0.028) : vec3(0.66, 0.50, 0.19), paint * 0.86);

	// Trodden soil around the pour fades into the meadow.
	float soil = smoothstep(0.10, 0.44, field + (rough - 0.5) * 0.34 + (fine - 0.5) * 0.18);
	vec3 earth = cinder ? vec3(0.066, 0.056, 0.052) : vec3(0.205, 0.165, 0.105);
	earth *= 0.72 + 0.56 * fine;
	float glaze;
	ALBEDO = scorched(mix(earth, pour, slab), at, rough - 0.5, fine, grain, glaze);
	ALPHA = max(slab * 0.985, soil * (0.34 + 0.36 * fine));
	ROUGHNESS = mix(0.96, 0.45, glaze);
}

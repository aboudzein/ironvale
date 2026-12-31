shader_type spatial;
render_mode depth_draw_never, cull_disabled, diffuse_lambert, specular_disabled;
// Ash, slag veins and a painted perimeter around the rival's visible sites.
// Each lot is x, z, radius and presence. An unseen lot has no presence, so the
// ground never outlines a building the player has not scouted.

const int LOTS = 4;
uniform vec4 lots[LOTS];
uniform float alert = 0.0;
uniform float pulse = 0.0;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float join(float a, float b) {
	float h = clamp(0.5 + 0.5 * (b - a) / 0.55, 0.0, 1.0);
	return mix(b, a, h) - 0.55 * h * (1.0 - h);
}

void fragment() {
	float reach = 9.0;
	float near = 9.0;
	for (int i = 0; i < LOTS; i++) {
		if (lots[i].w <= 0.0) {
			continue;
		}
		float d = length(at - lots[i].xy) - lots[i].z;
		near = min(near, d);
		reach = join(reach, d);
		for (int j = i + 1; j < LOTS; j++) {
			// Haul roads join neighboring sites once both are in sight.
			vec2 span = lots[j].xy - lots[i].xy;
			float len = length(span);
			if (lots[j].w <= 0.0 || len > 5.0) {
				continue;
			}
			float along = clamp(dot(at - lots[i].xy, span) / (len * len), 0.0, 1.0);
			reach = join(reach, length(at - lots[i].xy - span * along) - 0.22);
		}
	}
	float broad = texture(grain, at * 0.17).r;
	float fine = texture(grain, at * 1.35).g;
	float rough = texture(grain, at * 0.62 + 0.3).r;
	float edge = reach + (broad - 0.5) * 0.75 + (rough - 0.5) * 0.45;
	float ash = 1.0 - smoothstep(0.08, 0.74, edge + (fine - 0.5) * 0.3);
	vec3 tone = mix(vec3(0.030, 0.026, 0.025), vec3(0.115, 0.098, 0.090), fine * 0.6 + rough * 0.4);
	// Thin veins still burn close to the walls.
	float vein = abs(texture(grain, at * 0.43 + 0.17).r - 0.5) + (fine - 0.5) * 0.05;
	float hot = (1.0 - smoothstep(0.004, 0.030, vein)) * (1.0 - smoothstep(-0.05, 0.42, near));
	// Hazard paint follows the outline of the whole base.
	float width = max(fwidth(reach), 0.001);
	float line = 1.0 - smoothstep(0.026, 0.026 + width * 1.5, abs(reach - 0.36));
	float hatch = smoothstep(0.42, 0.58, abs(fract((at.x + at.y) * 1.9) - 0.5) * 2.0);
	float worn = smoothstep(0.30, 0.44, rough * 0.6 + fine * 0.4);
	float paint = line * hatch * worn;
	ALBEDO = mix(tone, vec3(0.36, 0.022, 0.014), paint);
	EMISSION = vec3(1.0, 0.24, 0.03) * hot * (0.32 + 0.55 * alert * (0.7 + 0.3 * pulse)) + vec3(0.30, 0.012, 0.006) * paint * (0.16 + 0.34 * alert * pulse);
	ALPHA = max(ash * 0.90, max(paint * 0.92, hot * ash));
	ROUGHNESS = 1.0;
}

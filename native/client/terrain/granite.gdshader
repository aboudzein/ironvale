shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Boulders share the ground's granite, projected in world space. Moss settles
// on level faces and splashed soil anchors every stone to the valley floor.
#include "strata.gdshaderinc"

uniform float gold = 0.0;
varying vec3 world;
varying vec3 face;
varying vec3 local;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	local = VERTEX;
}

void fragment() {
	vec3 n = normalize(face);
	vec3 tilt;
	float cavity;
	vec4 stone = granite(world, n, 0.71, tilt, cavity);
	vec4 mid = texture(macro, world.xz * 0.33 + world.y * 0.21);
	vec2 beds = bedding(world * 1.7, mid.a);
	vec3 shade = stone.rgb * mix(vec3(0.76, 0.77, 0.80), vec3(1.30, 1.25, 1.16), beds.x);
	shade *= 1.0 - beds.y * 0.20 * (1.0 - n.y * 0.8);
	shade *= COLOR.rgb;
	float moss = smoothstep(0.60, 0.88, n.y * 0.62 + mid.g * 0.52 - stone.a * 0.16) * (1.0 - gold);
	shade = mix(shade, vec3(0.105, 0.128, 0.042) * (0.55 + 0.8 * mid.r + 0.4 * cavity), moss * 0.72);
	float foot = 1.0 - smoothstep(-0.02, 0.24, local.y + (mid.b - 0.5) * 0.16);
	shade = mix(shade, shade * vec3(0.44, 0.39, 0.32), foot);
	float ore = 0.0;
	if (gold > 0.0) {
		float seam = texture(macro, world.xy * 0.9 + world.z * 0.7).b + (stone.a - 0.5) * 0.5;
		ore = gold * smoothstep(0.42, 0.56, seam);
		vec3 metal = mix(vec3(0.33, 0.185, 0.035), vec3(0.95, 0.66, 0.22), clamp(cavity * 0.7 + n.y * 0.42, 0.0, 1.0));
		shade = mix(shade * vec3(1.0, 0.80, 0.55), metal, ore);
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(n + tilt * mix(0.60, 0.45, ore)), 0.0)).xyz);
	ALBEDO = shade * mix(0.58, 1.20, cavity);
	METALLIC = ore * 0.35;
	ROUGHNESS = mix(0.86, 0.30, ore);
	SPECULAR = mix(0.28, 0.6, ore);
	EMISSION = vec3(0.20, 0.115, 0.018) * ore * 0.45;
}

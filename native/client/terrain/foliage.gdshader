shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;

// UV.x >= 0 is a needle spray from the atlas, around -1 is bark and around
// -2 is a blade of grass. One draw call covers a whole tree.
uniform sampler2D sprays : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D macro : filter_linear_mipmap, repeat_enable;
// Trees that stand can be blown over. What lies on the ground already stays there.
uniform bool upright = false;
#include "burns.gdshaderinc"
varying vec3 crown;
varying vec3 local;
varying float kind;
varying float charred;

void vertex() {
	kind = UV.x < -1.5 ? 2.0 : (UV.x < -0.5 ? 1.0 : 0.0);
	vec3 root = MODEL_MATRIX[3].xyz;
	local = VERTEX;
	crown = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	// Alpha carries how freely each vertex moves in the wind.
	float gust = sin(TIME * 1.15 + root.x * 0.9 + root.z * 0.6) + 0.45 * sin(TIME * 2.9 + root.z * 2.3 + VERTEX.x * 9.0);
	VERTEX.xz += vec2(0.8, 0.5) * gust * 0.011 * (1.0 - COLOR.a);
	vec4 burn = burnt(root.xz);
	charred = 0.0;
	if (burn.r > 0.01) {
		// Each plant has its own luck: bare and black near the middle, brown at the edge.
		float luck = fract(sin(dot(root.xz, vec2(12.9898, 78.233))) * 43758.5453);
		float scar = burn.r + (luck - 0.5) * 0.24 * smoothstep(0.0, 0.1, burn.r);
		charred = smoothstep(0.02, 0.30, scar);
		if (kind != 1.0 && scar > (kind > 1.5 ? 0.16 : 0.34)) {
			VERTEX = vec3(0.0);
		} else if (upright && scar > 0.56) {
			// Snapped and felled, with its top away from the blast.
			mat3 pose = mat3(MODEL_MATRIX);
			vec2 way = normalize(burn.ba * 2.0 - 1.0 + 0.0001);
			way = normalize(way + vec2(way.y, -way.x) * (luck - 0.5) * 0.9);
			float turn = mix(1.15, 1.50, luck);
			vec3 from = pose * VERTEX;
			from.y *= mix(0.40, 0.85, luck);
			float along = dot(from.xz, way);
			vec2 over = vec2(along * cos(turn) + from.y * sin(turn), from.y * cos(turn) - along * sin(turn));
			from.xz += way * (over.x - along);
			from.y = max(over.y, 0.0) + 0.02;
			VERTEX = inverse(pose) * from;
		}
	}
}

void fragment() {
	vec3 shade = COLOR.rgb;
	if (kind < 0.5) {
		vec4 spray = texture(sprays, UV);
		vec2 grad = fwidth(UV * 1024.0);
		float mip = max(0.0, 0.5 * log2(max(dot(grad, grad), 1.0)));
		// Preserve crown density when a spray shrinks to a few pixels.
		if (spray.a * (1.0 + mip * 0.07) < 0.44) {
			discard;
		}
		shade *= spray.rgb;
	} else if (kind < 1.5) {
		float a = atan(local.z, local.x);
		float bark = texture(macro, vec2(a * 0.75, local.y * 0.55 + local.x * 0.4)).b;
		shade *= mix(vec3(0.045, 0.034, 0.026), vec3(0.23, 0.175, 0.13), smoothstep(0.25, 0.75, bark));
	}
	if (charred > 0.0) {
		float grey = dot(shade, vec3(0.30, 0.59, 0.11));
		shade = kind > 0.5 && kind < 1.5 ? mix(shade, vec3(0.022, 0.020, 0.019) + grey * 0.10, charred) : mix(shade, vec3(0.34, 0.17, 0.07) * (0.2 + 2.2 * grey), charred);
	}
	ALBEDO = shade;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(crown), 0.0)).xyz);
	ROUGHNESS = 0.82;
	SPECULAR = 0.14;
}

shader_type spatial;
render_mode skip_vertex_transform, diffuse_burley, specular_schlick_ggx;
// Chunks of wall and bits of hull on a thrown path, as a function of the clock.
//   column 0  birth, seconds until it has sunk away, seed
//   column 1  starting velocity
//   column 2  size
//   column 3  where it broke off
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float clock;
const float PULL = 3.4;
varying vec2 rough_at;
varying flat vec3 tint;
varying float hot;

mat3 turn(vec3 axis, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	vec3 t = axis * (1.0 - c);
	return mat3(vec3(t.x * axis.x + c, t.x * axis.y + s * axis.z, t.x * axis.z - s * axis.y),
		vec3(t.y * axis.x - s * axis.z, t.y * axis.y + c, t.y * axis.z + s * axis.x),
		vec3(t.z * axis.x + s * axis.y, t.z * axis.y - s * axis.x, t.z * axis.z + c));
}

void vertex() {
	vec3 timing = MODEL_MATRIX[0].xyz;
	vec3 speed = MODEL_MATRIX[1].xyz;
	float size = MODEL_MATRIX[2].x;
	vec3 at = MODEL_MATRIX[3].xyz;
	float age = clock - timing.x;
	if (timing.y <= 0.0 || age < 0.0 || age > timing.y) {
		POSITION = vec4(0.0, 0.0, 2.0, 1.0);
	} else {
		float floor_at = size * 0.20;
		float drop = max(at.y - floor_at, 0.0);
		float lands = (speed.y + sqrt(speed.y * speed.y + 2.0 * PULL * drop)) / PULL;
		float fly = min(age, lands);
		vec3 p = at + speed * fly;
		p.y -= 0.5 * PULL * fly * fly;
		// One short hop, then it skids to rest.
		float after = max(age - lands, 0.0);
		float hop = clamp(after / 0.42, 0.0, 1.0);
		p.xz += speed.xz * 0.16 * (1.0 - (1.0 - hop) * (1.0 - hop));
		p.y = max(p.y, floor_at) + 0.9 * size * hop * (1.0 - hop) * 4.0 * step(lands, age);
		p.y -= size * 1.2 * smoothstep(timing.y - 2.0, timing.y, age);
		vec3 axis = normalize(vec3(sin(timing.z * 3.1), 0.35, cos(timing.z * 5.3)));
		mat3 pose = turn(vec3(0.0, 1.0, 0.0), timing.z) * turn(axis, (1.0 - hop) * (lands - fly + 0.25) * (5.0 + mod(timing.z, 7.0)) + 0.22 * sin(timing.z));
		vec3 form = vec3(1.0, 1.0, 0.55 + 0.9 * fract(timing.z * 0.77));
		VERTEX = (VIEW_MATRIX * vec4(p + pose * (VERTEX * form * size), 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * (pose * (NORMAL / form)));
		tint = COLOR.rgb;
		hot = 1.0 - smoothstep(0.1, 1.1, age);
		rough_at = UV + timing.z;
	}
}

void fragment() {
	float dirt = texture(grain, rough_at * 0.7).r;
	ALBEDO = tint * (0.55 + 0.7 * dirt);
	ROUGHNESS = 0.9;
	EMISSION = vec3(1.0, 0.27, 0.04) * hot * smoothstep(0.45, 0.7, dirt) * 1.2;
}

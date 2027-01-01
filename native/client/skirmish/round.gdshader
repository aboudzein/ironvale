shader_type spatial;
render_mode diffuse_lambert, specular_disabled, skip_vertex_transform;
// Rockets and shells on their way, moved along their arc by the mission clock.
// The rows are the ones tracer.gdshader reads. The mesh points along +X.
//   column 1  girth, height of the arc, length
uniform float clock;
varying vec3 paint;

void vertex() {
	vec3 timing = MODEL_MATRIX[0].xyz;
	vec3 shape = MODEL_MATRIX[1].xyz;
	vec3 way = INSTANCE_CUSTOM.xyz;
	float u = (clock - timing.x) / max(timing.y, 0.0001);
	paint = COLOR.rgb;
	if (timing.z <= 0.0 || u < 0.0 || u >= 1.0) {
		VERTEX = vec3(0.0, -1000.0, 0.0);
	} else {
		vec3 at = MODEL_MATRIX[3].xyz + way * u + vec3(0.0, shape.y * 4.0 * u * (1.0 - u), 0.0);
		vec3 ahead = normalize(way + vec3(0.0, shape.y * 4.0 * (1.0 - 2.0 * u), 0.0));
		vec3 side = normalize(cross(ahead, vec3(0.0, 1.0, 0.001)));
		mat3 facing = mat3(ahead, cross(side, ahead), side);
		at += facing * (VERTEX * vec3(shape.z, shape.x, shape.x));
		VERTEX = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
		NORMAL = normalize(mat3(VIEW_MATRIX) * (facing * NORMAL));
	}
}

void fragment() {
	ALBEDO = paint;
	EMISSION = paint * 0.25;
	ROUGHNESS = 0.8;
}

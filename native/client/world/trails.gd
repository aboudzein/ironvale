extends Node3D
## Measure displacement in ground metres. Camera motion, turning a stationary
## turret and selecting a destination never generate tracks.
const Camera = preload("res://client/input/camera.gd")
const STEP := 0.192
const PHASE := 16.0
# Half the axle span, half the tyre or track width, and rear contact point.
const SCOUT := Vector3(0.168, 0.048, 0.192)
const TANK := Vector3(0.229, 0.069, 0.344)
const ENEMY_TANK := Vector3(0.205, 0.069, 0.316)
const SIEGE := Vector3(0.284, 0.071, 0.410)
const FLAKTRACK := Vector3(0.172, 0.048, 0.285)

const TRACK_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
uniform float phase;
uniform float life;
varying vec2 ground;
varying vec3 tread;

void vertex() {
	float age = mod(phase + 16.01 - INSTANCE_CUSTOM.x, 16.0) / life;
	ground = VERTEX.xz;
	tread = INSTANCE_CUSTOM.yzw;
	tread.z *= 1.0 - smoothstep(0.08, 1.0, age);
	if (tread.z <= 0.0) VERTEX = vec3(0.0);
}

void fragment() {
	float cross_track = (abs(ground.y) - tread.x) / tread.y;
	float edge = abs(cross_track);
	float scout = 1.0 - step(0.055, tread.y);
	// Three depressed steel links per stamp, or chevrons from a scout tyre.
	float along = ground.x / 0.064 + abs(cross_track) * mix(0.085, 0.34, scout);
	float teeth = cos(along * 6.2831853) * (1.0 - smoothstep(0.22, 0.62, fwidth(along)));
	float pressure = 0.71 + 0.26 * teeth - 0.16 * scout;
	float shoulder = smoothstep(0.77, 1.02, edge);
	float band = 1.0 - smoothstep(0.78, 1.26, edge);
	float feather = 1.0 - smoothstep(0.088, 0.104, abs(ground.x));
	ALBEDO = mix(vec3(0.117, 0.091, 0.056), vec3(0.67, 0.57, 0.39), shoulder);
	ALPHA = tread.z * band * pressure * feather;
}
"""

const DUST_SHADER := """
shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled;
uniform float phase;
uniform float life;
varying float fade;
varying float seed;

void vertex() {
	float age = clamp(mod(phase + 16.01 - INSTANCE_CUSTOM.x, 16.0) / life, 0.0, 1.0);
	seed = INSTANCE_CUSTOM.z;
	fade = INSTANCE_CUSTOM.w * smoothstep(0.0, 0.13, age) * (1.0 - smoothstep(0.12, 0.97, age));
	vec3 center = MODEL_MATRIX[3].xyz;
	// Fling loose earth backwards and out, then let a light crosswind take it.
	vec3 wake = -MODEL_MATRIX[0].xyz * 0.19 + MODEL_MATRIX[2].xyz * INSTANCE_CUSTOM.y;
	center += wake * (1.0 - exp(-3.3 * age)) + vec3(0.135, 0.12 + 0.1 * seed, 0.04) * age;
	MODELVIEW_MATRIX = mat4(vec4(1,0,0,0), vec4(0,1,0,0), vec4(0,0,1,0), VIEW_MATRIX * vec4(center,1));
	VERTEX.xy *= vec2(1.18, 0.78) * (0.165 + sqrt(age) * (0.47 + 0.28 * seed));
	if (fade <= 0.0) VERTEX = vec3(0.0);
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float lobes = sin(q.x * 6.0 + seed * 21.0) * cos(q.y * 7.0 + seed * 14.0);
	float puff = 1.0 - smoothstep(0.03, 0.95, length(q) + 0.084 * lobes);
	ALBEDO = mix(vec3(0.69, 0.556, 0.374), vec3(0.91, 0.82, 0.615), 0.52 - q.y * 0.4);
	ALPHA = fade * puff * (0.90 + 0.10 * lobes);
}
"""


# One bounded instance buffer per effect. The shaders animate the instances
# using simulation time. Expire old slots before the short GPU clock wraps.
class Batch extends MultiMeshInstance3D:
	static var _programs := {}
	var _expiry := PackedFloat64Array()
	var _life: float
	var _next := 0
	var _active := 0

	func _init(shape: Mesh, source: String, capacity: int, lifetime: float) -> void:
		_life = lifetime
		_expiry.resize(capacity)
		# One program for each effect, or every new match compiles its own.
		if not _programs.has(source):
			_programs[source] = Shader.new()
			_programs[source].code = source
		var program: Shader = _programs[source]
		var paint := ShaderMaterial.new()
		paint.shader = program
		paint.set_shader_parameter("life", lifetime)
		material_override = paint
		cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		extra_cull_margin = 0.6
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.use_custom_data = true
		multimesh.mesh = shape
		multimesh.instance_count = capacity
		multimesh.visible_instance_count = 0

	func stamp(now: float, pose: Transform3D, data: Color) -> void:
		multimesh.set_instance_transform(_next, pose)
		multimesh.set_instance_custom_data(_next, data)
		_expiry[_next] = now + _life
		if multimesh.visible_instance_count <= _next:
			multimesh.visible_instance_count = _next + 1
		_next = (_next + 1) % _expiry.size()
		_active = mini(_active + 1, _expiry.size())

	func advance(now: float) -> void:
		if _active == 0:
			return
		while _active:
			var first := posmod(_next - _active, _expiry.size())
			if _expiry[first] > now:
				break
			multimesh.set_instance_custom_data(first, Color.TRANSPARENT)
			_active -= 1
		if _active == 0:
			multimesh.visible_instance_count = 0
			_next = 0
		else:
			material_override.set_shader_parameter("phase", fmod(now, PHASE))


class Axle:
	var at: Vector3
	var gap := STEP * 0.5
	var side := 1.0


var _time := 0.0
var _seen := {}
var _marks: Batch
var _dust: Batch
var _random := RandomNumberGenerator.new()


func _init() -> void:
	_random.seed = 1471
	var stamp := PlaneMesh.new()
	stamp.size = Vector2(0.208, 0.78)
	_marks = Batch.new(stamp, TRACK_SHADER, 768, 5.8)
	_dust = Batch.new(QuadMesh.new(), DUST_SHADER, 192, 0.84)
	add_child(_marks)
	add_child(_dust)


func update(game, dt: float) -> void:
	if dt <= 0.0:
		return
	_time += dt
	var current := {}
	_observe(-1, "tank", game.tank.pos, dt, current)
	for unit: Dictionary in game.army.units:
		_observe(unit.id, unit.kind, unit.pos, dt, current)
	for home in game.hauling.trucks:
		var truck: Dictionary = game.hauling.trucks[home]
		if truck.pos.x >= 0:
			_observe(home, "harvester", truck.pos, dt, current)
	for unit: Dictionary in game.enemies:
		if game.intel.visible(unit.pos):
			_observe(unit.id, unit.kind, unit.pos, dt, current)
	# No joining two sightings across unseen ground or a despawn.
	_seen = current
	_marks.advance(_time)
	_dust.advance(_time)


func _observe(id: Variant, kind: String, pos: Vector2, dt: float, current: Dictionary) -> void:
	var point := Camera.ground(pos, 0.006)
	var axle: Axle = _seen.get(id)
	if not axle:
		axle = Axle.new()
		axle.at = point
	current[id] = axle
	var start := axle.at
	axle.at = point
	var length := start.distance_to(point)
	if length < 0.00001:
		return
	# An abrupt reposition or a loaded game must not paint a line across the map.
	if length > minf(1.1, 3.05 * dt + 0.055):
		axle.gap = STEP * 0.5
		return
	var friendly: bool = kind == "harvester" or id < 0
	var profile := TANK if friendly else ENEMY_TANK
	if kind == "harvester":
		profile = Vector3(0.19, 0.046, 0.32)
	elif kind == "scout":
		profile = SCOUT
	elif kind == "siege":
		profile = SIEGE
	elif kind == "flaktrack":
		profile = FLAKTRACK
	var forward := (point - start) / length
	var right := forward.cross(Vector3.UP)
	var axes := Basis(forward, Vector3.UP, right)
	while axle.gap <= length:
		var at := start + forward * axle.gap
		var born := _time - dt * (1.0 - axle.gap / length)
		var phase := fmod(born, PHASE)
		var weight := 0.36 if kind == "siege" else 0.31
		_marks.stamp(born, Transform3D(axes, at), Color(phase, profile.x, profile.y, weight))
		var tail := at - forward * profile.z + right * (profile.x * axle.side) + Vector3.UP * 0.062
		var drift := axle.side * _random.randf_range(0.035, 0.125)
		var amount := _random.randf_range(0.30, 0.46) if friendly else _random.randf_range(0.20, 0.32)
		_dust.stamp(born, Transform3D(axes, tail), Color(phase, drift, _random.randf(), amount))
		axle.side *= -1.0
		axle.gap += STEP
	axle.gap -= length

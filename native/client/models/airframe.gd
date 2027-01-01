extends "res://client/models/running_gear.gd"
## Builds what flies. An aircraft is one mesh with everything in it, and all of one
## kind and side are drawn in one call. So every moving part is posed on the GPU,
## from the same four numbers that move the tracks and guns of a vehicle:
##
##   travel   turns of the rotors, or the flicker of the exhaust. Only its fraction counts
##   recoil   how far it is armed, 0 to 1, plus 2 when it is hurt and 4 when it is
##            about to fall
##   pace     0 to 1 is its height: gear, wings and rotors go from the pad to the sky.
##            From there 1 to 2 is its speed: rotors lean and the exhaust grows
##   clock    seconds, the same for all. Only the lights blink by it
##
## aircraft.gd works them out. Nobody else needs to know how they are packed.

## Kinds of motion, in the place where running_gear.gd keeps its own.
enum Air { FIXED, ROTOR, LEG, STORE, NACELLE, DISC, FLAME, WING, BLINK }
## Metres that must be a pixel before the finer shape is drawn. Below that the whole
## aircraft is a few dozen triangles.
const AFAR := 0.021
const VERTEX := """
uniform vec3 hubs[4];
// The axle the rotors lean about, and how far at full speed.
uniform vec2 axle = vec2(0.0);
uniform float leaning = 0.0;
varying float film;
varying float glow;
varying float harm;

vec2 turned(vec2 v, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

void vertex() {
	rest = VERTEX;
	face = NORMAL;
	edges = CUSTOM0;
	film = 1.0;
	glow = 1.0;
	int motion = int(UV.y + 0.5);
	float up = clamp(pace, 0.0, 1.0);
	float fast = clamp(pace - 1.0, 0.0, 1.0);
	float armed = mod(recoil, 2.0);
	harm = floor(recoil * 0.5 + 0.01);
	float spun = smoothstep(0.15, 0.75, up);
	if (motion == 1 || motion == 5) {
		// Blades fade while their disc comes up. Neighbours turn against each other.
		int hub = int(UV.x + 0.5);
		float angle = travel * TAU * ((hub & 1) == 0 ? 1.0 : -1.0);
		VERTEX.xz = hubs[hub].xz + turned(VERTEX.xz - hubs[hub].xz, angle);
		NORMAL.xz = turned(NORMAL.xz, angle);
		film = motion == 1 ? 1.0 - 0.45 * spun : 0.30 * spun;
	}
	if (motion == 1 || motion == 5 || motion == 4) {
		VERTEX.xy = axle + turned(VERTEX.xy - axle, -leaning * fast);
		NORMAL.xy = turned(NORMAL.xy, -leaning * fast);
	} else if (motion == 2) {
		// Legs draw into the belly.
		VERTEX = mix(VERTEX, vec3(UV2.x, UV.x, UV2.y), smoothstep(0.25, 0.7, up));
	} else if (motion == 3) {
		if (armed < UV.x) {
			VERTEX = vec3(0.0, 0.1, 0.0);
		}
	} else if (motion == 6) {
		float power = up * (0.30 + 0.70 * fast) * (1.0 + 0.10 * sin(travel * TAU) + 0.06 * sin(travel * TAU * 3.0));
		VERTEX.x = UV2.x + (VERTEX.x - UV2.x) * power;
		film = (1.0 - UV.x) * smoothstep(0.0, 0.2, up);
	} else if (motion == 7) {
		// Outer wings stand folded on the pad and swing out on the way up.
		float side = sign(UV2.y);
		float fold = UV.x * (1.0 - smoothstep(0.05, 0.60, up));
		vec2 arm = turned(vec2((VERTEX.z - UV2.y) * side, VERTEX.y - UV2.x), fold);
		VERTEX.z = UV2.y + arm.x * side;
		VERTEX.y = UV2.x + arm.y;
		vec2 way = turned(vec2(NORMAL.z * side, NORMAL.y), fold);
		NORMAL.z = way.x * side;
		NORMAL.y = way.y;
	} else if (motion == 8) {
		glow = 0.25 + 1.75 * step(0.82, fract(clock * 0.8 + UV.x));
	}
	height = 1.0;
}

"""
## Soot in patches on a hurt one. On one about to fall it is everywhere, and glows.
const HARM := """
	if (film < 0.02) {
		// A disc at rest and a cold exhaust would still hide what is behind them.
		discard;
	}
	if (harm > 0.5) {
		float patchy = cloud(rest.xz * 17.0 + 1.3) * 0.65 + cloud(rest.xz * 46.0) * 0.35;
		float black = smoothstep(0.60 - 0.16 * harm, 0.74 - 0.16 * harm, patchy) * min(0.88, 0.62 + 0.16 * harm) * step(0.99, film);
		ALBEDO = mix(ALBEDO, vec3(0.018, 0.015, 0.013), black);
		METALLIC *= 1.0 - black;
		EMISSION *= 1.0 - black * 0.7;
		EMISSION += vec3(1.0, 0.22, 0.03) * step(1.5, harm) * smoothstep(0.66, 0.80, patchy) * step(0.99, film);
	}
	ALPHA = film;
"""
static var _sky: Shader

var union := false
var _faraway := PackedInt32Array()
var _simple := false


func _init(team := BLUE, style := "vale") -> void:
	super(team, 1)
	union = style == "cinder"
	# Brighter than anything on the ground. An aircraft has no shadow of its own to
	# stand out by, and passes over grass, sand, concrete and water in one flight.
	accent = Color.from_hsv(team.h, 0.80, 0.86 if union else 0.90)
	deep = Color.from_hsv(team.h, 0.80, 0.42)
	coat = Color("4a4545") if union else Color("e4e2d8")
	shade = Color("2b2828") if union else Color("69747c")


## Everything built until _still() moves this way. See VERTEX for the numbers.
func _fly(motion: Air, amount := 0.0, center := Vector2.ZERO) -> void:
	_tag = Vector2(amount, motion)
	_center = center


## What is built between these is only drawn from far away.
func _from_afar(on: bool) -> void:
	_simple = on


func _triangle(a: int, b: int, c: int) -> void:
	if _simple:
		_faraway.append_array([a, b, c])
	else:
		super(a, b, c)


## One mesh with its own finish. `hubs`, `axle` and `leaning` are for rotors.
func finish_aloft(hubs: PackedVector3Array, axle: Vector2, leaning: float) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _pivot
	arrays[Mesh.ARRAY_CUSTOM0] = _edges
	arrays[Mesh.ARRAY_INDEX] = _indices
	var lods := {FINE_DETAIL: _distant} if _distant.size() < _indices.size() else {}
	if not _faraway.is_empty():
		lods[AFAR] = _faraway
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], lods,
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var finish_coat := ShaderMaterial.new()
	finish_coat.shader = _coat_aloft()
	var places := hubs.duplicate()
	places.resize(4)
	finish_coat.set_shader_parameter("hubs", places)
	finish_coat.set_shader_parameter("axle", axle)
	finish_coat.set_shader_parameter("leaning", leaning)
	mesh.surface_set_material(0, finish_coat)
	return mesh


## The vehicles' finish with other joints, so later edits to its paint show here too.
## Mud and the gloom near the ground are left out.
static func _coat_aloft() -> Shader:
	if not _sky:
		var code: String = COAT
		var from := code.find("// The loop runs rearward")
		code = code.substr(0, from) + VERTEX + code.substr(code.find("float hash21"))
		code = code.replace("render_mode ", "render_mode blend_mix, depth_draw_always, ")
		code = code.replace("* lamp * 0.8;", "* lamp * 0.8 * glow;")
		code = code.insert(code.rfind("}"), HARM)
		_sky = Shader.new()
		_sky.code = code
	return _sky

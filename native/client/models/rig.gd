extends RefCounted
## Draws a truck in one call. Its parts are modelled apart, each around its own
## joint, and joined into one mesh. A vertex knows its part, and the vehicles'
## finish gets a few lines that swing every part about its joint on the GPU.
##
##   var mesh := Rig.join([body, gear, bed], [Vector3.ZERO, Vector3.ZERO, HINGE])
##   Rig.pose(node, ...)
##
## The place in the list is the part's number. Parts keep their own coordinates for
## wear and dirt, so joining them doesn't move a scratch.

## Parts the finish knows how to move. A truck without tools uses the numbers from
## two on for anything it wants to show and hide.
enum { BODY, GEAR, BED, GATE, BOOM, RAM }
const Gear = preload("res://client/models/running_gear.gd")
## Parts share UV.y with the kind of motion, which stays below this.
const STEP := 8
const ALL := 255.0
const NUMBERS := """// Roll, nod and lift on the springs, and the parts that show as bits.
instance uniform vec4 ride = vec4(0.0, 0.0, 0.0, 255.0);
// Angles of the bed, its gate, the boom and the ram.
instance uniform vec4 tools = vec4(0.0);
// Distance the wheels and the cutter have turned, the belt, and the ram's stroke.
instance uniform vec4 run = vec4(0.0);
instance uniform float clock = 0.0;
uniform vec3 joints[8];
const float pace = 0.0;
"""
const START := """void vertex() {
	int part = int(UV.y + 0.5) / 8;
	VERTEX -= joints[part];
	float travel = part == 4 ? run.y : run.x;
	float recoil = part == 5 ? run.w : run.z;
"""
const FINISH := """
	if (part == 3) {
		// The gate hangs from the bed.
		VERTEX.xy = turned(VERTEX.xy, tools.y);
		NORMAL.xy = turned(NORMAL.xy, tools.y);
		VERTEX += joints[3] - joints[2];
	}
	if (part >= 2) {
		float swing = part == 4 ? tools.z : (part == 5 ? tools.w : tools.x);
		VERTEX.xy = turned(VERTEX.xy, swing);
		NORMAL.xy = turned(NORMAL.xy, swing);
		VERTEX += joints[part == 3 ? 2 : part];
	}
	if (part != 1) {
		VERTEX.xy = turned(VERTEX.xy, ride.y);
		NORMAL.xy = turned(NORMAL.xy, ride.y);
		VERTEX.yz = turned(VERTEX.yz, ride.x);
		NORMAL.yz = turned(NORMAL.yz, ride.x);
		VERTEX.y += ride.z;
	}
	if ((int(ride.w + 0.5) >> part & 1) == 0) {
		VERTEX = vec3(0.0, 0.1, 0.0);
	}
"""
static var _shader: Shader


## `pieces` are unfinished assemblies of running_gear.gd. The first takes in the rest.
static func join(pieces: Array, joints: PackedVector3Array) -> ArrayMesh:
	var whole = pieces[0]
	for part in pieces.size():
		var piece = pieces[part]
		for i in piece._points.size():
			piece._points[i] += joints[part]
			piece._uv[i].y += part * STEP
		if part == 0:
			continue
		var first: int = whole._points.size()
		whole._points.append_array(piece._points)
		whole._normals.append_array(piece._normals)
		whole._colors.append_array(piece._colors)
		whole._uv.append_array(piece._uv)
		whole._pivot.append_array(piece._pivot)
		whole._edges.append_array(piece._edges)
		for corner: int in piece._indices:
			whole._indices.append(first + corner)
		for corner: int in piece._distant:
			whole._distant.append(first + corner)
	var mesh: ArrayMesh = whole.finish()
	var paint := ShaderMaterial.new()
	paint.shader = _coat()
	var places := joints.duplicate()
	places.resize(8)
	paint.set_shader_parameter("joints", places)
	mesh.surface_set_material(0, paint)
	return mesh


## The vehicles' own finish with joints, so later edits to it also reach the trucks.
static func _coat() -> Shader:
	if not _shader:
		var code: String = Gear.COAT
		for line in ["travel", "recoil", "clock", "pace"]:
			code = code.replace("instance uniform float %s = 0.0;\n" % line, "")
		code = code.replace("uniform vec2 route[64];", NUMBERS + "uniform vec2 route[64];")
		code = code.replace("void vertex() {\n", START)
		code = code.replace("int(UV.y + 0.5);", "int(UV.y + 0.5) % 8;")
		code = code.replace("	height = (MODEL_MATRIX", FINISH + "	height = (MODEL_MATRIX")
		_shader = Shader.new()
		_shader.code = code
	return _shader

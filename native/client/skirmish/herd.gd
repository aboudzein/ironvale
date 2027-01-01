extends Node3D
## Draws many copies of shared meshes in one call each. The caller lists what is
## on screen every frame between begin() and finish(), so nothing has to be added
## or removed when a unit dies or a wall is hit.
##
## Vehicles pose their tracks, wheels and guns with per-instance uniforms, which
## a MultiMesh cannot hold. Their shader is rewritten once to read the same four
## numbers from the instance data instead.
const FIRST := 32

var _pens := {}
var _coats := {}
var _clock := 0.0


class Pen:
	var node: MultiMeshInstance3D
	var rows: MultiMesh
	var room := 0
	var used := 0
	var moving := false


func begin(clock: float) -> void:
	_clock = clock
	for pen: Pen in _pens.values():
		pen.used = 0


## `pose` carries travel, recoil and pace for a moving mesh.
func add(mesh: Mesh, at: Transform3D, pose := Color(0, 0, 0, 0), shadow := true) -> void:
	put(pen_for(mesh, shadow), at, pose)


func pen_for(mesh: Mesh, shadow := true) -> Pen:
	var pen: Pen = _pens.get(mesh)
	if pen == null:
		pen = _fence(mesh, shadow)
		_pens[mesh] = pen
	return pen


## The same as add() for callers that draw a mesh many times a frame.
func put(pen: Pen, at: Transform3D, pose: Color) -> void:
	var herd := pen.rows
	if pen.used == pen.room:
		pen.room = maxi(FIRST, pen.room * 2)
		_grow(herd, pen)
	herd.set_instance_transform(pen.used, at)
	if pen.moving:
		herd.set_instance_custom_data(pen.used, pose)
	pen.used += 1


# Changing the size clears a MultiMesh, so carry this frame's rows over.
func _grow(herd: MultiMesh, pen: Pen) -> void:
	var rows := herd.buffer
	herd.instance_count = pen.room
	if pen.used:
		rows.resize(pen.room * (20 if pen.moving else 12))
		herd.buffer = rows
	if pen.moving:
		for i in range(pen.used, pen.room):
			herd.set_instance_color(i, Color.WHITE)


func finish() -> void:
	for pen: Pen in _pens.values():
		pen.node.visible = pen.used > 0
		pen.node.multimesh.visible_instance_count = pen.used
	for paint: ShaderMaterial in _coats.values():
		paint.set_shader_parameter("clock", _clock)


func _fence(mesh: Mesh, shadow: bool) -> Pen:
	var pen := Pen.new()
	pen.node = MultiMeshInstance3D.new()
	var herd := MultiMesh.new()
	herd.transform_format = MultiMesh.TRANSFORM_3D
	var paint := mesh.surface_get_material(0) as ShaderMaterial
	var moving := paint != null and paint.shader.code.contains("instance uniform float travel")
	pen.moving = moving
	herd.use_custom_data = moving
	# The compatibility renderer multiplies by the instance colour once there is
	# any instance data, and it starts out black.
	herd.use_colors = moving
	herd.mesh = mesh
	# Everything listed is in view already, and growing bounds cost a full pass.
	var all := AABB(Vector3(-100, -5, -100), Vector3(400, 30, 400))
	herd.custom_aabb = all
	pen.node.custom_aabb = all
	pen.node.multimesh = herd
	pen.rows = herd
	if moving:
		pen.node.material_override = _shared(paint)
	if not shadow:
		pen.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pen.node)
	return pen


func _shared(paint: ShaderMaterial) -> ShaderMaterial:
	if not _coats.has(paint):
		var copy := paint.duplicate() as ShaderMaterial
		copy.shader = _translate(paint.shader)
		_coats[paint] = copy
	return _coats[paint]


static var _shaders := {}


static func _translate(source: Shader) -> Shader:
	if not _shaders.has(source):
		var code := source.code
		for row: Array in [["travel", "INSTANCE_CUSTOM.x"], ["recoil", "INSTANCE_CUSTOM.y"], ["pace", "INSTANCE_CUSTOM.z"]]:
			code = code.replace("instance uniform float %s = 0.0;" % row[0], "#define %s %s" % row)
		code = code.replace("instance uniform float clock = 0.0;", "uniform float clock = 0.0;")
		var shader := Shader.new()
		shader.code = code
		_shaders[source] = shader
	return _shaders[source]


## Meshes drawn this frame, for tests and timings.
func count() -> int:
	return _pens.values().reduce(func(sum: int, pen: Pen) -> int: return sum + int(pen.used > 0), 0)

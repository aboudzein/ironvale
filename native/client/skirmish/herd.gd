extends Node3D
## Draws many copies of shared meshes in one call each. Whatever stands on the
## field keeps its rows from one frame to the next, so a parked army or a finished
## wall costs nothing until something about it changes.
##
##   var stall := Herd.Stall.new([herd.pen_for(mesh), ...])
##   stall.poses[i] = ...       one transform for each pen
##   herd.enter(stall)          show it
##   herd.move(stall)           its poses or motion changed
##   herd.leave(stall)          out of view or gone
##   herd.light(stall, 1.0)     brighter than the others, and back again with 0.0
##   herd.finish(clock)         once a frame
##
## Vehicles pose their tracks, wheels and guns with per-instance uniforms, which
## a MultiMesh cannot hold. Their shader is rewritten once to read the same four
## numbers from the instance data instead. A shader that asks for INSTANCE_CUSTOM
## by itself gets them as they are.
const FIRST := 32
## How many times as bright as usual a row is at its brightest.
const BRIGHT := 2.0

static var _shaders := {}
var _pens := {}
var _coats := {}
var _touched := {}


## Every copy of one mesh. Rows stay packed, so nothing unseen is ever drawn.
class Pen:
	var node: MultiMeshInstance3D
	var rows: MultiMesh
	var room := 0
	var used := 0
	var moving := false
	# Who owns each row, and which of their poses it shows.
	var stalls: Array[Stall] = []
	var parts := PackedInt32Array()


## One thing on the field, with a row in each of its pens while it is in view.
class Stall:
	var pens: Array[Pen] = []
	var poses: Array[Transform3D] = []
	## Travel, recoil and pace for the meshes that move, and a fourth of their own.
	var motion := Color(0, 0, 0, 0)
	## How brightly it is lit, from 0 to 1. Only light() changes it.
	var glow := 0.0
	var slots := PackedInt32Array()
	var inside := false

	func _init(list: Array[Pen]) -> void:
		pens = list
		poses.resize(list.size())
		slots.resize(list.size())


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		# Each visible stall points back to the pens that hold its rows.
		for pen: Pen in _pens.values():
			pen.stalls.clear()


func pen_for(mesh: Mesh, shadow := true) -> Pen:
	var pen: Pen = _pens.get(mesh)
	if pen == null:
		pen = _fence(mesh, shadow)
		_pens[mesh] = pen
	return pen


func enter(stall: Stall) -> void:
	if stall.inside:
		move(stall)
		return
	stall.inside = true
	for i in stall.pens.size():
		var pen := stall.pens[i]
		if pen.used == pen.room:
			_grow(pen)
		stall.slots[i] = pen.used
		pen.stalls.append(stall)
		pen.parts.append(i)
		pen.used += 1
		_touched[pen] = true
	move(stall)
	if stall.glow > 0.0:
		_show(stall)


func move(stall: Stall) -> void:
	var slots := stall.slots
	var poses := stall.poses
	for i in slots.size():
		var pen := stall.pens[i]
		pen.rows.set_instance_transform(slots[i], poses[i])
		if pen.moving:
			pen.rows.set_instance_custom_data(slots[i], stall.motion)


## The quick way for something with two rows that only moved on, like an aircraft and
## its shadow. It has to be in view.
func slide(stall: Stall, first: Transform3D, second: Transform3D) -> void:
	stall.poses[0] = first
	stall.poses[1] = second
	stall.pens[0].rows.set_instance_transform(stall.slots[0], first)
	stall.pens[1].rows.set_instance_transform(stall.slots[1], second)


## Something with one mesh moves on, and nothing else about it has changed.
func shift(stall: Stall, pose: Transform3D) -> void:
	stall.poses[0] = pose
	stall.pens[0].rows.set_instance_transform(stall.slots[0], pose)


## All copies of a mesh share its material. What sets one of them apart for a moment is the
## colour of its rows, which multiplies the paint. In view or not, it keeps its light until
## it is told otherwise.
func light(stall: Stall, glow: float) -> void:
	if stall.glow == glow:
		return
	stall.glow = glow
	if stall.inside:
		_show(stall)


func _show(stall: Stall) -> void:
	for i in stall.slots.size():
		_paint(stall.pens[i], stall.slots[i], stall.glow)


## Alpha says what is a lamp and what is steel, so it stays as it is.
func _paint(pen: Pen, row: int, glow: float) -> void:
	var much := 1.0 + (BRIGHT - 1.0) * glow
	pen.rows.set_instance_color(row, Color(much, much, much, 1.0))


## The last row moves into the gap. The same thing may own several rows of a pen. Rows that
## nobody has are never lit.
func leave(stall: Stall) -> void:
	if not stall.inside:
		return
	stall.inside = false
	for i in stall.pens.size():
		var pen := stall.pens[i]
		var gap := stall.slots[i]
		var last := pen.used - 1
		if stall.glow > 0.0:
			_paint(pen, gap, 0.0)
		if gap != last:
			var other := pen.stalls[last]
			if other.glow > 0.0:
				_paint(pen, last, 0.0)
			var part := pen.parts[last]
			pen.stalls[gap] = other
			pen.parts[gap] = part
			other.slots[part] = gap
			_write(pen, gap)
		pen.stalls.pop_back()
		pen.parts.resize(last)
		pen.used = last
		_touched[pen] = true


func _write(pen: Pen, row: int) -> void:
	var stall := pen.stalls[row]
	pen.rows.set_instance_transform(row, stall.poses[pen.parts[row]])
	if pen.moving:
		pen.rows.set_instance_custom_data(row, stall.motion)
	if stall.glow > 0.0:
		_paint(pen, row, stall.glow)


# Changing the size clears a MultiMesh, so write every row again.
func _grow(pen: Pen) -> void:
	pen.room = maxi(FIRST, pen.room * 2)
	pen.rows.instance_count = pen.room
	for i in pen.room:
		_paint(pen, i, 0.0)
	for i in pen.used:
		_write(pen, i)


func finish(clock: float) -> void:
	for pen: Pen in _touched:
		pen.node.visible = pen.used > 0
		pen.rows.visible_instance_count = pen.used
	_touched.clear()
	for paint: ShaderMaterial in _coats.values():
		paint.set_shader_parameter(&"clock", clock)


func _fence(mesh: Mesh, shadow: bool) -> Pen:
	var pen := Pen.new()
	pen.node = MultiMeshInstance3D.new()
	var herd := MultiMesh.new()
	herd.transform_format = MultiMesh.TRANSFORM_3D
	var paint := mesh.surface_get_material(0) as ShaderMaterial
	var moving := paint != null and (paint.shader.code.contains("instance uniform float travel") or paint.shader.code.contains("INSTANCE_CUSTOM"))
	pen.moving = moving
	herd.use_custom_data = moving
	# The renderer multiplies by the colour of a row, and it starts out black.
	herd.use_colors = true
	herd.mesh = mesh
	# Everything listed is in view already, and growing bounds cost a full pass.
	var all := AABB(Vector3(-100, -5, -100), Vector3(400, 30, 400))
	herd.custom_aabb = all
	pen.node.custom_aabb = all
	pen.node.multimesh = herd
	pen.node.visible = false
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


## Meshes on the field, for tests and timings.
func count() -> int:
	return _pens.values().reduce(func(sum: int, pen: Pen) -> int: return sum + int(pen.used > 0), 0)


## Rows on the field.
func rows() -> int:
	return _pens.values().reduce(func(sum: int, pen: Pen) -> int: return sum + pen.used, 0)

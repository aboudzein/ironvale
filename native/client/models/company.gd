extends MultiMeshInstance3D
## The figures of one squad. They keep their own places here, where others can
## read them, but all squads of a kind in the same world are drawn in one call.
##
## Each figure's row holds its place within the squad and, in its height, the line
## of a table where the squad stands and what it is doing. So a whole squad walks
## by writing that one line.
const Table = preload("res://client/models/table.gd")
const TEXELS := 7
## Rows carry their line in steps this tall. Nobody stands higher than half of it.
const STEP := 16.0
const FIRST := 8
const EVERYWHERE := AABB(Vector3(-200, -5, -200), Vector3(800, 30, 800))
const PLACE := """	mat4 post = MODEL_MATRIX;
	int line = int(floor(post[3].y / 16.0 + 0.5));
	post[3].y -= float(line) * 16.0;
	mat4 squad = mat4(texelFetch(table, ivec2(0, line), 0), texelFetch(table, ivec2(1, line), 0),
		texelFetch(table, ivec2(2, line), 0), texelFetch(table, ivec2(3, line), 0));
	MODELVIEW_MATRIX = VIEW_MATRIX * squad * post;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
"""
const TELL := """	vec4 gait = texelFetch(table, ivec2(4, line), 0);
	vec4 act = texelFetch(table, ivec2(5, line), 0);
	float twist = texelFetch(table, ivec2(6, line), 0).x;
	float lit = texelFetch(table, ivec2(6, line), 0).y;
"""

static var _table: Table
static var _armies := {}
static var _coats := {}
# One shader for all materials that only differ in their numbers. Each shader object is
# compiled by itself, even if another one says the same.
static var _shaders := {}
static var _dressings := {}

var _army: Army
var _block := -1
var _line := -1


## Every squad with the same mesh in one world, in blocks of one squad each.
class Army:
	var key: Array
	var size := 0
	var room := 0
	var rows := RenderingServer.multimesh_create()
	var body: RID
	# Kept here, because the renderer does not hold on to it.
	var dress: Mesh
	var squads: Array = []

	func _init(name: Array, squad: MultiMeshInstance3D, mesh: Mesh) -> void:
		key = name
		size = squad.multimesh.instance_count
		dress = mesh
		RenderingServer.multimesh_set_mesh(rows, mesh.get_rid())
		body = RenderingServer.instance_create2(rows, squad.get_world_3d().scenario)
		RenderingServer.instance_set_custom_aabb(body, EVERYWHERE)
		RenderingServer.instance_geometry_set_cast_shadows_setting(body, squad.cast_shadow as RenderingServer.ShadowCastingSetting)

	func add(squad) -> int:
		if squads.size() == room:
			room = maxi(FIRST, room * 2)
			# A new size clears every row. They are written again below.
			RenderingServer.multimesh_allocate_data(rows, room * size, RenderingServer.MULTIMESH_TRANSFORM_3D, true, true)
			for i in room * size:
				RenderingServer.multimesh_instance_set_color(rows, i, Color.WHITE)
			for i in squads.size():
				squads[i].copy(i)
		squads.append(squad)
		RenderingServer.multimesh_set_visible_instances(rows, squads.size() * size)
		return squads.size() - 1

	## The last squad moves into the gap. True when nobody is left.
	func drop(block: int) -> bool:
		var last: Variant = squads.pop_back()
		if block < squads.size():
			squads[block] = last
			last._block = block
			last.copy(block)
		RenderingServer.multimesh_set_visible_instances(rows, squads.size() * size)
		return squads.is_empty()

	func _notification(what: int) -> void:
		if what == NOTIFICATION_PREDELETE:
			RenderingServer.free_rid(body)
			RenderingServer.free_rid(rows)


## A material's twin that reads the squad from the table.
static func shared(paint: ShaderMaterial) -> ShaderMaterial:
	if not _coats.has(paint):
		var kept := []
		for row in paint.shader.code.split("\n"):
			if not row.begins_with("instance uniform"):
				kept.append(row)
		var twin: ShaderMaterial = paint.duplicate()
		var code := "\n".join(kept).replace("void vertex() {\n",
			"uniform sampler2D table : filter_nearest, repeat_disable;\n\nvoid vertex() {\n" + PLACE + (TELL if "gait" in paint.shader.code else ""))
		if not _shaders.has(code):
			_shaders[code] = Shader.new()
			_shaders[code].code = code
		twin.shader = _shaders[code]
		twin.set_shader_parameter(&"table", _table.texture)
		_coats[paint] = twin
	return _coats[paint]


## The same figures in those twins.
static func _dressed(mesh: ArrayMesh) -> ArrayMesh:
	if not _dressings.has(mesh):
		var copy: ArrayMesh = mesh.duplicate()
		for i in copy.get_surface_count():
			copy.surface_set_material(i, shared(copy.surface_get_material(i)))
		_dressings[mesh] = copy
	return _dressings[mesh]


## Pass a number on to every material of the kind, the twins included.
static func tune(paint: ShaderMaterial, label: StringName, value: Variant) -> void:
	paint.set_shader_parameter(label, value)
	if _coats.has(paint):
		_coats[paint].set_shader_parameter(label, value)


func _init() -> void:
	if _table == null:
		_table = Table.new(TEXELS)
	_line = _table.take()
	# Whoever had this line before may have left in the middle of something.
	tell(0, Vector4.ZERO)
	tell(1, Vector4(0, 0, 100, 0))
	tell(2, Vector4.ZERO)
	# The army draws them.
	layers = 0
	set_notify_transform(true)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_ENTER_WORLD, NOTIFICATION_VISIBILITY_CHANGED:
			_settle(is_inside_tree() and is_visible_in_tree())
		NOTIFICATION_EXIT_WORLD:
			_settle(false)
		NOTIFICATION_TRANSFORM_CHANGED:
			if _army:
				_stand()
		NOTIFICATION_PREDELETE:
			if _line >= 0:
				_table.give(_line)


func _settle(here: bool) -> void:
	if here and _army == null:
		var key := [get_world_3d().scenario, multimesh.mesh, cast_shadow]
		if not _armies.has(key):
			_armies[key] = Army.new(key, self, _dressed(multimesh.mesh))
		_army = _armies[key]
		_block = _army.add(self)
		copy(_block)
		_stand()
	elif not here and _army:
		if _army.drop(_block):
			_armies.erase(_army.key)
		_army = null
		_block = -1


func _stand() -> void:
	var cells := _table.cells
	var cell := _line * TEXELS
	var at := Projection(global_transform)
	cells[cell] = at.x
	cells[cell + 1] = at.y
	cells[cell + 2] = at.z
	cells[cell + 3] = at.w
	_table.dirty = true


## What the squad is doing. `what` counts from 0: gait, act and twist.
func tell(what: int, value: Vector4) -> void:
	_table.cells[_line * TEXELS + 4 + what] = value
	_table.dirty = true


## How much brighter than the others it is, where 0 is no difference. It lies beside the
## twist, and telling that puts it out. So say it again on each frame that needs it.
func light(more: float) -> void:
	_table.cells[_line * TEXELS + 6].y = more
	_table.dirty = true


## Put a figure in its place within the squad.
func place(i: int, at: Transform3D) -> void:
	multimesh.set_instance_transform(i, at)
	if _army:
		_row(_block * _army.size + i, at)


## Seed, trade, seconds since the fall and how much is left to see.
func describe(i: int, state: Color) -> void:
	multimesh.set_instance_custom_data(i, state)
	if _army:
		RenderingServer.multimesh_instance_set_custom_data(_army.rows, _block * _army.size + i, state)


func copy(block: int) -> void:
	for i in _army.size:
		_row(block * _army.size + i, multimesh.get_instance_transform(i))
		RenderingServer.multimesh_instance_set_custom_data(_army.rows, block * _army.size + i, multimesh.get_instance_custom_data(i))


func _row(row: int, at: Transform3D) -> void:
	at.origin.y += _line * STEP
	RenderingServer.multimesh_instance_set_transform(_army.rows, row, at)

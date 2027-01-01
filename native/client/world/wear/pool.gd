extends MultiMeshInstance3D
## One draw call for every puff or chunk of one kind in the whole match. Callers
## borrow a run of rows, fill them once and hand them back. The shader moves the
## instances by the mission clock, so nothing here runs per particle per frame.
const STRIDE := 20
const FIRST := 256
var _rows := PackedFloat32Array()
var _spare := {}
var _used := 0
var _dirty := false


func setup(mesh: Mesh, paint: Material) -> void:
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	material_override = paint
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The shader places everything, so the renderer cannot work out the bounds.
	multimesh.custom_aabb = AABB(Vector3(-100, -10, -100), Vector3(400, 60, 400))
	custom_aabb = multimesh.custom_aabb
	visible = false


func take(count: int) -> int:
	var spare: Array = _spare.get(count, [])
	if not spare.is_empty():
		return spare.pop_back()
	var first := _used
	_used += count
	if _used * STRIDE > _rows.size():
		var room := maxi(FIRST, _rows.size() / STRIDE)
		while room < _used:
			room *= 2
		_rows.resize(room * STRIDE)
	return first


func give(first: int, count: int) -> void:
	# A lifetime of zero hides a row in either shader.
	for i in range(first, first + count):
		_rows[i * STRIDE + 4] = 0.0
		_rows[i * STRIDE + 8] = 0.0
	if not _spare.has(count):
		_spare[count] = []
	_spare[count].append(first)
	_dirty = true
	if busy() == 0:
		_spare.clear()
		_used = 0


## Three columns of numbers and a place, a colour, and four more numbers.
func write(row: int, a: Vector3, b: Vector3, c: Vector3, at: Vector3, tint: Color, more: Color) -> void:
	var i := row * STRIDE
	_rows[i] = a.x
	_rows[i + 1] = b.x
	_rows[i + 2] = c.x
	_rows[i + 3] = at.x
	_rows[i + 4] = a.y
	_rows[i + 5] = b.y
	_rows[i + 6] = c.y
	_rows[i + 7] = at.y
	_rows[i + 8] = a.z
	_rows[i + 9] = b.z
	_rows[i + 10] = c.z
	_rows[i + 11] = at.z
	_rows[i + 12] = tint.r
	_rows[i + 13] = tint.g
	_rows[i + 14] = tint.b
	_rows[i + 15] = tint.a
	_rows[i + 16] = more.r
	_rows[i + 17] = more.g
	_rows[i + 18] = more.b
	_rows[i + 19] = more.a
	_dirty = true


## Rows in use, for tests and timings.
func busy() -> int:
	var idle := 0
	for count: int in _spare:
		idle += count * _spare[count].size()
	return _used - idle


func flush() -> void:
	if not _dirty:
		return
	_dirty = false
	if multimesh.instance_count * STRIDE != _rows.size():
		multimesh.instance_count = _rows.size() / STRIDE
	multimesh.buffer = _rows
	multimesh.visible_instance_count = _used
	visible = _used > 0

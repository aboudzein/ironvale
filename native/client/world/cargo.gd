extends RefCounted
## Recoverable field supply cases. Every case shares one mesh.
static var _mesh: ArrayMesh


## Add a block to the case. Its colour is the vertices' own.
static func _block(rows: Array, size: Vector3, at: Vector3, color: String) -> void:
	var box := BoxMesh.new()
	box.size = size
	var block := box.get_mesh_arrays()
	var first: int = rows[Mesh.ARRAY_VERTEX].size()
	for point: Vector3 in block[Mesh.ARRAY_VERTEX]:
		rows[Mesh.ARRAY_VERTEX].append(point + at)
		rows[Mesh.ARRAY_COLOR].append(Color(color).darkened(0.18))
	rows[Mesh.ARRAY_NORMAL].append_array(block[Mesh.ARRAY_NORMAL])
	for corner: int in block[Mesh.ARRAY_INDEX]:
		rows[Mesh.ARRAY_INDEX].append(first + corner)


static func _case() -> ArrayMesh:
	var rows := []
	rows.resize(Mesh.ARRAY_MAX)
	rows[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	rows[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	rows[Mesh.ARRAY_COLOR] = PackedColorArray()
	rows[Mesh.ARRAY_INDEX] = PackedInt32Array()
	_block(rows, Vector3(0.54,0.31,0.39), Vector3(0,0.17,0), "64512b")
	_block(rows, Vector3(0.56,0.08,0.40), Vector3(0,0.35,0), "d2a246")
	for side in [-1, 1]:
		_block(rows, Vector3(0.055,0.40,0.415), Vector3(0.19 * side,0.202,0), "333e41")
		_block(rows, Vector3(0.035,0.075,0.035), Vector3(0.19 * side,0.30,0.21), "ffcc53")
	_block(rows, Vector3(0.24,0.02,0.066), Vector3(0,0.40,0), "f7f4dd")
	_block(rows, Vector3(0.066,0.023,0.24), Vector3(0,0.40,0), "f7f4dd")
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.vertex_color_is_srgb = true
	finish.roughness = 0.65
	finish.metallic = 0.17
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rows)
	mesh.surface_set_material(0, finish)
	return mesh


static func create_box() -> Node3D:
	if not _mesh:
		_mesh = _case()
	var crate := MeshInstance3D.new()
	crate.mesh = _mesh
	crate.rotation.y = -0.25
	return crate

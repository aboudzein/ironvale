extends RefCounted
## Recoverable field supply cases.
static var _parts := {}
static var _paints := {}


static func _block(parent: Node3D, size: Vector3, pos: Vector3, color: String) -> void:
	if not _parts.has(size):
		var box := BoxMesh.new()
		box.size = size
		_parts[size] = box
	if not _paints.has(color):
		var finish := StandardMaterial3D.new()
		finish.albedo_color = Color(color).darkened(0.18)
		finish.roughness = 0.65
		finish.metallic = 0.17
		_paints[color] = finish
	var mesh := MeshInstance3D.new()
	mesh.mesh = _parts[size]
	mesh.material_override = _paints[color]
	mesh.position = pos
	parent.add_child(mesh)


static func create_box() -> Node3D:
	var crate := Node3D.new()
	_block(crate, Vector3(0.54,0.31,0.39), Vector3(0,0.17,0), "64512b")
	_block(crate, Vector3(0.56,0.08,0.40), Vector3(0,0.35,0), "d2a246")
	for side in [-1, 1]:
		_block(crate, Vector3(0.055,0.40,0.415), Vector3(0.19 * side,0.202,0), "333e41")
		_block(crate, Vector3(0.035,0.075,0.035), Vector3(0.19 * side,0.30,0.21), "ffcc53")
	_block(crate, Vector3(0.24,0.02,0.066), Vector3(0,0.40,0), "f7f4dd")
	_block(crate, Vector3(0.066,0.023,0.24), Vector3(0,0.40,0), "f7f4dd")
	crate.rotation.y = -0.25
	return crate

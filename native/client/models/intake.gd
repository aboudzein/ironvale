extends "res://client/models/forge.gd"
## Ground-level receiving grate. The truck backs up to the near lip. Local
## +X faces away from the plant and the origin is the truck's docking point.
static var _mesh: ArrayMesh


static func create() -> MeshInstance3D:
	if not _mesh:
		var part := new()
		part._grate()
		_mesh = part.finish()
	var node := MeshInstance3D.new()
	node.name = "ReceivingBay"
	node.mesh = _mesh
	return node


func _grate() -> void:
	box(Vector3(-0.60, 0.009, 0), Vector3(0.51, 0.018, 0.73), STONE)
	box(Vector3(-0.61, 0.019, 0), Vector3(0.34, 0.015, 0.53), BLACK)
	for i in 11:
		box(Vector3(-0.76 + 0.031 * i, 0.032, 0), Vector3(0.014, 0.021, 0.545), STEEL)
	for s: float in [-1.0, 1.0]:
		box(Vector3(-0.61, 0.039, 0.133 * s), Vector3(0.338, 0.012, 0.022), DECK)
		box(Vector3(-0.61, 0.043, 0.292 * s), Vector3(0.46, 0.063, 0.066), DARK)
		for i in 6:
			box(Vector3(-0.79 + 0.071 * i, 0.076, 0.292 * s), Vector3(0.037, 0.005, 0.064), Color("e4ae36"), 0, Basis(Y, 0.34))
		box(Vector3(-0.45, 0.093, 0.333 * s), Vector3(0.064, 0.17, 0.048), DECK)
		box(Vector3(-0.45, 0.182, 0.333 * s), Vector3(0.052, 0.022, 0.044), WHITE_LIGHT)

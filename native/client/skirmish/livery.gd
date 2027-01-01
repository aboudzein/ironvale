extends RefCounted
## The Union's ore trucks are captured stock in its own paint. Only the vertex
## colours change, so the moving parts and their shaders stay as they are.
const RED := Color("8c3127")
const IRON := Color("3b3532")
const ORE := ["Load", "Loose"]
static var _painted := {}


static func seize(truck: Node3D) -> void:
	for part in truck.get_children():
		if part is MeshInstance3D and String(part.name) not in ORE:
			part.mesh = _paint(part.mesh)


static func _paint(mesh: ArrayMesh) -> ArrayMesh:
	if not _painted.has(mesh):
		var arrays := mesh.surface_get_arrays(0)
		var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		for i in colors.size():
			var color := colors[i]
			if color.s > 0.5 and color.h > 0.07 and color.h < 0.17 and color.v > 0.4:
				colors[i] = Color(RED * (0.45 + 0.6 * color.v), color.a)
			elif color.s > 0.35 and color.h > 0.5 and color.h < 0.7 and color.a > 0.9:
				colors[i] = Color(IRON, color.a)
		arrays[Mesh.ARRAY_COLOR] = colors
		var copy := ArrayMesh.new()
		copy.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		copy.surface_set_material(0, mesh.surface_get_material(0))
		_painted[mesh] = copy
	return _painted[mesh]

extends RefCounted
## Everything that is drawn under a node, as the graphics chip tells it apart. It
## compiles a program for each shader, and again for each way of drawing with it: on
## its own or in rows, with or without a shadow, and for each layout of a mesh.
##
##   Looks.of(node) -> {key: "what it is, for a person to read"}
const Company = preload("res://client/models/company.gd")
const Twin = preload("res://client/models/twin.gd")


static func of(root: Node) -> Dictionary:
	var found := {}
	_walk(root, found)
	return found


static func _walk(node: Node, found: Dictionary) -> void:
	if node is CanvasItem or node is Node3D:
		if not node.visible:
			return
	if node is GeometryInstance3D:
		_drawn(node, found)
	elif node is MeshInstance2D and node.material is ShaderMaterial and node.mesh:
		found[["canvas", _shader(node.material)]] = "%s, on the canvas" % _name(node.material)
	for child in node.get_children(true):
		_walk(child, found)


static func _drawn(node: GeometryInstance3D, found: Dictionary) -> void:
	var mesh: Mesh
	var rows := ""
	if node is Twin:
		# It has no layers of its own, because its row is drawn with others.
		if node._row < 0:
			return
		mesh = node.mesh
		rows = "in marked rows" if node.material_override else "in rows"
	elif node is Company:
		if node._block < 0:
			return
		mesh = node._army.dress
		rows = "in marked rows"
	elif node.layers == 0:
		return
	elif node is MultiMeshInstance3D:
		if node.multimesh == null or node.multimesh.instance_count == 0 or node.multimesh.visible_instance_count == 0:
			return
		mesh = node.multimesh.mesh
		rows = "in rows" + (" with colours" if node.multimesh.use_colors else "") + (" with numbers" if node.multimesh.use_custom_data else "")
	elif node is MeshInstance3D:
		mesh = node.mesh
	elif node is CPUParticles3D:
		mesh = node.mesh
		rows = "as particles"
	if mesh == null:
		return
	var shadow := node.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in mesh.get_surface_count():
		var layout: int = mesh.surface_get_format(i) if mesh is ArrayMesh else -1
		var paint: Material = node.material_override
		if paint == null and node is MeshInstance3D:
			paint = node.get_surface_override_material(i)
		if paint == null:
			paint = mesh.surface_get_material(i)
		for first: Material in [paint, node.material_overlay]:
			var coat := first
			while coat:
				# An overlay throws no second shadow.
				var casts := shadow and first == paint
				found[[_shader(coat), rows, casts, layout]] = "%s on %s/%s%s%s" % [_name(coat), node.get_parent().name, node.name,
					", " + rows if rows else "", ", with a shadow" if casts else ""]
				coat = coat.next_pass


static func _shader(paint: Material) -> Variant:
	if paint is ShaderMaterial:
		return paint.shader.get_instance_id() if paint.shader else 0
	var plain := paint as BaseMaterial3D
	return [plain.transparency, plain.shading_mode, plain.cull_mode, plain.vertex_color_use_as_albedo, plain.albedo_texture != null, plain.emission_enabled, plain.billboard_mode, plain.blend_mode, plain.depth_draw_mode]


static func _name(paint: Material) -> String:
	if not paint is ShaderMaterial:
		return "a plain material"
	if paint.shader == null:
		return "no shader"
	if paint.shader.resource_path:
		return paint.shader.resource_path.get_file()
	return "a shader of %d letters" % paint.shader.code.length()

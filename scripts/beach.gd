extends RefCounted
## A plain beach and a plain sea, at the heights the contract gives the real ones. The
## coast runs through the middle of the building, which looks out along its +X. Water is
## opaque, as the real one is, and darkens with the distance from the shore.
static func under(model: Node3D, wide: float, open: bool, turf: Color) -> void:
	if open:
		_strip(model, -wide, wide, Vector2(-0.085, -0.085), wide, Color("16303a"))
		return
	_strip(model, -wide, -0.34, Vector2(0.004, 0.004), wide, turf)
	_strip(model, -0.34, 0.06, Vector2(0.004, -0.10), wide, Color("75623f"))
	var tones := [Color("3f6a66"), Color("2c5560"), Color("204450"), Color("193842"), Color("16303a")]
	for i in tones.size():
		_strip(model, i * 0.22, (i + 1) * 0.22 if i < tones.size() - 1 else wide, Vector2(-0.085, -0.085), wide, tones[i])


## Plain land for what stands next to them in a picture.
static func land(model: Node3D, wide: float, turf: Color) -> void:
	_strip(model, -wide, wide, Vector2.ZERO, wide, turf)


static func _strip(model: Node3D, from: float, to: float, height: Vector2, wide: float, color: Color) -> void:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := [Vector3(from, height.x, -wide), Vector3(to, height.y, -wide), Vector3(to, height.y, wide), Vector3(from, height.x, wide)]
	for k: int in [0, 1, 2, 0, 2, 3]:
		strip.set_normal(Vector3.UP)
		strip.add_vertex(ring[k])
	_sheet(model, strip.commit(), color)


static func _sheet(model: Node3D, mesh: Mesh, color: Color) -> void:
	var sheet := MeshInstance3D.new()
	sheet.mesh = mesh
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 1.0
	sheet.material_override = paint
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	model.add_child(sheet)

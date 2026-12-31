extends RefCounted
## Faceted scenery templates. Each mesh is built once and instanced across the map.
var _tool := SurfaceTool.new()
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int) -> void:
	_rng.seed = seed_value
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)


func _face(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_tool.set_normal((c - a).cross(b - a).normalized())
	_tool.set_color(color)
	_tool.add_vertex(a)
	_tool.add_vertex(b)
	_tool.add_vertex(c)


func _band(bottom: PackedVector3Array, top: PackedVector3Array, color: Color, varied := false) -> void:
	for i in bottom.size():
		var j := (i + 1) % bottom.size()
		var tone := color * _rng.randf_range(0.82, 1.07) if varied else color
		_face(bottom[i], bottom[j], top[j], tone)
		_face(bottom[i], top[j], top[i], tone)


func _cap(ring: PackedVector3Array, center: Vector3, color: Color) -> void:
	for i in ring.size():
		_face(center, ring[i], ring[(i + 1) % ring.size()], color)


func _ring(at: Vector3, radius: float, n: int, yaw := 0.0, jagged := 0.0) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for i in n:
		var phi := yaw + TAU * i / n
		var r := radius * (1.0 - (0.27 if i % 2 else 0.0) * jagged) * (1.0 + _rng.randf_range(-0.17, 0.17) * jagged)
		ring.append(at + Vector3(r * cos(phi), radius * _rng.randf_range(-jagged * 0.4, 0.15 * jagged), r * sin(phi)))
	return ring


func _pole(base: Vector3, r: float, height: float, color: Color, n := 7) -> void:
	var tip := base + Vector3.UP * height
	var top := _ring(tip, r, n)
	_band(_ring(base, r, n), top, color)
	_cap(top, tip, color.lightened(0.08))


func _box(at: Vector3, size: Vector3, tone: Color, chamfer := 0.006) -> void:
	var x := size.x / 2.0
	var z := size.z / 2.0
	var bevel := minf(chamfer, minf(x, z) * 0.7)
	var lower := PackedVector3Array()
	var upper := PackedVector3Array()
	var lid := PackedVector3Array()
	for p in [Vector2(x,-z), Vector2(x,z), Vector2(-x,z), Vector2(-x,-z)]:
		lower.append(at + Vector3(p.x, -size.y / 2.0, p.y))
		upper.append(at + Vector3(p.x, size.y / 2.0 - bevel, p.y))
		lid.append(at + Vector3(p.x - signf(p.x) * bevel, size.y / 2.0, p.y - signf(p.y) * bevel))
	_band(lower, upper, tone)
	_band(upper, lid, tone.lightened(0.22))
	_cap(lid, at + Vector3.UP * size.y / 2.0, tone.lightened(0.09))


func _finish(metal := 0.0, glow := Color.BLACK) -> ArrayMesh:
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.albedo_color = Color(0.70, 0.72, 0.75)
	material.roughness = 0.94 - metal
	material.metallic = metal
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow != Color.BLACK:
		material.emission_enabled = true
		material.emission = glow
		material.emission_energy_multiplier = 0.16
	_tool.set_material(material)
	return _tool.commit()


func pine() -> ArrayMesh:
	_pole(Vector3(0, -0.1, 0), 0.038, 0.95, Color("725234"), 5)
	var tiers := [0.2, 0.345, 0.475, 0.60, 0.71, 0.805]
	var palette := [Color("254537"), Color("2a5239"), Color("38633c"),
		Color("4d753a"), Color("6e8e42"), Color("90a854")]
	for i in tiers.size():
		var angle := i * 0.57
		var radius := 0.276 - i * 0.033
		var n := 16 if i < 4 else 10
		var base := Vector3.UP * float(tiers[i])
		var crown := base + Vector3.UP * (0.356 - i * 0.029)
		var rim := _ring(base, radius, n, angle, 1.0)
		var shoulders := _ring(base.lerp(crown, 0.48), radius * 0.42, n, angle, 0.73)
		_band(rim, shoulders, palette[i], true)
		_cap(shoulders, crown, palette[i].lightened(0.055))
		_cap(rim, base + Vector3.UP * 0.026, palette[i].darkened(0.31))
	return _finish()


func rock(gold := false) -> ArrayMesh:
	var n := 7
	var tone := Color("c98626") if gold else Color("807b6c")
	var yaw := _rng.randf() * PI
	var foot := _ring(Vector3.DOWN * 0.27, 0.52, n, yaw, 0.44)
	var base := _ring(Vector3.UP * 0.09, 0.53, n, yaw, 0.60)
	var belt := _ring(Vector3(0.058,0.44,0.014), 0.42, n, yaw + 0.08, 0.73)
	var top := _ring(Vector3(0.023,0.63,0.032), 0.29, n, yaw + 0.19, 0.86)
	_band(foot, base, tone.darkened(0.4), true)
	_band(base, belt, tone.darkened(0.18), true)
	_band(belt, top, Color("f4ac2e") if gold else tone.lightened(0.16), true)
	_cap(top, Vector3(0.08,0.67,0.01), Color("ffe570") if gold else tone.lightened(0.22))
	return _finish(0.27 if gold else 0.0, Color("c37109") if gold else Color.BLACK)


func tuft() -> ArrayMesh:
	for i in 6:
		var p := Vector3(_rng.randf_range(-0.036,0.036), 0, _rng.randf_range(-0.034,0.034))
		var h := _rng.randf_range(0.038,0.105)
		var side := Vector3(cos(i), 0, sin(i)) * 0.011
		_face(p - side, p + side, p * 2.0 + Vector3.UP * h, Color("a9b654") * _rng.randf_range(0.65,1.04))
	var mesh := _finish()
	var mat := mesh.surface_get_material(0) as StandardMaterial3D
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.98, 0.98, 0.91)
	return mesh


func station() -> ArrayMesh:
	var olive := Color("727759")
	var stone := Color("aa9b7e")
	var dark := Color("373f42")
	var metal := Color("747f7f")
	_box(Vector3(0,0.022,0), Vector3(0.74,0.048,0.61), dark, 0.016)
	for x in [-0.29, 0.29]:
		for z in [-0.22, 0.22]:
			_box(Vector3(x,0.2,z), Vector3(0.066,0.36,0.064), stone)
	_box(Vector3(0,0.285,0), Vector3(0.63,0.35,0.46), olive)
	_box(Vector3(0,0.43,0), Vector3(0.715,0.07,0.55), dark)
	_box(Vector3(0,0.488,0), Vector3(0.745,0.076,0.61), stone, 0.022)
	for i in 8:
		_box(Vector3(-0.28 + i * 0.079,0.53,0.0), Vector3(0.017,0.015,0.545), olive)
	for side in [-1, 1]:
		_box(Vector3(0,0.343,0.236 * side), Vector3(0.64,0.09,0.017), dark)
		_box(Vector3(0,0.361,0.246 * side), Vector3(0.55,0.024,0.009), Color("76b6c4"))
		_box(Vector3(0.321 * side,0.343,0), Vector3(0.018,0.09,0.45), dark)
		for x in [-0.14,0.14]:
			_box(Vector3(x,0.343,0.252 * side), Vector3(0.023,0.092,0.024), metal)
		for row in 2:
			for i in 4 - row:
				var xx := -0.282 + row * 0.09 + i * 0.184
				_box(Vector3(xx,0.045 + row * 0.079,side * 0.31),Vector3(0.186,0.089,0.138),stone,0.027)
	_pole(Vector3(-0.222,0.499,0.045), 0.017, 0.682, metal)
	_pole(Vector3(-0.222,0.509,0.045), 0.065, 0.098, dark)
	_pole(Vector3(0.19,0.523,0.06), 0.083, 0.067, dark)
	_pole(Vector3(0.19,0.534,0.06), 0.063, 0.063, metal)
	return _finish(0.1)


func pennant(active: bool) -> ArrayMesh:
	var tone := Color("2178ff") if active else Color("fa9a14")
	var base := Vector3(-0.222,1.124,0.045)
	for i in 5:
		var p := base + Vector3(0.072 * i, -0.011 * i, 0.041 * sin(1.4 * i))
		var q := base + Vector3(0.072 * (i + 1), -0.011 * (i + 1), 0.041 * sin(1.4 * (i + 1)))
		var drop := Vector3.DOWN * 0.157
		_face(p, q, p + drop, tone)
		_face(p + drop, q, q + drop, tone)
	_pole(Vector3(-0.222,1.15,0.045), 0.039, 0.06, tone)
	_pole(Vector3(0.19,0.575,0.06), 0.057, 0.092, tone)
	return _finish(0.04, tone)

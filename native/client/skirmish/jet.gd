extends "res://client/models/forge.gd"
## The strike aircraft that crosses the field on an airstrike. Local +X is the nose.
static var _mesh: ArrayMesh


static func create() -> MeshInstance3D:
	if not _mesh:
		# A static function cannot name its own script, so load the cached one.
		var forge = load("res://client/skirmish/jet.gd").new()
		forge._airframe()
		_mesh = forge.finish()
	var node := MeshInstance3D.new()
	node.name = "Jet"
	node.mesh = _mesh
	return node


func _airframe() -> void:
	var nose := Basis(Y, X, -Z)
	lathe(Vector3(-0.62, 0, 0), [Vector2(0.052, 0), Vector2(0.075, 0.10), Vector2(0.092, 0.46), Vector2(0.084, 0.82),
		Vector2(0.052, 1.08), Vector2(0.010, 1.30)], [DECK, STEEL, STEEL, paint, DARK], 12, nose)
	lathe(Vector3(0.10, 0.055, 0), [Vector2(0.020, 0), Vector2(0.050, 0.12), Vector2(0.044, 0.28), Vector2(0.008, 0.42)],
		[STEEL, GLASS, GLASS], 10, nose)
	for s: float in [-1.0, 1.0]:
		_wing([Vector3(0.18, 0, s * 0.07), Vector3(-0.22, 0, s * 0.62), Vector3(-0.40, 0, s * 0.62), Vector3(-0.38, 0, s * 0.07)], 0.018, trim)
		_wing([Vector3(-0.20, 0.004, s * 0.55), Vector3(-0.22, 0.004, s * 0.62), Vector3(-0.40, 0.004, s * 0.62), Vector3(-0.395, 0.004, s * 0.55)], 0.022, paint)
		_wing([Vector3(-0.42, 0.01, s * 0.06), Vector3(-0.60, 0.01, s * 0.27), Vector3(-0.70, 0.01, s * 0.27), Vector3(-0.64, 0.01, s * 0.06)], 0.014, trim)
		box(Vector3(0.02, -0.02, s * 0.105), Vector3(0.34, 0.085, 0.060), DECK, 0.016)
		box(Vector3(0.195, -0.02, s * 0.105), Vector3(0.008, 0.066, 0.044), BLACK)
		# Twin tails lean outward, and both nozzles glow.
		var lean := Basis(X, s * 0.38)
		for k in 2:
			box(Vector3(-0.50 - k * 0.055, 0.11 + k * 0.075, s * (0.085 + k * 0.030)), Vector3(0.20 - k * 0.07, 0.11, 0.012), paint if k else trim, 0.0, lean)
		tube(Vector3(-0.66, 0, s * 0.045), Vector3(-0.60, 0, s * 0.045), 0.042, DARK, 10)
		tube(Vector3(-0.664, 0, s * 0.045), Vector3(-0.658, 0, s * 0.045), 0.032, lens(Color("ff9a3c")), 10)
		tube(Vector3(-0.16, -0.035, s * 0.30), Vector3(0.08, -0.035, s * 0.30), 0.018, PALE, 8)


func _wing(outline: Array, thick: float, color: Color) -> void:
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for point: Vector3 in outline:
		low.append(point - Y * thick * 0.5)
		high.append(point + Y * thick * 0.5)
	# The outline runs the other way around on the far wing.
	if (outline[1] - outline[0]).cross(outline[2] - outline[0]).y > 0.0:
		low.reverse()
		high.reverse()
	_band(low, high, color)
	_face(high, color)
	low.reverse()
	_face(low, color)

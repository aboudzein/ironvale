extends RefCounted
## Procedural hard-surface mesh builder. Each rigid assembly becomes one indexed
## mesh with a shared material, including its panel lines, trim and light lenses.
const STEEL := Color("627182")
const ALLOY := Color("909daa")
const PALE := Color("c6cbbf")
const DECK := Color("445468")
const DARK := Color("293747")
const RUBBER := Color("19202b")
const BLACK := Color("101820")
const BRASS := Color("ffb72b")
const OCHRE := Color("c1701f")
const WHITE := Color("fbf5df")
const CYAN := Color("64edff")
const TEAL := Color("147e9e")
const GLASS := Color("193b52")
const WHITE_LIGHT := Color("fff3b0")
const BEACON := Color("ff5633")
const NAVY := Color("11458e")
const BLUE := Color("2069cc")
const CRIMSON := Color("d73e32")
const STONE := Color("94938b")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

static var _material: ShaderMaterial
var paint := BLUE
var trim := NAVY
var rank := 1
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func _init(team := BLUE, level := 1) -> void:
	paint = team
	trim = team.darkened(0.33)
	rank = level


func finish() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if not _material:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://client/models/enamel.gdshader")
	mesh.surface_set_material(0, _material)
	return mesh


# Godot treats clockwise winding as the visible side. Hard edges deliberately
# duplicate vertices between faces, leaving each planar facet a flat normal.
func _face(vertices: PackedVector3Array, color: Color) -> void:
	var n := (vertices[2] - vertices[0]).cross(vertices[1] - vertices[0]).normalized()
	var first := _points.size()
	_points.append_array(vertices)
	for i in vertices.size():
		_colors.append(color)
		_normals.append(n)
		if i >= 2:
			_indices.append(first)
			_indices.append(first + i - 1)
			_indices.append(first + i)


func _band(lower: PackedVector3Array, upper: PackedVector3Array, c: Color) -> void:
	for i in lower.size():
		var j := (i + 1) % lower.size()
		_face([lower[i], lower[j], upper[j], upper[i]], c)


func _corners(at: Vector3, x: float, z: float, cut: float, axis: Basis) -> PackedVector3Array:
	if cut < 0.0001:
		return [at + axis * Vector3(x, 0, z), at + axis * Vector3(-x, 0, z),
			at + axis * Vector3(-x, 0, -z), at + axis * Vector3(x, 0, -z)]
	var a := x - cut
	var b := z - cut
	return [at + axis * Vector3(x, 0, b), at + axis * Vector3(a, 0, z),
		at + axis * Vector3(-a, 0, z), at + axis * Vector3(-x, 0, b),
		at + axis * Vector3(-x, 0, -b), at + axis * Vector3(-a, 0, -z),
		at + axis * Vector3(a, 0, -z), at + axis * Vector3(x, 0, -b)]


## Extrude a chamfered panel with optional sloped armor and a lit upper bevel.
func box(at: Vector3, size: Vector3, color: Color, cut := 0.0,
		axis := Basis.IDENTITY, slope := 0.0) -> void:
	var x := size.x * 0.5
	var z := size.z * 0.5
	var vertical := axis.y * (size.y * 0.5)
	var top := at + vertical
	var half := minf(x, z)
	slope = minf(slope, half * 0.55)
	cut = minf(cut, (half - slope) * 0.77)
	var lip := minf(cut * 0.4, minf(size.y * 0.25, 0.022))
	var start := _corners(at - vertical, x, z, cut, axis)
	var end := _corners(top - axis.y * lip, x - slope, z - slope, cut, axis)
	_band(start, end, color)
	if lip > 0.0001:
		var edge := _corners(top, x - slope - lip, z - slope - lip, cut * 0.62, axis)
		_band(end, edge, color.lightened(0.17))
		end = edge
	_face(end, color)
	start.reverse()
	_face(start, color.darkened(0.22))


func _circle(at: Vector3, radius: float, segments: int, axis: Basis) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in segments:
		var angle := (i + 0.5) * TAU / segments
		points.append(at + (axis.x * cos(angle) + axis.z * sin(angle)) * radius)
	return points


## The curve uses (radius, height) pairs, in order around the cross section.
func lathe(at: Vector3, curve: Array, colors: Array, steps := 12, axis := Basis.IDENTITY) -> void:
	var previous := _circle(at + axis.y * curve[0].y, curve[0].x, steps, axis)
	var floor_ring := previous.duplicate()
	floor_ring.reverse()
	_face(floor_ring, colors[0])
	for i in range(1, curve.size()):
		var points := _circle(at + axis.y * curve[i].y, curve[i].x, steps, axis)
		_band(previous, points, colors[mini(i - 1, colors.size() - 1)])
		previous = points
	_face(previous, colors.back())


func drum(at: Vector3, r: float, height: float, color: Color, steps := 12, top := -1.0) -> void:
	lathe(at, [Vector2(r, -height * 0.5), Vector2(r if top < 0 else top, height * 0.5)], [color], steps)


func tube(a: Vector3, b: Vector3, radius: float, color: Color, sides := 8, end := -1.0) -> void:
	var up := a.direction_to(b)
	var right := (X if absf(up.x) < 0.9 else Z).cross(up).normalized()
	var axis := Basis(right, up, right.cross(up))
	lathe(a, [Vector2(radius, 0), Vector2(radius if end < 0 else end, a.distance_to(b))], [color], sides, axis)


func bar(a: Vector3, b: Vector3, width: float, color: Color, depth := -1.0) -> void:
	var right := a.direction_to(b)
	var side := right.cross(Y if absf(right.y) < 0.99 else Z).normalized()
	box((a + b) / 2, Vector3(a.distance_to(b), width, width if depth < 0 else depth),
		color, 0, Basis(right, side.cross(right), side))


func lens(c: Color) -> Color:
	# Alpha stores emissive intensity. The shader always renders opaque.
	return Color(c, 0.0)


func pad(span: float, depth: float) -> void:
	box(Vector3(0, 0.025, 0), Vector3(span, 0.09, depth), DARK, 0.13)
	box(Vector3(0, 0.074, 0), Vector3(span * 0.98, 0.065, depth * 0.98), STONE, 0.11)
	box(Vector3(0, 0.107, 0), Vector3(span * 0.89, 0.034, depth * 0.89), DECK, 0.09)
	for side in [-1, 1]:
		for front in [-1, 1]:
			var corner := Vector3(side * (span * 0.5 - 0.103), 0.11, front * (depth * 0.5 - 0.14))
			box(corner, Vector3(0.12, 0.08, 0.21), DARK, 0.027)
			box(corner + Y * 0.04, Vector3(0.079, 0.023, 0.138), BRASS, 0.012)
			box(corner + Y * 0.055, Vector3(0.086, 0.01, 0.042), DARK, 0, Basis(Y, 0.39))


func grate(at: Vector3, width: float, depth: float, slats: int, axis := Basis.IDENTITY) -> void:
	box(at, Vector3(width, 0.015, depth), BLACK, 0.013, axis)
	for i in slats:
		var dx := width * ((i + 0.5) / slats - 0.5)
		box(at + axis * Vector3(dx, 0.012, 0), Vector3(width * 0.42 / slats, 0.016, depth * 0.91), STEEL, 0, axis)


func aerial(at: Vector3, height: float) -> void:
	drum(at, 0.041, 0.084, DECK, 8, 0.024)
	drum(at + Y * (height * 0.5), 0.015, height, ALLOY, 6, 0.009)
	drum(at + Y * height, 0.021, 0.034, lens(BEACON), 8)


func livery(at: Vector3, scale_by: float, axis := Basis.IDENTITY) -> void:
	# A pair of white chevrons identify the player from any camera angle.
	for i in 2:
		for side in [-1, 1]:
			var a := Vector3(side * 0.13, 0.0, i * 0.081 - 0.08)
			var b := Vector3(0, 0.0, i * 0.081 - 0.018)
			bar(at + axis * (a * scale_by), at + axis * (b * scale_by), 0.009, WHITE, 0.04 * scale_by)

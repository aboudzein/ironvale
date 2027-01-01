extends RefCounted
## Surfaces made of light: screens, panes of glass, rings and holograms. Forge
## builds what has weight, and this builds the rest, as plain quads with a color.
##
## The Union sees the same pictures in its own furnace colors. Both sides share
## one material for everything that gleams and one each for their screens.
const Forge = preload("res://client/models/forge.gd")
const SCREENS = preload("res://client/models/screens.gdshader")
const GLEAM = preload("res://client/models/gleam.gdshader")
## Values of a color's alpha, as gleam.gdshader reads them.
const LIGHT := 1.0
const PANE := 0.5
const SPECTRE := 0.25
const BEAM := Color("0a86ff")
const FLAME := Color("ff2a00")

static var _gleam: ShaderMaterial
static var _screens := {}

var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _at := PackedVector2Array()
var _indices := PackedInt32Array()


static func union(team: Color) -> bool:
	return team == Forge.CRIMSON


static func beam(team: Color) -> Color:
	return FLAME if union(team) else BEAM


static func gleam() -> ShaderMaterial:
	if _gleam == null:
		_gleam = ShaderMaterial.new()
		_gleam.shader = GLEAM
	return _gleam


static func screens(team: Color) -> ShaderMaterial:
	var ours := union(team)
	if not _screens.has(ours):
		var paint := ShaderMaterial.new()
		paint.shader = SCREENS
		var tints := [Color("0a2140"), Color("1f6fae"), Color("bfeaff"), Color("1fc98a"), Color("ffb02e")]
		if ours:
			tints = [Color("2b0907"), Color("8a2013"), Color("ffa070"), Color("e58a16"), Color("fff3cf")]
		for i in 5:
			# Plain numbers. The shader converts them where the renderer needs it.
			paint.set_shader_parameter(["sea", "land", "pale", "live", "hot"][i], Vector3(tints[i].r, tints[i].g, tints[i].b))
		_screens[ours] = paint
	return _screens[ours]


## Corners run clockwise as seen from the lit side, from the top left.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, from := Vector2.ZERO, to := Vector2.ONE) -> void:
	var first := _points.size()
	var out := (c - a).cross(b - a).normalized()
	_points.append_array([a, b, c, d])
	_at.append_array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)])
	for i in 4:
		_normals.append(out)
		_colors.append(color)
	_indices.append_array([first, first + 1, first + 2, first, first + 2, first + 3])


## A smooth tube along a closed or open line of points.
func thread(line: PackedVector3Array, thickness: float, color: Color, closed := false) -> void:
	const SIDES := 4
	var first := _points.size()
	var count := line.size()
	for i in count:
		var ahead := line[(i + 1) % count] if closed or i + 1 < count else line[i]
		var behind := line[(i - 1 + count) % count] if closed or i > 0 else line[i]
		var way := behind.direction_to(ahead)
		var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(way)
		for j in SIDES:
			var out := side * cos(j * TAU / SIDES) + up * sin(j * TAU / SIDES)
			_points.append(line[i] + out * thickness)
			_normals.append(out)
			_colors.append(color)
			_at.append(Vector2(float(i) / count, float(j) / SIDES))
	for i in count if closed else count - 1:
		for j in SIDES:
			var a := first + i * SIDES + j
			var b := first + i * SIDES + (j + 1) % SIDES
			var c := first + (i + 1) % count * SIDES + j
			var d := first + (i + 1) % count * SIDES + (j + 1) % SIDES
			_indices.append_array([a, c, d, a, d, b])


func ring(at: Vector3, radius: float, thickness: float, color: Color, steps := 20) -> void:
	var line := PackedVector3Array()
	for i in steps:
		var angle := i * TAU / steps
		line.append(at + Vector3(cos(angle), 0, sin(angle)) * radius)
	thread(line, thickness, color, true)


func finish(material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TEX_UV] = _at
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	return mesh

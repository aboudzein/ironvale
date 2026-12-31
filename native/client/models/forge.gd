extends RefCounted
## Procedural hard-surface mesh builder. Each rigid assembly becomes one indexed
## mesh with a shared material, including its panel lines, trim and light lenses.
##
## Every facet carries a finish. Shared palette colors know theirs, and kit_coat()
## assigns one explicitly. Other saturated colors are painted steel.
const FINISH_PAINT := 0
const FINISH_METAL := 1
const FINISH_MACHINERY := 2
const FINISH_RUBBER := 3
const FINISH_CONCRETE := 4
const FINISH_GLASS := 5
const FINISH_LAMP := 6
const FINISH_MATTE := 7
const FINISH_CLADDING := 8
const STEEL := Color("646a6e")
const ALLOY := Color("8f9596")
const PALE := Color("aeada1")
const DECK := Color("4a4f51")
const DARK := Color("313537")
const RUBBER := Color("1e1f1f")
const BLACK := Color("131516")
const BRASS := Color("bd8a2e")
const OCHRE := Color("80513a")
const WHITE := Color("d6d3c7")
const CYAN := Color("a3dbe0")
const TEAL := Color("38616d")
const GLASS := Color("1f2e36")
const WHITE_LIGHT := Color("ffe6b4")
const BEACON := Color("e2482f")
const NAVY := Color("243b59")
const BLUE := Color("385f94")
const CRIMSON := Color("a3372d")
const STONE := Color("8d8a81")
const X := Vector3.RIGHT
const Y := Vector3.UP
const Z := Vector3.BACK

static var _material: ShaderMaterial
static var _finishes := {
	STEEL: FINISH_METAL, ALLOY: FINISH_METAL, DECK: FINISH_MACHINERY,
	DARK: FINISH_MACHINERY, RUBBER: FINISH_RUBBER, BLACK: FINISH_RUBBER,
	PALE: FINISH_PAINT, WHITE: FINISH_PAINT, GLASS: FINISH_GLASS, TEAL: FINISH_GLASS, STONE: FINISH_CONCRETE,
}
var paint := BLUE
var trim := NAVY
var rank := 1
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _tangents := PackedFloat32Array()
var _surface := PackedVector2Array()
var _finish := PackedVector2Array()
var _panels := PackedFloat32Array()
var _indices := PackedInt32Array()


func _init(team := BLUE, level := 1) -> void:
	# Extension tints arrive as interface colors. Limit them to a pigment that
	# survives daylight while keeping the hue which identifies the owner.
	paint = Color.from_hsv(team.h, minf(team.s, 0.66), minf(team.v, 0.58))
	trim = paint.darkened(0.33)
	rank = level


## Give a color an explicit finish, encoded in the top tenth of its alpha.
static func kit_coat(color: Color, finish: int) -> Color:
	return Color(color, 1.0 - finish * 0.01)


static func _finish_of(color: Color) -> int:
	if color.a < 0.905:
		return FINISH_LAMP
	if color.a < 0.995:
		return roundi((1.0 - color.a) * 100.0)
	if not _finishes.has(color):
		# Unlisted neutrals are structure: warm greys are cast, cool greys rolled.
		var finish := FINISH_PAINT
		if color.s < 0.15:
			finish = FINISH_MACHINERY
			if color.v > 0.45:
				finish = FINISH_CONCRETE if color.r >= color.b else FINISH_METAL
		_finishes[color] = finish
	return _finishes[color]


# A small tiling texture holds staining, pitting and slope for all finishes.
static func _grain() -> ImageTexture:
	const SPAN := 128
	var noise := FastNoiseLite.new()
	noise.seed = 71
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.fractal_octaves = 4
	noise.frequency = 0.028
	var broad := noise.get_seamless_image(SPAN, SPAN).get_data()
	noise.seed = 12
	noise.fractal_octaves = 2
	noise.frequency = 0.13
	var pits := noise.get_seamless_image(SPAN, SPAN).get_data()
	var pixels := PackedByteArray()
	pixels.resize(SPAN * SPAN * 4)
	for y in SPAN:
		for x in SPAN:
			var i := y * SPAN + x
			var here := pits[i]
			pixels[i * 4] = broad[i]
			pixels[i * 4 + 1] = here
			pixels[i * 4 + 2] = clampi(128 + (here - pits[y * SPAN + (x + 1) % SPAN]) * 2, 0, 255)
			pixels[i * 4 + 3] = clampi(128 + (here - pits[(y + 1) % SPAN * SPAN + x]) * 2, 0, 255)
	var image := Image.create_from_data(SPAN, SPAN, false, Image.FORMAT_RGBA8, pixels)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func finish() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_TANGENT] = _tangents
	arrays[Mesh.ARRAY_TEX_UV] = _surface
	arrays[Mesh.ARRAY_TEX_UV2] = _finish
	arrays[Mesh.ARRAY_CUSTOM0] = _panels
	arrays[Mesh.ARRAY_INDEX] = _indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
		Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	if not _material:
		_material = ShaderMaterial.new()
		_material.shader = preload("res://client/models/enamel.gdshader")
		_material.set_shader_parameter("grain", _grain())
	mesh.surface_set_material(0, _material)
	return mesh


# Godot treats clockwise winding as the visible side. Hard edges deliberately
# duplicate vertices between faces, leaving each planar facet a flat normal.
func _face(vertices: PackedVector3Array, color: Color) -> void:
	var n := (vertices[2] - vertices[0]).cross(vertices[1] - vertices[0]).normalized()
	# Walls measure horizontally and up. Decks follow their longest leading edge.
	var along := Y.cross(n)
	if absf(n.y) > 0.9:
		along = vertices[2] - vertices[1] if vertices.size() == 8 else vertices[1] - vertices[0]
	along = along.normalized()
	var across := n.cross(along)
	var offset := vertices[0].dot(n) * 1.7
	var flat := PackedVector2Array()
	var low := Vector2(INF, INF)
	var high := -low
	for point in vertices:
		var at := Vector2(point.dot(along), point.dot(across))
		flat.append(at)
		low = low.min(at)
		high = high.max(at)
	var middle := (low + high) * 0.5
	var half := (high - low) * 0.5
	var first := _points.size()
	var finish := _finish_of(color)
	var shade := color if finish == FINISH_LAMP else Color(color, 1.0)
	_points.append_array(vertices)
	var tangent: PackedFloat32Array = [along.x, along.y, along.z, 1.0]
	for i in vertices.size():
		_colors.append(shade)
		_normals.append(n)
		_tangents.append_array(tangent)
		_surface.append(flat[i] + Vector2(offset, offset))
		_finish.append(Vector2(finish, 0))
		_panels.append_array([flat[i].x - middle.x, flat[i].y - middle.y, half.x, half.y])
		if i >= 2:
			_indices.append_array([first, first + i - 1, first + i])


func _band(lower: PackedVector3Array, upper: PackedVector3Array, c: Color) -> void:
	for i in lower.size():
		var j := (i + 1) % lower.size()
		_face([lower[i], lower[j], upper[j], upper[i]], c)


# Turned parts share a normal at each rib, so a few sides read as a true curve.
func _turned(lower: PackedVector3Array, upper: PackedVector3Array, c: Color, axis: Basis) -> void:
	var steps := lower.size()
	var finish := _finish_of(c)
	var shade := c if finish == FINISH_LAMP else Color(c, 1.0)
	var base := (lower[0] + lower[steps / 2]) * 0.5
	var crown := (upper[0] + upper[steps / 2]) * 0.5
	var rise := (crown - base).dot(axis.y)
	var wide := lower[0].distance_to(base)
	var narrow := upper[0].distance_to(crown)
	var girth := maxf(wide, narrow)
	var length := Vector2(rise, wide - narrow).length()
	var level := base.dot(axis.y)
	var first := _points.size()
	for i in steps + 1:
		var angle := (i + 0.5) * TAU / steps
		var out := axis.x * cos(angle) + axis.z * sin(angle)
		var n := (out * rise + axis.y * (wide - narrow)).normalized()
		var side := axis.y.cross(n).normalized() if absf(rise) > 0.0001 else out.cross(axis.y)
		var arc := -angle * girth
		for top in 2:
			_points.append(upper[i % steps] if top else lower[i % steps])
			_normals.append(n)
			_colors.append(shade)
			_tangents.append_array([side.x, side.y, side.z, 1.0])
			_surface.append(Vector2(arc, level + top * length))
			_finish.append(Vector2(finish, 0))
			_panels.append_array([0.0, (top - 0.5) * length, 1000.0, length * 0.5])
	for i in steps:
		var k := first + i * 2
		_indices.append_array([k, k + 2, k + 3, k, k + 3, k + 1])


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


## Extrude a chamfered panel with optional sloped armor and a rolled upper bevel.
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
		_band(end, edge, color.lightened(0.05))
		end = edge
	_face(end, color)
	start.reverse()
	_face(start, color)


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
	# Large eight-sided shapes are fortification plinths and keep their arrises.
	var girth := 0.0
	for point: Vector2 in curve:
		girth = maxf(girth, point.x)
	var smooth := steps > 8 or girth < 0.15
	for i in range(1, curve.size()):
		var points := _circle(at + axis.y * curve[i].y, curve[i].x, steps, axis)
		var color: Color = colors[mini(i - 1, colors.size() - 1)]
		if smooth:
			_turned(previous, points, color, axis)
		else:
			_band(previous, points, color)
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
	# Cast foundation, kerb and hardstanding with drains and corner bollards.
	box(Vector3(0, 0.025, 0), Vector3(span, 0.09, depth),
		kit_coat(STONE.darkened(0.42), FINISH_CONCRETE), 0.05)
	box(Vector3(0, 0.074, 0), Vector3(span * 0.98, 0.065, depth * 0.98), kit_coat(STONE, FINISH_CONCRETE), 0.045)
	box(Vector3(0, 0.107, 0), Vector3(span * 0.92, 0.034, depth * 0.92),
		kit_coat(Color("6b6a65"), FINISH_CONCRETE), 0.03)
	for side in [-1, 1]:
		box(Vector3(side * span * 0.435, 0.125, 0), Vector3(0.026, 0.006, depth * 0.66), BLACK)
		for front in [-1, 1]:
			var corner := Vector3(side * (span * 0.5 - 0.055), 0.13, front * (depth * 0.5 - 0.055))
			drum(corner, 0.016, 0.07, BRASS, 6)
			drum(corner + Y * 0.012, 0.0172, 0.018, BLACK, 6)
			box(corner + Vector3(-side * 0.075, -0.021, 0), Vector3(0.07, 0.006, 0.05), DECK)


func grate(at: Vector3, width: float, depth: float, slats: int, axis := Basis.IDENTITY) -> void:
	# Framed louver. Twice the nominal blades keeps vents at a believable scale.
	box(at, Vector3(width, 0.015, depth), BLACK, 0, axis)
	var blades := slats * 2
	for i in blades:
		var dx := width * ((i + 0.5) / blades - 0.5)
		box(at + axis * Vector3(dx, 0.012, 0), Vector3(width * 0.4 / blades, 0.012, depth * 0.94), DECK, 0, axis)
	for s in [-1, 1]:
		box(at + axis * Vector3(0, 0.01, s * depth * 0.5), Vector3(width + 0.018, 0.024, 0.014), STEEL, 0, axis)
		box(at + axis * Vector3(s * width * 0.5, 0.01, 0), Vector3(0.014, 0.024, depth), STEEL, 0, axis)


func aerial(at: Vector3, height: float) -> void:
	drum(at, 0.028, 0.06, DECK, 8, 0.018)
	drum(at + Y * (height * 0.5), 0.0095, height, ALLOY, 6, 0.005)
	drum(at + Y * height, 0.011, 0.022, lens(BEACON), 6)


func livery(at: Vector3, scale_by: float, axis := Basis.IDENTITY) -> void:
	# A pair of stencilled chevrons identify the player from any camera angle.
	for i in 2:
		for side in [-1, 1]:
			var a := Vector3(side * 0.13, 0.0, i * 0.081 - 0.08)
			var b := Vector3(0, 0.0, i * 0.081 - 0.018)
			bar(at + axis * (a * scale_by), at + axis * (b * scale_by), 0.006, kit_coat(WHITE, FINISH_MATTE), 0.029 * scale_by)


## Shared fittings give structures a human scale: one unit is roughly nine metres.
func kit_rail(a: Vector3, b: Vector3, color := BRASS, height := 0.095) -> void:
	var posts := maxi(1, roundi(a.distance_to(b) / 0.15))
	for i in posts + 1:
		var foot := a.lerp(b, float(i) / posts)
		bar(foot, foot + Y * height, 0.0085, color)
	bar(a + Y * height, b + Y * height, 0.011, color)
	bar(a + Y * height * 0.52, b + Y * height * 0.52, 0.007, color)


## Rungs face along out, away from the supporting wall.
func kit_ladder(at: Vector3, height: float, out := Z, color := ALLOY) -> void:
	var side := Y.cross(out) * 0.026
	for s in [-1, 1]:
		bar(at + side * s, at + side * s + Y * height, 0.008, color)
	var rungs := maxi(2, roundi(height / 0.04))
	for i in rungs:
		var y := Y * height * ((i + 0.5) / rungs)
		bar(at - side + y, at + side + y, 0.006, color)


func kit_cooler(at: Vector3, size: Vector3) -> void:
	# Packaged rooftop chiller with louvered flanks and an extract fan.
	box(at + Y * size.y * 0.5, size, PALE, 0.008)
	box(at + Y * 0.008, Vector3(size.x * 1.08, 0.016, size.z * 1.08), DARK)
	for i in 3:
		box(at + Y * size.y * (0.32 + i * 0.2), Vector3(size.x * 1.02, size.y * 0.07, size.z * 0.8), DARK)
	var r := minf(size.x, size.z) * 0.36
	drum(at + Y * (size.y + 0.006), r, 0.014, STEEL, 12)
	drum(at + Y * (size.y + 0.0135), r * 0.84, 0.004, BLACK, 12)
	for angle in [0.4, 1.97]:
		box(at + Y * (size.y + 0.018), Vector3(r * 1.6, 0.004, r * 0.24), DECK, 0, Basis(Y, angle))


## Personnel door in a frame, with a sealed bulkhead lamp above it.
func kit_door(at: Vector3, out := Z) -> void:
	var axis := Basis(Y.cross(out), Y, out)
	box(at + Y * 0.105, Vector3(0.118, 0.21, 0.016), DARK, 0, axis)
	box(at + Y * 0.1 + out * 0.008, Vector3(0.092, 0.188, 0.012), DECK.lightened(0.12), 0, axis)
	box(at + axis * Vector3(0.03, 0.095, 0.017), Vector3(0.008, 0.026, 0.008), ALLOY, 0, axis)
	box(at + axis * Vector3(0, 0.236, 0.016), Vector3(0.036, 0.016, 0.03), lens(WHITE_LIGHT), 0, axis)


## Glazed opening with a reveal, mullions and a sill.
func kit_window(at: Vector3, width: float, height: float, bays: int, out := Z, glow := Color.TRANSPARENT) -> void:
	var axis := Basis(Y.cross(out), Y, out)
	box(at, Vector3(width, height, 0.012), GLASS if glow == Color.TRANSPARENT else lens(glow), 0, axis)
	for s in [-1, 1]:
		box(at + axis * Vector3(0, s * height * 0.5, 0.006), Vector3(width + 0.018, 0.01, 0.022), DARK, 0, axis)
	for i in bays + 1:
		box(at + axis * Vector3(width * (float(i) / bays - 0.5), 0, 0.006), Vector3(0.008, height, 0.02), DARK, 0, axis)
